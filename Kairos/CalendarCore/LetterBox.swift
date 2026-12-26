import Foundation

struct Letter: Codable, Identifiable, Equatable {
    let id: UUID
    let written: CivilDate
    var due: CivilDate
    var opened: Bool
    let message: String

    enum State: String { case sealed = "已封存", arrived = "待拆", read = "已读" }

    func state(on today: CivilDate) -> State {
        if opened { return .read }
        return today >= due ? .arrived : .sealed
    }
}

final class LetterBox {
    static let shared = LetterBox()
    static let limit = 500
    enum Failure: LocalizedError {
        case text, date, unavailable, damaged
        var errorDescription: String? {
            switch self {
            case .text: return "请写下 1 至 500 个字。"
            case .date: return "收信日必须晚于今天。"
            case .unavailable: return "信件状态已发生变化，请重新选择。"
            case .damaged: return "无法读取本机信箱，已停止写入以保护原文件。"
            }
        }
    }

    private let url: URL
    private(set) var letters = [Letter]()
    private(set) var damaged = false
    var onChange: (() -> Void)?

    init(url: URL? = nil) {
        self.url = url ?? URL.applicationSupportDirectory.appending(path: "Kairos/letters-v1.json")
        do {
            letters = try JSONDecoder().decode([Letter].self, from: Data(contentsOf: self.url))
        } catch CocoaError.fileReadNoSuchFile {
            letters = []
        } catch {
            damaged = true
        }
    }

    func arrivals(on today: CivilDate) -> Int {
        letters.filter { $0.state(on: today) == .arrived }.count
    }

    private func save(_ next: [Letter]) throws {
        guard !damaged else { throw Failure.damaged }
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(next).write(to: url, options: .atomic)
        letters = next
        onChange?()
    }

    @discardableResult func send(_ text: String, due: CivilDate, today: CivilDate) throws -> Letter {
        let message = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, message.count <= Self.limit else { throw Failure.text }
        guard due > today else { throw Failure.date }
        let letter = Letter(id: UUID(), written: today, due: due, opened: false, message: message)
        try save([letter] + letters)
        return letter
    }

    func changeDate(_ id: UUID, to date: CivilDate, today: CivilDate) throws {
        guard date > today else { throw Failure.date }
        guard let i = letters.firstIndex(where: { $0.id == id }), letters[i].state(on: today) == .sealed
        else { throw Failure.unavailable }
        var next = letters
        next[i].due = date
        try save(next)
    }

    func unseal(_ id: UUID, today: CivilDate) throws -> String {
        guard let i = letters.firstIndex(where: { $0.id == id }), letters[i].state(on: today) != .sealed
        else { throw Failure.unavailable }
        var next = letters
        if !next[i].opened {
            next[i].opened = true
            try save(next)
        }
        return next[i].message
    }

    func remove(_ id: UUID) throws {
        try save(letters.filter { $0.id != id })
    }
}
