import AppKit
import XCTest
@testable import Kairos

final class PageTurnEngineTests: XCTestCase {
    func testOneGestureCommitsOnce() {
        let engine = PageTurnEngine(day: CivilDate(year: 2026, month: 12, day: 25))
        let id = UUID()
        XCTAssertTrue(engine.begin(gestureID: id, direction: .next))
        engine.update(progress: 0.7)
        XCTAssertEqual(engine.end(gestureID: id, commit: true), CivilDate(year: 2026, month: 12, day: 26))
        XCTAssertNil(engine.end(gestureID: id, commit: true))
        engine.finishSettle()
        XCTAssertEqual(engine.viewingDay.description, "2026-12-26")
        XCTAssertEqual(engine.commitCount, 1)
    }

    func testCancelKeepsDay() {
        let engine = PageTurnEngine(day: CivilDate(year: 2026, month: 12, day: 25))
        let id = UUID()
        _ = engine.begin(gestureID: id, direction: .next)
        engine.update(progress: 0.2)
        _ = engine.end(gestureID: id, commit: false)
        engine.finishSettle()
        XCTAssertEqual(engine.viewingDay.description, "2026-12-25")
        XCTAssertEqual(engine.commitCount, 0)
    }

    func testQueueAcceptsTenIndependentTurns() {
        let engine = PageTurnEngine(day: CivilDate(year: 2026, month: 12, day: 25))
        let id = UUID()
        _ = engine.begin(gestureID: id, direction: .next)
        for _ in 0..<10 {
            XCTAssertTrue(engine.enqueue(.next))
        }
        XCTAssertFalse(engine.enqueue(.next))
        _ = engine.end(gestureID: id, commit: true)
        engine.finishSettle()
        var turns = 1
        while let direction = engine.dequeue() {
            let nextID = UUID()
            XCTAssertTrue(engine.begin(gestureID: nextID, direction: direction))
            _ = engine.end(gestureID: nextID, commit: true)
            engine.finishSettle()
            turns += 1
        }
        XCTAssertEqual(turns, 11)
        XCTAssertEqual(engine.viewingDay.description, "2027-01-05")
    }

    func testReversalKeepsOriginalDirectionAndCancelsOnCrossingOrigin() {
        let delegate = GestureProbe()
        let adapter = GestureAdapter()
        adapter.delegate = delegate
        adapter.handleDragChanged(deltaX: 0, deltaY: -35)
        adapter.handleDragChanged(deltaX: -200, deltaY: 190)
        adapter.handleDragEnded()
        XCTAssertEqual(delegate.directions, [.next])
        XCTAssertEqual(delegate.progress.last, 0)
        XCTAssertEqual(delegate.commits, [false])
    }

    func testScrollMomentumAndUnphasedWheelDoNotStartTurns() {
        let delegate = GestureProbe()
        let adapter = GestureAdapter()
        adapter.delegate = delegate
        adapter.handleScroll(phase: [], momentum: [], dx: 0, dy: -70)
        adapter.handleScroll(phase: .began, momentum: [], dx: 0, dy: -30)
        adapter.handleScroll(phase: .changed, momentum: [], dx: 0, dy: -170)
        adapter.handleScroll(phase: .ended, momentum: [], dx: 0, dy: 0)
        adapter.handleScroll(phase: [], momentum: .changed, dx: 0, dy: -200)
        XCTAssertEqual(delegate.directions, [.next])
        XCTAssertEqual(delegate.commits, [true])
        XCTAssertNil(adapter.gestureID)
    }

    func testInterruptInvalidatesAnUnfinishedTurn() {
        let day = CivilDate(year: 2026, month: 12, day: 25)
        let engine = PageTurnEngine(day: day)
        let stale = UUID()
        XCTAssertTrue(engine.begin(gestureID: stale, direction: .next))
        _ = engine.end(gestureID: stale, commit: true)
        _ = engine.enqueue(.next)
        engine.interrupt()
        XCTAssertEqual(engine.viewingDay, day)
        XCTAssertTrue(engine.pending.isEmpty)
        XCTAssertTrue(engine.begin(gestureID: UUID(), direction: .previous))
        XCTAssertNil(engine.end(gestureID: stale, commit: true))
        XCTAssertEqual(engine.phase, .tracking)
    }

