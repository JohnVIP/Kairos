import Foundation

enum TurnDirection: Int {
    case previous = -1
    case next = 1
}

enum TurnPhase: Equatable {
    case idle
    case tracking
    case settlingCommit
    case settlingCancel
}

struct TurnSnapshot: Equatable {
    var phase: TurnPhase
    var from: CivilDate
    var to: CivilDate
    var direction: TurnDirection
    var progress: Double
    var pendingCount: Int
    var commitCount: Int
}

final class PageTurnEngine {
    private(set) var viewingDay: CivilDate
    private(set) var phase: TurnPhase = .idle
    private(set) var direction: TurnDirection = .next
    private(set) var progress: Double = 0
    private(set) var fromDay: CivilDate
    private(set) var toDay: CivilDate
    private(set) var pending: [TurnDirection] = []
    private(set) var commitCount = 0
    private(set) var activeGestureID: UUID?
    let maxQueue = 10

    init(day: CivilDate) {
        viewingDay = day
        fromDay = day
        toDay = day
    }

    var snapshot: TurnSnapshot {
        TurnSnapshot(
            phase: phase,
            from: fromDay,
            to: toDay,
            direction: direction,
            progress: progress,
            pendingCount: pending.count,
            commitCount: commitCount
        )
    }

    var isIdle: Bool { phase == .idle }

    func syncDay(_ day: CivilDate) {
        guard phase == .idle else { return }
        viewingDay = day
        fromDay = day
        toDay = day
        progress = 0
    }

    @discardableResult
    func begin(gestureID: UUID, direction: TurnDirection) -> Bool {
        if phase == .idle {
            startTracking(gestureID: gestureID, direction: direction)
            return true
        }
        return enqueue(direction)
    }

    func update(progress: Double) {
        guard phase == .tracking else { return }
        self.progress = min(1, max(0, progress))
    }

    func reverse(to direction: TurnDirection, progress: Double) {
        guard phase == .tracking else { return }
        self.direction = direction
        fromDay = viewingDay
        toDay = viewingDay.adding(days: direction.rawValue)
        self.progress = min(1, max(0, progress))
    }

    @discardableResult
    func end(gestureID: UUID, commit: Bool) -> CivilDate? {
        guard phase == .tracking, activeGestureID == gestureID else { return nil }
        phase = commit ? .settlingCommit : .settlingCancel
        progress = commit ? (direction == .next ? 1 : 0) : (direction == .next ? 0 : 1)
        return commit ? toDay : viewingDay
    }

    func finishSettle() {
        if phase == .settlingCommit {
            viewingDay = toDay
            commitCount += 1
        }
        phase = .idle
        activeGestureID = nil
        fromDay = viewingDay
        toDay = viewingDay
        progress = 0
    }

    @discardableResult
    func enqueue(_ direction: TurnDirection) -> Bool {
        if pending.count >= maxQueue { return false }
        pending.append(direction)
        return true
    }

    func dequeue() -> TurnDirection? {
        guard phase == .idle, !pending.isEmpty else { return nil }
        return pending.removeFirst()
    }

    func cancelPending() {
        pending.removeAll()
    }

    func interrupt() {
        pending.removeAll()
        phase = .idle
        activeGestureID = nil
        syncDay(viewingDay)
    }

    func jump(to day: CivilDate) {
        pending.removeAll()
        phase = .idle
        activeGestureID = nil
        viewingDay = day
        fromDay = day
        toDay = day
        progress = 0
        commitCount += 1
    }

    private func startTracking(gestureID: UUID, direction: TurnDirection) {
        self.direction = direction
        activeGestureID = gestureID
        fromDay = viewingDay
        toDay = viewingDay.adding(days: direction.rawValue)
        progress = direction == .next ? 0 : 1
        phase = .tracking
    }
}
