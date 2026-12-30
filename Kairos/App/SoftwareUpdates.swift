import AppKit
import CoreServices
import CryptoKit
import Sparkle

struct ReleaseVersion: Comparable, CustomStringConvertible {
    let major: Int
    let minor: Int
    let patch: Int

    init?(_ string: String) {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let major = Int(parts[0]), String(major) == parts[0], major >= 0,
              let minor = Int(parts[1]), String(minor) == parts[1], minor >= 0,
              let patch = Int(parts[2]), String(patch) == parts[2], patch >= 0 else { return nil }
        self.major = major
        self.minor = minor
        self.patch = patch
    }

    var description: String { "\(major).\(minor).\(patch)" }

    static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.major, lhs.minor, lhs.patch) < (rhs.major, rhs.minor, rhs.patch)
    }
}

struct UpdateAsset: Equatable {
    let version: ReleaseVersion
    let url: URL
    let sha256: String
    let bytes: Int

    var name: String { url.lastPathComponent }
}

struct GitHubRelease: Decodable {
    struct Asset: Decodable {
        let name: String
        let state: String
        let size: Int
        let digest: String?
        let browser_download_url: URL
    }

    let tag_name: String
    let draft: Bool
    let prerelease: Bool
    let assets: [Asset]

    func update(after current: ReleaseVersion, architecture: String) throws -> UpdateAsset? {
        guard !draft, !prerelease else { return nil }
        guard tag_name.hasPrefix("v"), let version = ReleaseVersion(String(tag_name.dropFirst())) else {
            throw UpdateError.invalidRelease
        }
        guard version > current else { return nil }
        let name = "Kairos-\(version)-macos-\(architecture).dmg"
        let expected = "https://github.com/JohnVIP/Kairos/releases/download/v\(version)/\(name)"
        guard let asset = assets.first(where: { $0.name == name && $0.state == "uploaded" }),
              asset.browser_download_url.absoluteString == expected,
              (1...128 * 1024 * 1024).contains(asset.size),
              let digest = asset.digest?.lowercased(), digest.hasPrefix("sha256:") else {
            throw UpdateError.missingAsset
        }
        let hash = String(digest.dropFirst(7))
        guard hash.utf8.count == 64, hash.utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else {
            throw UpdateError.missingAsset
        }
        return UpdateAsset(version: version, url: asset.browser_download_url, sha256: hash, bytes: asset.size)
    }
}

enum UpdateError: Error {
    case invalidRelease, missingAsset, serverResponse, integrity
}

actor UpdateClient {
    private let folder: URL
    private let session: URLSession

    init(folder: URL, session: URLSession) {
        self.folder = folder
        self.session = session
    }

    static var architecture: String {
        var arm64: Int32 = 0
        var size = MemoryLayout.size(ofValue: arm64)
        if sysctlbyname("hw.optional.arm64", &arm64, &size, nil, 0) == 0, arm64 == 1 {
            return "arm64"
        }
        #if arch(arm64)
        return "arm64"
        #else
        return "x86_64"
        #endif
    }

    func latest(after version: ReleaseVersion) async throws -> UpdateAsset? {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/JohnVIP/Kairos/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Kairos/\(version)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw UpdateError.serverResponse }
        return try JSONDecoder().decode(GitHubRelease.self, from: data).update(after: version, architecture: Self.architecture)
    }

    func cached(_ asset: UpdateAsset) -> URL? {
        let target = folder.appendingPathComponent(asset.name)
        return (try? Self.matches(target, asset: asset)) == true ? target : nil
    }

    func download(_ asset: UpdateAsset) async throws -> URL {
        if let ready = cached(asset) { return ready }
        let (temporary, response) = try await session.download(from: asset.url)
        let files = FileManager.default
        defer { try? files.removeItem(at: temporary) }
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { throw UpdateError.serverResponse }
        guard try Self.matches(temporary, asset: asset) else { throw UpdateError.integrity }
        try Task.checkCancellation()
        try files.createDirectory(at: folder, withIntermediateDirectories: true)
        var staged = folder.appendingPathComponent(UUID().uuidString)
        try files.moveItem(at: temporary, to: staged)
        defer { try? files.removeItem(at: staged) }
        var quarantine = URLResourceValues()
        quarantine.quarantineProperties = [
            kLSQuarantineAgentNameKey as String: "Kairos",
            kLSQuarantineTypeKey as String: kLSQuarantineTypeWebDownload,
            kLSQuarantineOriginURLKey as String: asset.url
        ]
        try staged.setResourceValues(quarantine)
        let target = folder.appendingPathComponent(asset.name)
        if files.fileExists(atPath: target.path) {
            _ = try files.replaceItemAt(target, withItemAt: staged, options: .usingNewMetadataOnly)
        } else {
            try files.moveItem(at: staged, to: target)
        }
        return target
    }

    static func matches(_ file: URL, asset: UpdateAsset) throws -> Bool {
        let attributes = try file.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        guard attributes.isRegularFile == true, attributes.isSymbolicLink != true,
              attributes.fileSize == asset.bytes else { return false }
        let handle = try FileHandle(forReadingFrom: file)
        defer { try? handle.close() }
        var hash = SHA256()
        while let block = try handle.read(upToCount: 64 * 1024), !block.isEmpty {
            hash.update(data: block)
        }
        return hash.finalize().map { String(format: "%02x", Int($0)) }.joined() == asset.sha256
    }
}