    func testDeferredGestureStartingFromAnIdleSceneCanRun() {
        let scene = CalendarSceneView(store: CalendarStore())
        let initial = scene.store.viewingDay
        let finished = expectation(description: "Deferred turn settled")
        scene.onDayChange = { day in
            XCTAssertEqual(day, initial.adding(days: 1))
            finished.fulfill()
        }
        scene.gestureAdapterDidEnqueue(GestureAdapter(), direction: .next)
        wait(for: [finished], timeout: 2)
        XCTAssertTrue(scene.engine.isIdle)
        XCTAssertTrue(scene.engine.pending.isEmpty)
    }

    func testPaperMeshStartsFlatAndStaysWithinCompactCanvas() {
        var mesh = Array(repeating: PaperVertex(x: 0, y: 0, depth: 0, u: 0, v: 0, facing: 0),
                         count: PageGeometry.vertexCount)
        mesh.withUnsafeMutableBufferPointer { PageGeometry.writeMesh(progress: 0, into: $0) }
        XCTAssertEqual(mesh.first!.facing, 1)
        let bottom = 1 - 2 * (DesignMetrics.paperOriginY + DesignMetrics.sheetHeight) / DesignMetrics.sceneHeight
        XCTAssertEqual(mesh.last!.y, Float(bottom), accuracy: 0.0001)
        for progress in stride(from: 0.0, through: 1.0, by: 0.05) {
            mesh.withUnsafeMutableBufferPointer { PageGeometry.writeMesh(progress: progress, into: $0) }
            XCTAssertTrue(mesh.allSatisfy { abs($0.x) <= 1 && abs($0.y) <= 1 && $0.depth > 0 && $0.depth < 1 })
        }
        XCTAssertEqual(mesh.last!.facing, -1, accuracy: 0.0001)
    }

    func testPageMotionSettlesWithoutOvershootAtAnyReleaseSpeed() {
        for speed: CGFloat in [-8, 0, 0.6, 1.6, 10] {
            var last: CGFloat = 0
            for frame in 0...160 {
                let p = PageMotion.fraction(time: CGFloat(frame) / 160, initialSpeed: speed)
                XCTAssertGreaterThanOrEqual(p, last)
                XCTAssertLessThanOrEqual(p, 1)
                last = p
            }
            XCTAssertEqual(last, 1)
        }
        XCTAssertLessThan(PageMotion.fraction(time: 0.01, initialSpeed: 0), 0.001)
        XCTAssertGreaterThan(PageMotion.fraction(time: 0.99, initialSpeed: 0), 0.999)
    }

    func testFlickAndReversalStayContinuousAcrossRefreshRates() {
        for hz in [60.0, 120.0] {
            var p: CGFloat = 0
            for _ in 0..<Int(hz / 5) {
                let next = PageMotion.follow(from: p, to: 0.92, elapsed: 1 / hz)
                XCTAssertLessThanOrEqual(next - p, 2 / hz)
                p = next
            }
            XCTAssertEqual(p, 0.37, accuracy: 0.001)
            let reversed = PageMotion.follow(from: p, to: 0, elapsed: 1 / hz)
            XCTAssertLessThan(reversed, p)
            XCTAssertGreaterThan(reversed, 0)
            XCTAssertEqual(PageMotion.follow(from: 1 - p, to: 1, elapsed: 1 / hz), 1 - reversed, accuracy: 0.001)
        }
        XCTAssertLessThan(PageMotion.follow(from: 0, to: 0.92, elapsed: 0.5), 0.07)
    }

    func testSingleTurnAndCancelTimingKeepBurstResponsive() {
        let full = PageMotion.duration(distance: 1, cancelling: false, pending: 0)
        XCTAssertEqual(full, 1.32, accuracy: 0.001)
        let partial = PageMotion.duration(distance: 0.4, cancelling: false, pending: 0)
        XCTAssertLessThan(partial, full)
        XCTAssertLessThan(PageMotion.duration(distance: 0.4, cancelling: true, pending: 0), partial)
        let burst = (0...8).reduce(full) {
            $0 + PageMotion.duration(distance: 1, cancelling: false, pending: $1)
        }
        XCTAssertLessThan(burst - 9 * 0.18, 7)
    }

