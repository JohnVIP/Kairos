import Foundation

extension Notification.Name {
    static let kairosTodosDidChange = Notification.Name("kairosTodosDidChange")
}

struct TodoItem: Codable, Equatable, Identifiable {
    let id: UUID
    var title: String
    var isCompleted: Bool
    var createdAt: Date
    var completedAt: Date?

    init(
        id: UUID = UUID(),
        title: String,
        isCompleted: Bool = false,
        createdAt: Date = Date(),
        completedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
        self.createdAt = createdAt
        self.completedAt = completedAt
    }
}

struct DailyTodoSummary: Equatable {
    let total: Int
    let completed: Int
    let visibleItems: [TodoItem]
    let overflowCount: Int

    var isEmpty: Bool { total == 0 }
    var allCompleted: Bool { total > 0 && completed == total }
}

final class TodoStore {
    static let shared = TodoStore()

    private struct StorageEnvelope: Codable {
        var version: Int = 1
        var byDate: [String: [TodoItem]]
    }

    private let lock = NSLock()
    private let storageURL: URL
    private var byDate: [String: [TodoItem]] = [:]
    private(set) var revision: Int = 0
    var onChange: (() -> Void)?

    init(storageURL: URL? = nil) {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Kairos", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.storageURL = storageURL ?? folder.appendingPathComponent("todos-v1.json")
        load()
    }

    func items(for day: CivilDate) -> [TodoItem] {
        lock.withLock { byDate[day.description] ?? [] }
    }

    func hasItems(for day: CivilDate) -> Bool {
        lock.withLock { !(byDate[day.description]?.isEmpty ?? true) }
    }

    func hasIncompleteItems(for day: CivilDate) -> Bool {
        lock.withLock { byDate[day.description]?.contains(where: { !$0.isCompleted }) ?? false }
    }

    func summary(for day: CivilDate) -> DailyTodoSummary {
        let list = items(for: day)
        let completed = list.filter(\.isCompleted).count
        if list.count <= 3 {
            return DailyTodoSummary(total: list.count, completed: completed, visibleItems: list, overflowCount: 0)
        }
        let prioritized = list.filter { !$0.isCompleted } + list.filter(\.isCompleted)
        return DailyTodoSummary(
            total: list.count,
            completed: completed,
            visibleItems: Array(prioritized.prefix(2)),
            overflowCount: list.count - 2
        )
    }

    @discardableResult
    func add(title: String, for day: CivilDate, now: Date = Date()) -> TodoItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let item = TodoItem(title: trimmed, isCompleted: false, createdAt: now, completedAt: nil)
        mutateLocked {
            byDate[day.description, default: []].append(item)
        }
        return item
    }

    @discardableResult
    func toggle(id: UUID, for day: CivilDate, now: Date = Date()) -> TodoItem? {
        var updated: TodoItem?
        mutateLocked {
            guard var list = byDate[day.description],
                  let index = list.firstIndex(where: { $0.id == id }) else { return }
            list[index].isCompleted.toggle()
            list[index].completedAt = list[index].isCompleted ? now : nil
            byDate[day.description] = list
            updated = list[index]
        }
        return updated
    }

    @discardableResult
    func updateTitle(id: UUID, title: String, for day: CivilDate) -> TodoItem? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var updated: TodoItem?
        mutateLocked {
            guard var list = byDate[day.description],
                  let index = list.firstIndex(where: { $0.id == id }) else { return }
            list[index].title = trimmed
            byDate[day.description] = list
            updated = list[index]
        }
        return updated
    }

    @discardableResult
    func delete(id: UUID, for day: CivilDate) -> Bool {
        var removed = false
        mutateLocked {
            guard var list = byDate[day.description] else { return }
            let before = list.count
            list.removeAll { $0.id == id }
            removed = list.count != before
            if list.isEmpty {
                byDate.removeValue(forKey: day.description)
            } else {
                byDate[day.description] = list
            }
        }
        return removed
    }

    @discardableResult
    func clearCompleted(for day: CivilDate) -> Int {
        var removed = 0
        mutateLocked {
            guard var list = byDate[day.description] else { return }
            let before = list.count
            list.removeAll { $0.isCompleted }
            removed = before - list.count
            if list.isEmpty {
                byDate.removeValue(forKey: day.description)
            } else {
                byDate[day.description] = list
            }
        }
        return removed
    }

    func pendingCarryOverCount(before day: CivilDate, lookbackDays: Int = 7) -> Int {
        guard lookbackDays > 0 else { return 0 }
        return lock.withLock {
            let existingTitles = Set((byDate[day.description] ?? []).filter { !$0.isCompleted }.map(\.title))
            var seen = existingTitles
            var count = 0
            for offset in 1...lookbackDays {
                let pastKey = day.adding(days: -offset).description
                for item in byDate[pastKey] ?? [] where !item.isCompleted {
                    if seen.insert(item.title).inserted {
                        count += 1
                    }
                }
            }
            return count
        }
    }

    @discardableResult
    func carryOverIncomplete(to targetDay: CivilDate, lookbackDays: Int = 7, now: Date = Date()) -> Int {
        guard lookbackDays > 0 else { return 0 }
        var movedCount = 0
        mutateLocked {
            var targetList = byDate[targetDay.description] ?? []
            var existingTitles = Set(targetList.filter { !$0.isCompleted }.map(\.title))
            for offset in stride(from: lookbackDays, through: 1, by: -1) {
                let pastKey = targetDay.adding(days: -offset).description
                guard let pastList = byDate[pastKey], !pastList.isEmpty else { continue }
                var remaining: [TodoItem] = []
                for var item in pastList {
                    if item.isCompleted {
                        remaining.append(item)
                    } else {
                        if existingTitles.insert(item.title).inserted {
                            item.createdAt = now
                            targetList.append(item)
                            movedCount += 1
                        }
                    }
                }
                if remaining.isEmpty {
                    byDate.removeValue(forKey: pastKey)
                } else {
                    byDate[pastKey] = remaining
                }
            }
            if !targetList.isEmpty {
                byDate[targetDay.description] = targetList
            }
        }
        return movedCount
    }

    func daysWithTodos(in days: [CivilDate]) -> Set<CivilDate> {
        lock.withLock {
            var result: Set<CivilDate> = []
            for day in days where !(byDate[day.description]?.isEmpty ?? true) {
                result.insert(day)
            }
            return result
        }
    }

    private func mutateLocked(_ work: () -> Void) {
        let shouldNotify: Bool = lock.withLock {
            let before = byDate
            work()
            guard byDate != before else { return false }
            revision += 1
            saveLocked()
            return true
        }
        guard shouldNotify else { return }
        if Thread.isMainThread {
            PaperPainter.clearCache()
            onChange?()
            NotificationCenter.default.post(name: .kairosTodosDidChange, object: self)
        } else {
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                PaperPainter.clearCache()
                self.onChange?()
                NotificationCenter.default.post(name: .kairosTodosDidChange, object: self)
            }
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: storageURL) else { return }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        if let envelope = try? decoder.decode(StorageEnvelope.self, from: data) {
            byDate = envelope.byDate
        }
    }

    private func saveLocked() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let envelope = StorageEnvelope(version: 1, byDate: byDate)
        guard let data = try? encoder.encode(envelope) else { return }
        let directory = storageURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? data.write(to: storageURL, options: .atomic)
    }
}