extension Notification.Name {
    static let kairosUpdateDidChange = Notification.Name("kairosUpdateDidChange")
}

@MainActor
final class SoftwareUpdates: NSObject, SPUUpdaterDelegate {
    static let shared: SoftwareUpdates = {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 30
        configuration.timeoutIntervalForResource = 300
        configuration.requestCachePolicy = .reloadIgnoringLocalCacheData
        let folder = URL.applicationSupportDirectory.appending(path: "Kairos/Updates", directoryHint: .isDirectory)
        return SoftwareUpdates(client: UpdateClient(folder: folder, session: URLSession(configuration: configuration)))
    }()

    enum State {
        case idle, checking, current, available(UpdateAsset), downloading(UpdateAsset), ready(UpdateAsset, URL)
        case installReady(String), installing(String)
        case failed(UpdateAsset?, String)

        var status: String {
            switch self {
            case .idle: return "启动后会在后台检查版本。"
            case .checking: return "正在检查更新…"
            case .current: return "已是最新正式版。"
            case .available(let asset): return "发现 v\(asset.version)，可以下载安装包。"
            case .downloading(let asset): return "正在下载 v\(asset.version)…"
            case .ready(let asset, _): return "v\(asset.version) 已下载并校验。退出知时后可安装。"
            case .installReady(let version): return "v\(version) 已就绪，可以安装并重启。"
            case .installing(let version): return "正在安装 v\(version) 并重启…"
            case .failed(_, let message): return message
            }
        }
    }

    private let client: UpdateClient
    private let defaults: UserDefaults
    private var sparkle: SPUStandardUpdaterController?
    private var pendingInstallation: (version: String, install: () -> Void)?
    private var timer: Timer?
    private var task: Task<Void, Never>?
    private var lastSuccess: Date?
    private(set) var state = State.idle {
        didSet { NotificationCenter.default.post(name: .kairosUpdateDidChange, object: self) }
    }

    var mayInstallOnTermination: Bool {
        pendingInstallation != nil || sparkle?.updater.sessionInProgress == true
    }

    var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var statusText: String {
        "当前版本 \(currentVersion)。" + state.status
    }

    var automaticallyDownloads: Bool {
        get { defaults.object(forKey: "automaticallyDownloadUpdates") as? Bool ?? true }
        set {
            defaults.set(newValue, forKey: "automaticallyDownloadUpdates")
            sparkle?.updater.automaticallyDownloadsUpdates = newValue
            if newValue, case .available(let asset) = state { download(asset) }
        }
    }

    init(client: UpdateClient, defaults: UserDefaults = .standard) {
        self.client = client
        self.defaults = defaults
        super.init()
    }

