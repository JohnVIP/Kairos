import AppKit

protocol GestureAdapterDelegate: AnyObject {
    func gestureAdapterDidBegin(_ adapter: GestureAdapter, gestureID: UUID, direction: TurnDirection)
    func gestureAdapterDidUpdate(_ adapter: GestureAdapter, progress: Double)
    func gestureAdapterDidEnd(_ adapter: GestureAdapter, gestureID: UUID, commit: Bool)
    func gestureAdapterDidEnqueue(_ adapter: GestureAdapter, direction: TurnDirection)
}

final class GestureAdapter {
    weak var delegate: GestureAdapterDelegate?
    private(set) var gestureID: UUID?
    private var direction: TurnDirection?
    private var displacement = CGPoint.zero
    private var isVertical = false
    private var progress = 0.0
    private var ownsTurn = false
    var travel: CGFloat = 250
    var engineIdle = true

    func reset() {
        gestureID = nil
        direction = nil
        displacement = .zero
        progress = 0
        ownsTurn = false
    }

    func handleScroll(_ event: NSEvent) {
        handleScroll(
            phase: event.phase, momentum: event.momentumPhase,
            dx: event.scrollingDeltaX, dy: event.scrollingDeltaY
        )
    }

    func handleScroll(phase: NSEvent.Phase, momentum: NSEvent.Phase, dx: CGFloat, dy: CGFloat) {
        guard momentum.isEmpty, !phase.isEmpty, !phase.contains(.mayBegin) else { return }
        if phase.contains(.cancelled) {
            cancelActive()
            return
        }
        if phase.contains(.began) {
            cancelActive()
            gestureID = UUID()
        }
        guard gestureID != nil else { return }

        update(x: displacement.x + dx, y: displacement.y + dy, travel: travel)
        if phase.contains(.ended) { finish() }
    }

    func handleDragChanged(deltaX: CGFloat, deltaY: CGFloat) {
        if gestureID == nil { gestureID = UUID() }
        update(x: deltaX, y: deltaY, travel: travel * 0.95)
    }

    func handleDragEnded() { finish() }

    func cancelActive() {
        let id = ownsTurn ? gestureID : nil
        reset()
        if let id { delegate?.gestureAdapterDidEnd(self, gestureID: id, commit: false) }
    }

    private func update(x: CGFloat, y: CGFloat, travel: CGFloat) {
        displacement = CGPoint(x: x, y: y)
        if direction == nil, let gestureID, max(abs(x), abs(y)) >= 10 {
            isVertical = abs(y) >= abs(x)
            let initial = (isVertical ? y : x) <= 0 ? TurnDirection.next : .previous
            direction = initial
            ownsTurn = engineIdle
            if ownsTurn { delegate?.gestureAdapterDidBegin(self, gestureID: gestureID, direction: initial) }
        }
        guard let direction else { return }
        let signed = -(isVertical ? y : x) * CGFloat(direction.rawValue)
        progress = Double(PageGeometry.resistantProgress(displacement: signed, travel: travel))
        if ownsTurn {
            delegate?.gestureAdapterDidUpdate(self, progress: direction == .next ? progress : 1 - progress)
        }
    }

    private func finish() {
        let id = gestureID
        let direction = direction
        let owned = ownsTurn
        let commit = progress >= 0.42
        reset()
        guard let id, let direction else { return }
        if owned {
            delegate?.gestureAdapterDidEnd(self, gestureID: id, commit: commit)
        } else if commit {
            delegate?.gestureAdapterDidEnqueue(self, direction: direction)
        }
    }
}