    func testCurlFollowsTheGrabbedSideAndShadowFollowsTheFold() {
        let empty = PaperVertex(x: 0, y: 0, depth: 0, u: 0, v: 0, facing: 0)
        var mesh = Array(repeating: empty, count: PageGeometry.vertexCount)
        var shadow = Array(repeating: empty, count: PageGeometry.shadowCount)
        let stride = PageGeometry.columns + 1
        let hinge = Float(1 - 2 * DesignMetrics.paperOriginY / DesignMetrics.sceneHeight)
        XCTAssertEqual(PageGeometry.indices.count, PageGeometry.rows * PageGeometry.columns * 6)
        XCTAssertEqual(Int(PageGeometry.indices.max()!), mesh.count - 1)
        for bias: CGFloat in [-1, 1] {
            mesh.withUnsafeMutableBufferPointer { vertices in
                shadow.withUnsafeMutableBufferPointer { edge in
                    PageGeometry.writeMesh(progress: 0.45, bias: bias, into: vertices, shadow: edge)
                }
            }
            for column in 0...PageGeometry.columns {
                XCTAssertEqual(mesh[column].y, hinge, accuracy: 0.00001)
                let bottom = (0...PageGeometry.rows).map { mesh[$0 * stride + column].y }.min()!
                XCTAssertEqual(shadow[2 * column].y, bottom, accuracy: 0.00001)
            }
            let slope = mesh.last!.y - mesh[mesh.count - stride].y
            XCTAssertGreaterThan(slope * Float(bias), 0.05)
        }
    }

    func testFutureDayDoesNotInventNews() {
        let today = CivilDate(year: 2026, month: 12, day: 25)
        XCTAssertEqual(NewsRepository.shared.card(for: today.adding(days: 1), today: today).title, "等这一天到来")
    }

    func testFixtureSampleStaysLabeled() {
        XCTAssertTrue(FixtureNews.sample.isFixture)
        XCTAssertTrue(FixtureNews.sample.sourceLabel.contains("示例"))
    }

    func testLayoutClampsToScreen() {
        let size = NSSize(width: 400, height: 440)
        let screen = NSScreen.main!
        let clamped = CalendarLayout.clampedOrigin(NSPoint(x: -80, y: -40), size: size, on: screen)
        XCTAssertGreaterThanOrEqual(clamped.x, screen.visibleFrame.minX)
        XCTAssertGreaterThanOrEqual(clamped.y, screen.visibleFrame.minY)
        let window = CalendarLayout.windowSize(for: .medium, on: screen)
        XCTAssertLessThanOrEqual(window.height, screen.visibleFrame.height * 0.80 + 1)
    }

    func testFlipFrameMetricsPercentileAndReverseCancelKeepsViewingDay() {
        var metrics = FlipFrameMetrics()
        for ms in [2.1, 2.4, 2.8, 3.0, 3.2, 3.5, 4.0, 4.1, 5.0, 6.2] {
            metrics.record(drawMs: ms, intervalMs: 8.33)
        }
        XCTAssertEqual(metrics.medianDrawMs, 3.5, accuracy: 0.5)
        XCTAssertLessThan(metrics.p95DrawMs, 8.33)
        XCTAssertEqual(metrics.medianIntervalMs, 8.33, accuracy: 0.01)

        // Prewarm + reverse cancel must leave viewingDay unchanged and flipView hidden.
        let initial = CivilDate(year: 2026, month: 12, day: 25)
        let scene = CalendarSceneView(store: CalendarStore(clock: FixedClock(now: initial.noonDate(), calendar: .kairos)))
        scene.prewarmNow()
        let gestureID = UUID()
        let adapter = GestureAdapter()
        scene.gestureAdapterDidBegin(adapter, gestureID: gestureID, direction: .next)
        scene.gestureAdapterDidUpdate(adapter, progress: 0.25)
        scene.gestureAdapterDidEnd(adapter, gestureID: gestureID, commit: false)
        let idle = expectation(description: "Reverse cancel returned cleanly")
        if scene.engine.isIdle {
            idle.fulfill()
        } else {
            scene.onTurnIdle = { idle.fulfill() }
        }
        wait(for: [idle], timeout: 2)
        XCTAssertEqual(scene.store.viewingDay, initial)
        XCTAssertTrue(scene.isFlipViewHidden)
    }
}


private final class GestureProbe: GestureAdapterDelegate {
    var directions: [TurnDirection] = []
    var progress: [Double] = []
    var commits: [Bool] = []

    func gestureAdapterDidBegin(_ adapter: GestureAdapter, gestureID: UUID, direction: TurnDirection) {
        directions.append(direction)
    }

    func gestureAdapterDidUpdate(_ adapter: GestureAdapter, progress: Double) {
        self.progress.append(progress)
    }

    func gestureAdapterDidEnd(_ adapter: GestureAdapter, gestureID: UUID, commit: Bool) {
        commits.append(commit)
    }

    func gestureAdapterDidEnqueue(_ adapter: GestureAdapter, direction: TurnDirection) {
        XCTFail("Unexpected deferred gesture")
    }
}
