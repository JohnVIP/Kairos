import AppKit
import XCTest
@testable import Kairos

final class CalendarCoreTests: XCTestCase {
    func testYearBoundaryUsesCivilDays() {
        let day = CivilDate(year: 2026, month: 12, day: 31)
        XCTAssertEqual(day.adding(days: 1), CivilDate(year: 2027, month: 1, day: 1))
        XCTAssertEqual(CivilDate(year: 2027, month: 1, day: 1).adding(days: -1), day)
    }

    func testLeapDay() {
        let day = CivilDate(year: 2028, month: 2, day: 28)
        XCTAssertEqual(day.adding(days: 1), CivilDate(year: 2028, month: 2, day: 29))
        XCTAssertEqual(day.adding(days: 2), CivilDate(year: 2028, month: 3, day: 1))
    }

    func testMondayWeekStart() {
        let friday = CivilDate(year: 2026, month: 12, day: 25)
        XCTAssertEqual(friday.startOfWeekMonday(), CivilDate(year: 2026, month: 12, day: 21))
    }

    func testFollowAndBrowse() {
        var calendar = Calendar.kairos
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let clock = FixedClock(now: CivilDate(year: 2026, month: 12, day: 25).noonDate(calendar: calendar), calendar: calendar)
        let store = CalendarStore(clock: clock)
        XCTAssertEqual(store.viewingDay.description, "2026-12-25")
        store.turn(by: 1)
        XCTAssertEqual(store.mode, .browse)
        XCTAssertEqual(store.viewingDay.description, "2026-12-26")
        store.goToday()
        XCTAssertEqual(store.mode, .follow)
        XCTAssertEqual(store.viewingDay, store.today)
    }

    func testMidnightFollowAdvancesAndBrowseKeepsPage() {
        var calendar = Calendar.kairos
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let clock = MutableClock(now: CivilDate(year: 2026, month: 12, day: 31).noonDate(calendar: calendar), calendar: calendar)
        let follow = CalendarStore(clock: clock)
        clock.now = CivilDate(year: 2027, month: 1, day: 1).noonDate(calendar: calendar)
        XCTAssertTrue(follow.reconcileToday())
        XCTAssertEqual(follow.today.description, "2027-01-01")
        XCTAssertEqual(follow.viewingDay.description, "2026-12-31")
        XCTAssertEqual(follow.mode, .follow)

        let browseClock = MutableClock(now: CivilDate(year: 2026, month: 12, day: 31).noonDate(calendar: calendar), calendar: calendar)
        let browse = CalendarStore(clock: browseClock)
        browse.turn(by: -1)
        browseClock.now = CivilDate(year: 2027, month: 1, day: 2).noonDate(calendar: calendar)
        XCTAssertTrue(browse.reconcileToday())
        XCTAssertEqual(browse.mode, .browse)
        XCTAssertEqual(browse.viewingDay.description, "2026-12-30")
        XCTAssertEqual(browse.today.description, "2027-01-02")
    }

    func testWireTipsAndPunchedSheetStayRegistered() throws {
        let day = CivilDate(year: 2026, month: 12, day: 25)
        let look = PaperLook(dark: false, festivalEnabled: true, weekStartsOnMonday: true)
        let front = try XCTUnwrap(AssetStore.wireFront)
        let rear = try XCTUnwrap(AssetStore.wireBack)
        XCTAssertEqual(front.height, rear.height)
        XCTAssertEqual(front.width, rear.width)
        let metal = NSBitmapImageRep(cgImage: front)
        let density = CGFloat(front.width) / DesignMetrics.paperWidth
        XCTAssertEqual(CGFloat(front.height), DesignMetrics.bindingHeight * density)
        for scale: CGFloat in [1, 2] {
            let page = PaperPainter.pageTexture(day: day, today: day, look: look, scale: scale, punchHoles: true)
            let sheet = try XCTUnwrap(page.representations.first as? NSBitmapImageRep)
            for center in DesignMetrics.ringCenters {
                for offset in DesignMetrics.wireOffsets {
                    let x = center + offset
                    let wire = try XCTUnwrap(metal.colorAt(x: Int(x * density),
                        y: Int((DesignMetrics.bindingTop + DesignMetrics.holeY) * density)))
                    let hole = try XCTUnwrap(sheet.colorAt(x: Int(x * scale), y: Int(DesignMetrics.holeY * scale)))
                    XCTAssertGreaterThan(wire.alphaComponent, 0.95)
                    XCTAssertLessThan(hole.alphaComponent, 0.05)
                }
            }
        }
    }

    func testEveryStockFitsTheTurningSheetAtRetinaResolution() throws {
        for kind in [PaperKind.forest, .graphite, .ivory] {
            let stock = try XCTUnwrap(AssetStore.stock(for: kind))
            XCTAssertEqual(stock.width, Int(DesignMetrics.paperWidth * 2))
            XCTAssertEqual(stock.height, Int(DesignMetrics.sheetHeight * 2))
        }
    }

    func testRetinaSceneKeepsTheRightEdgeOfThePaper() {
        PaperPainter.clearCache()
        let day = CivilDate(year: 2026, month: 12, day: 25)
        let image = PaperPainter.scene(day: day, today: day, look: PaperLook.current(systemDark: true), scale: 2)
        guard let rep = image.representations.compactMap({ $0 as? NSBitmapImageRep }).first else {
            return XCTFail("scene bitmap missing")
        }
        XCTAssertEqual(rep.pixelsWide, Int((DesignMetrics.sceneWidth * 2).rounded()))
        XCTAssertEqual(rep.pixelsHigh, Int((DesignMetrics.sceneHeight * 2).rounded()))
        let x = Int(((DesignMetrics.paperOriginX + DesignMetrics.paperWidth - 12) * 2).rounded())
        let y = Int(((DesignMetrics.paperOriginY + 120) * 2).rounded())
        guard let color = rep.colorAt(x: x, y: y) else {
            return XCTFail("right edge sample missing")
        }
        XCTAssertGreaterThan(color.alphaComponent, 0.5)
    }
}