    func start() {
        guard timer == nil, sparkle == nil else { return }
        if Bundle.main.object(forInfoDictionaryKey: "SUPublicEDKey") != nil {
            let controller = SPUStandardUpdaterController(startingUpdater: false, updaterDelegate: self, userDriverDelegate: nil)
            do {
                try controller.updater.start()
                sparkle = controller
                controller.updater.automaticallyDownloadsUpdates = automaticallyDownloads
                return
            } catch {
                state = .failed(nil, "应用内安装暂不可用，仍可下载安装包。")
            }
        }
        let timer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.checkIfDue() }
        }
        timer.tolerance = 300
        self.timer = timer
        checkIfDue()
    }

    private func checkIfDue() {
        if let lastSuccess, Date().timeIntervalSince(lastSuccess) < 6 * 3600 { return }
        check()
    }

    func check() {
        if let sparkle {
            if pendingInstallation == nil { sparkle.checkForUpdates(nil) }
            return
        }
        guard task == nil else { return }
        guard let version = ReleaseVersion(currentVersion) else {
            state = .failed(nil, "无法识别当前应用的版本号。")
            return
        }
        state = .checking
        task = Task {
            var pending: UpdateAsset?
            defer { task = nil }
            do {
                if let asset = try await client.latest(after: version) {
                    pending = asset
                    if let file = await client.cached(asset) {
                        state = .ready(asset, file)
                    } else if automaticallyDownloads {
                        try await fetch(asset)
                    } else {
                        state = .available(asset)
                    }
                } else {
                    state = .current
                }
                lastSuccess = Date()
            } catch {
                report(error, asset: pending)
            }
        }
    }

    func performPrimaryAction() {
        switch state {
        case .installReady:
            if let pendingInstallation {
                state = .installing(pendingInstallation.version)
                pendingInstallation.install()
            }
        case .installing:
            break
        case .available(let asset), .failed(.some(let asset), _):
            download(asset)
        case .ready(let asset, let file):
            if FileManager.default.fileExists(atPath: file.path) {
                NSWorkspace.shared.activateFileViewerSelecting([file])
            } else {
                download(asset)
            }
        default:
            check()
        }
    }

    func installationWasCanceled() {
        if let pendingInstallation {
            state = .installReady(pendingInstallation.version)
        }
    }

    func feedURLString(for updater: SPUUpdater) -> String? {
        let arch = UpdateClient.architecture
        return "https://github.com/JohnVIP/Kairos/releases/latest/download/appcast-\(arch).xml"
    }

    func updater(_ updater: SPUUpdater, willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock install: @escaping () -> Void) -> Bool {
        pendingInstallation = (item.displayVersionString, install)
        state = .installReady(item.displayVersionString)
        return true
    }

    func updater(_ updater: SPUUpdater, didFinishUpdateCycleFor updateCheck: SPUUpdateCheck, error: (any Error)?) {
        guard let error = error as NSError? else { return }
        pendingInstallation = nil
        if error.domain == SUSparkleErrorDomain, error.code == Int(SUError.noUpdateError.rawValue) {
            state = .current
        } else {
            state = .failed(nil, "应用内更新未完成。可重新检查，或从发行记录下载安装包。")
        }
    }

    private func download(_ asset: UpdateAsset) {
        guard task == nil else { return }
        task = Task {
            defer { task = nil }
            do {
                try await fetch(asset)
                lastSuccess = Date()
            } catch {
                report(error, asset: asset)
            }
        }
    }

    private func fetch(_ asset: UpdateAsset) async throws {
        state = .downloading(asset)
        let file = try await client.download(asset)
        state = .ready(asset, file)
    }

    private func report(_ error: Error, asset: UpdateAsset?) {
        lastSuccess = nil
        let message: String
        switch error {
        case UpdateError.integrity:
            message = "安装包校验失败，请重试。"
        case UpdateError.missingAsset:
            message = "本机的安装包尚未就绪，请稍后检查。"
        default:
            message = asset == nil ? "检查更新失败，请稍后重试。" : "下载失败，请检查网络或磁盘空间后重试。"
        }
        state = .failed(asset, message)
    }
}
