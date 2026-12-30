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

    func testMonthGridCoversFullMonthAcrossYearAndLeapBoundaries() {
        let dec2026 = CivilDate(year: 2026, month: 12, day: 31)
        let mondayGrid = dec2026.monthGridDays(monday: true)
        XCTAssertEqual(mondayGrid.count % 7, 0)
        XCTAssertEqual(mondayGrid.first?.description, "2026-11-30")
        XCTAssertTrue(mondayGrid.contains(dec2026))
        XCTAssertEqual(mondayGrid.last?.description, "2027-01-03")

        let sundayGrid = dec2026.monthGridDays(monday: false)
        XCTAssertEqual(sundayGrid.count % 7, 0)
        XCTAssertEqual(sundayGrid.first?.description, "2026-11-29")
        XCTAssertEqual(sundayGrid.last?.description, "2027-01-02")

        let leapFeb = CivilDate(year: 2028, month: 2, day: 15)
        let leapGrid = leapFeb.monthGridDays(monday: true)
        XCTAssertTrue(leapGrid.contains(CivilDate(year: 2028, month: 2, day: 29)))
    }

    func testMonthPickerOverlaySupportsMonthSwitchingSelectionAndFocusReturn() throws {
        let day = CivilDate(year: 2026, month: 12, day: 31)
        let scene = CalendarSceneView(store: CalendarStore(clock: FixedClock(now: day.noonDate(), calendar: .kairos)))
        let initialChildren = try XCTUnwrap(scene.accessibilityChildren() as? [NSAccessibilityElement])
        // Clean paper face exposes: month button + play menu + weather strip + AI event card (today button hidden on today).
        XCTAssertEqual(initialChildren.count, 4)
        let monthBtn = try XCTUnwrap(initialChildren.first { $0.accessibilityLabel()?.contains("整月日历") == true })

        // Press month button via VoiceOver -> opens full month overlay.
        XCTAssertTrue(monthBtn.accessibilityPerformPress())
        XCTAssertTrue(scene.isMonthPickerOpen)
        XCTAssertEqual(scene.monthPickerDisplayedMonth, CivilDate(year: 2026, month: 12, day: 1))

        let monthDates = scene.monthPickerAccessibleDates()
        XCTAssertGreaterThanOrEqual(monthDates.count, 28)
        XCTAssertTrue(monthDates.contains { $0.accessibilityLabel()?.contains("2026年12月31日，星期四，今天") == true && $0.isAccessibilitySelected() && $0.accessibilityValue() as? String == "已选中" })

        // Move focus +1 day across year boundary -> auto-switches displayed month to Jan 2027.
        scene.monthPickerMoveFocus(byDays: 1)
        XCTAssertEqual(scene.monthPickerFocusedDay.description, "2027-01-01")
        XCTAssertEqual(scene.monthPickerDisplayedMonth.description, "2027-01-01")

        // Commit focused day -> jumps calendar to 2027-01-01 and closes picker, restoring focus to monthButton.
        scene.monthPickerCommitFocusedDay()
        XCTAssertFalse(scene.isMonthPickerOpen)
        XCTAssertEqual(scene.store.viewingDay.description, "2027-01-01")
        XCTAssertEqual(scene.focusTarget, .monthButton)

        // After leaving today, "回到今天" accessibility child becomes available (5 children total).
        let updatedChildren = try XCTUnwrap(scene.accessibilityChildren() as? [NSAccessibilityElement])
        XCTAssertEqual(updatedChildren.count, 5)
        XCTAssertTrue(updatedChildren.contains { $0.accessibilityLabel()?.contains("回到今天") == true })

        // Shift month backward and dismiss without changing viewingDay.
        scene.openMonthPicker(returnFocus: .monthButton)
        scene.monthPickerShiftMonth(by: -1)
        XCTAssertEqual(scene.monthPickerDisplayedMonth.description, "2026-12-01")
        scene.dismissMonthPicker()
        XCTAssertFalse(scene.isMonthPickerOpen)
        XCTAssertEqual(scene.store.viewingDay.description, "2027-01-01")
        XCTAssertEqual(scene.focusTarget, .monthButton)
    }

    func testKeyboardNavigationAndFocusReturnAfterDetailClose() {
        let day = CivilDate(year: 2026, month: 12, day: 25)
        let scene = CalendarSceneView(store: CalendarStore(clock: FixedClock(now: day.noonDate(), calendar: .kairos)))
        XCTAssertNil(scene.focusTarget)

        // Tab cycles: monthButton -> playButton -> almanacWeather -> aiCard -> nil
        scene.advanceFocus(backward: false)
        XCTAssertEqual(scene.focusTarget, .monthButton)
        scene.advanceFocus(backward: false)
        XCTAssertEqual(scene.focusTarget, .playButton)
        scene.advanceFocus(backward: false)
        XCTAssertEqual(scene.focusTarget, .almanacWeather)

        // Open weather detail from focused weather area, then dismiss -> focus returns to almanacWeather.
        scene.openWeatherDetail(returnFocus: .almanacWeather)
        XCTAssertTrue(scene.isDetailOpen)
        scene.dismissDetail()
        XCTAssertFalse(scene.isDetailOpen)
        XCTAssertEqual(scene.focusTarget, .almanacWeather)

        // Advance to AI card, open AI detail, then dismiss -> focus returns to aiCard.
        scene.advanceFocus(backward: false)
        XCTAssertEqual(scene.focusTarget, .aiCard)
        scene.openAIDetail(returnFocus: .aiCard)
        XCTAssertTrue(scene.isDetailOpen)
        scene.dismissDetail()
        XCTAssertFalse(scene.isDetailOpen)
        XCTAssertEqual(scene.focusTarget, .aiCard)

        // Final Tab exits focus cleanly.
        scene.advanceFocus(backward: false)
        XCTAssertNil(scene.focusTarget)
    }

    func testHoverTargetsMatchInteractiveHitZonesAndClearAtRest() {
        let day = CivilDate(year: 2026, month: 12, day: 25)
        let scene = CalendarSceneView(store: CalendarStore(clock: FixedClock(now: day.noonDate(), calendar: .kairos)))
        XCTAssertNil(scene.hoverTarget)

        // Former fortnight grid area and hero numeral center are now pure quiet paper (nil hover).
        XCTAssertNil(scene.hitHoverTarget(at: CGPoint(x: DesignMetrics.paperOriginX + 170, y: DesignMetrics.paperOriginY + 95)))
        XCTAssertNil(scene.hitHoverTarget(at: CGPoint(x: DesignMetrics.paperOriginX + 170, y: DesignMetrics.paperOriginY + 200)))
        // Top-left month header opens full month calendar.
        XCTAssertEqual(scene.hitHoverTarget(at: CGPoint(x: DesignMetrics.paperOriginX + 45, y: DesignMetrics.paperOriginY + 48)), .monthButton)
        // Lunar / weather strip.
        XCTAssertEqual(scene.hitHoverTarget(at: CGPoint(x: DesignMetrics.paperOriginX + 200, y: DesignMetrics.paperOriginY + 320)), .almanacWeather)
        // AI event card.
        XCTAssertEqual(scene.hitHoverTarget(at: CGPoint(x: DesignMetrics.paperOriginX + 170, y: DesignMetrics.paperOriginY + 410)), .aiCard)
        // Top metal binding ring (only hoverable when position is unlocked).
        let ringPoint = CGPoint(x: DesignMetrics.paperOriginX + DesignMetrics.ringCenters[0], y: DesignMetrics.paperOriginY - 10)
        XCTAssertEqual(scene.hitHoverTarget(at: ringPoint), .binding)
        scene.lockedPosition = true
        XCTAssertNil(scene.hitHoverTarget(at: ringPoint))
        scene.lockedPosition = false

        // Today button only interactive when viewing another day.
        let todayBtnPoint = CGPoint(x: DesignMetrics.paperOriginX + 280, y: DesignMetrics.paperOriginY + 56)
        XCTAssertNil(scene.hitHoverTarget(at: todayBtnPoint))
        scene.jump(to: day.adding(days: 1))
        XCTAssertEqual(scene.hitHoverTarget(at: todayBtnPoint), .todayButton)
    }
}

