import AppKit

enum SingleInstance {
    static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }

    static func existingInstance() -> NSRunningApplication? {
        guard let bundleID = Bundle.main.bundleIdentifier else { return nil }
        let current = ProcessInfo.processInfo.processIdentifier
        return NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
            .first { $0.processIdentifier != current && !$0.isTerminated }
    }

    @discardableResult
    static func handOffIfNeeded() -> Bool {
        guard !isRunningTests, let existing = existingInstance() else { return false }
        existing.activate(options: [])
        return true
    }
}