extension CalendarCoreTests {
    @MainActor func testBackgroundDateNotificationsKeepHiddenCalendarAliveWithoutOpeningMail() async {
        let first = CivilDate(year: 2026, month: 12, day: 30)
        let clock = MutableClock(now: first.noonDate())
        let desktop = DesktopWindowController(store: CalendarStore(clock: clock))
        desktop.hideCalendar()
        let delegate = AppDelegate(desktop: desktop)
        delegate.observeCalendar()

        let notifications: [(NotificationCenter, Notification.Name)] = [
            (.default, .NSCalendarDayChanged),
            (.default, .NSSystemClockDidChange),
            (.default, .NSSystemTimeZoneDidChange),
            (NSWorkspace.shared.notificationCenter, NSWorkspace.didWakeNotification)
        ]
        for (offset, (center, notification)) in notifications.enumerated() {
            let changed = first.adding(days: offset + 1)
            clock.now = changed.noonDate()
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                DispatchQueue.global().async {
                    center.post(name: notification, object: nil)
                    DispatchQueue.main.async { continuation.resume() }
                }
            }
            XCTAssertEqual(desktop.store.today, changed)
            XCTAssertEqual(desktop.store.viewingDay, changed)
            XCTAssertNil(delegate.postOffice)
            XCTAssertEqual(desktop.window?.isVisible, false)
        }
    }
}
