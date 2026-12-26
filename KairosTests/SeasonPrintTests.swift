import AppKit
import XCTest
@testable import Kairos

final class SeasonPrintTests: XCTestCase {
    private let winter = SeasonPrint(year: 2026, season: .winter)

    func testVolumesTrackExistingAlmanacAcrossLeapYears() {
        for year in [1901, 2000, 2025, 2026, 2027, 2028, 2100] {
            let pages = SeasonPrint.Season.allCases.map { SeasonPrint(year: year, season: $0) }
            let entries = pages.flatMap(\.impressions)
            XCTAssertEqual(Set(entries.map(\.name)).count, 24)
            XCTAssertEqual(entries.map(\.day), entries.map(\.day).sorted())
            for page in pages {
                XCTAssertEqual(page.impressions.count, 6)
                for impression in page.impressions {
                    XCTAssertEqual(LunarCalendar.solarTerm(for: impression.day), impression.name)
                    XCTAssertEqual(SeasonPrint(containing: impression.day), page)
                }
            }
        }
    }

    func testJanuaryBelongsToPreviousWinterUntilBeginningOfSpring() throws {
        let first = try XCTUnwrap(SeasonPrint(year: 2027, season: .spring).impressions.first)
        XCTAssertEqual(SeasonPrint(containing: first.day.adding(days: -1)), winter)
        XCTAssertEqual(SeasonPrint(containing: first.day).season, .spring)
        XCTAssertEqual(winter.impressions.suffix(2).map(\.name), ["小寒", "大寒"])
        XCTAssertEqual(winter.impressions.last?.day.year, 2027)
    }

    func testCatchUpPersistsRejectsDuplicateAndLocksFuture() throws {
        let suite = "kairos.prints.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let album = PrintCollection(defaults: defaults)
        let today = CivilDate(year: 2026, month: 12, day: 26)
        XCTAssertFalse(album.stamp(winter, index: 1, today: today))
        for i in 0..<4 {
            XCTAssertTrue(album.stamp(winter, index: i, today: today))
            XCTAssertFalse(album.stamp(winter, index: i, today: today))
        }
        XCTAssertFalse(album.stamp(winter, index: 4, today: today))
        let again = PrintCollection(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        XCTAssertEqual(again.count(winter), 4)
        XCTAssertEqual(again.count(SeasonPrint(year: 2025, season: .winter)), 0)
        XCTAssertEqual(again.count(SeasonPrint(year: 2026, season: .spring)), 0)
        for i in 4...5 {
            XCTAssertTrue(again.stamp(winter, index: i, today: winter.impressions[i].day))
        }
        XCTAssertFalse(again.stamp(winter, index: 6, today: today))
        XCTAssertEqual(again.count(winter), 6)
    }

    func testDistinctLayersAndExport() throws {
        for season in SeasonPrint.Season.allCases {
            let volume = SeasonPrint(year: 2026, season: season)
            let layers = try (0...6).map { count -> Data in
                let art = SeasonArtwork(page: volume, count: count, dark: season == .winter)
                return try XCTUnwrap(art.image(pixels: 144)?.dataProvider?.data) as Data
            }
            XCTAssertEqual(Set(layers).count, 7)
        }
        let file = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).png")
        defer { try? FileManager.default.removeItem(at: file) }
        XCTAssertThrowsError(try SeasonArtwork(page: winter, count: 5, dark: true).writeWallpaper(to: file))
        try SeasonArtwork(page: winter, count: 6, dark: true).writeWallpaper(to: file)
        let bitmap = try XCTUnwrap(NSBitmapImageRep(data: Data(contentsOf: file)))
        XCTAssertEqual(bitmap.pixelsWide, 3840)
        XCTAssertEqual(bitmap.pixelsHigh, 2160)
    }

    @MainActor func testPanelStampSwitchAndRefresh() throws {
        let suite = "kairos.prints.ui.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let panel = SeasonPrintPanel(collection: PrintCollection(defaults: defaults))
        panel.frame = NSRect(origin: .zero, size: CalendarLayout.baseScene)
        let today = CivilDate(year: 2026, month: 12, day: 26)
        let look = PaperLook(dark: false, festivalEnabled: true, weekStartsOnMonday: true)
        panel.show(day: today, today: today, look: look)
        for _ in 0..<5 { panel.performAction() }
        XCTAssertEqual(panel.printed, 4)
        let tabs = try XCTUnwrap(panel.subviews.compactMap { $0 as? NSSegmentedControl }.first)
        XCTAssertEqual(tabs.label(forSegment: 3), "冬 · 4")
        let labels = panel.subviews.compactMap { $0 as? NSTextField }
        XCTAssertTrue(labels.contains { $0.stringValue.hasPrefix("已印 · 冬至") })
        panel.select(year: 2026, season: .spring)
        XCTAssertFalse(labels.contains { $0.stringValue.hasPrefix("已印") })
        for _ in 0..<6 { panel.performAction() }
        XCTAssertEqual(panel.printed, 6)
        XCTAssertEqual(tabs.label(forSegment: 0), "春 ✓")
        panel.updateIfVisible(day: today, today: today, look: look)
        XCTAssertEqual(panel.page.season, .spring)
        panel.select(year: 2027, season: .summer)
        panel.performAction()
        XCTAssertEqual(panel.printed, 0)
        panel.dismiss()
        panel.show(day: today, today: today, look: look)
        XCTAssertEqual(panel.printed, 4)
        panel.updateIfVisible(day: today, today: winter.impressions[4].day, look: look)
        panel.performAction()
        XCTAssertEqual(panel.printed, 5)
        panel.dismiss()
    }

    @MainActor func testSceneRestoresFocusAndDoesNotChangeDate() {
        let scene = CalendarSceneView(store: CalendarStore())
        let day = scene.store.viewingDay
        scene.openWeatherDetail(returnFocus: .almanacWeather)
        scene.openPrints()
        XCTAssertTrue(scene.isPrintsOpen)
        XCTAssertFalse(scene.isDetailOpen)
        scene.openMonthPicker()
        XCTAssertFalse(scene.isPrintsOpen)
        XCTAssertTrue(scene.isMonthPickerOpen)
        scene.openPrints()
        XCTAssertFalse(scene.isMonthPickerOpen)
        scene.subviews.compactMap { $0 as? SeasonPrintPanel }.first?.dismiss()
        XCTAssertFalse(scene.isOverlayOpen)
        XCTAssertEqual(scene.focusTarget, .almanacWeather)
        XCTAssertEqual(day, scene.store.viewingDay)
    }

    @MainActor func testPrintKeyboardAndAlmanacEntryInCalendarPanel() throws {
        let day = CivilDate(year: 2026, month: 12, day: 26)
        let scene = CalendarSceneView(store: CalendarStore(clock: FixedClock(now: day.noonDate(), calendar: .kairos)))
        let window = CalendarPanel(contentRect: scene.bounds, styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
        window.contentView = scene
        window.makeFirstResponder(scene)
        func press(_ code: UInt16, _ text: String, _ modifiers: NSEvent.ModifierFlags = []) throws {
            let event = try XCTUnwrap(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: modifiers,
                                                      timestamp: 0, windowNumber: window.windowNumber,
                                                      context: nil, characters: text, charactersIgnoringModifiers: text,
                                                      isARepeat: false, keyCode: code))
            window.sendEvent(event)
        }
        try press(35, "p", .option)
        let panel = try XCTUnwrap(scene.subviews.compactMap { $0 as? SeasonPrintPanel }.first)
        XCTAssertTrue(window.firstResponder === panel)
        XCTAssertEqual(panel.page.season, .winter)
        try press(123, "\u{f702}")
        XCTAssertEqual(panel.page.season, .autumn)
        try press(124, "\u{f703}")
        XCTAssertEqual(panel.page.season, .winter)
        try press(53, "\u{1b}")
        XCTAssertFalse(scene.isOverlayOpen)
        XCTAssertTrue(window.firstResponder === scene)

        try press(13, "w", .option)
        XCTAssertTrue(scene.isDetailOpen)
        func buttons(in view: NSView) -> [NSButton] {
            view.subviews.compactMap { $0 as? NSButton } + view.subviews.flatMap { buttons(in: $0) }
        }
        let entry = try XCTUnwrap(buttons(in: scene).first { $0.title.contains("岁时印谱") })
        XCTAssertFalse(entry.isHiddenOrHasHiddenAncestor)
        entry.performClick(nil)
        XCTAssertFalse(scene.isDetailOpen)
        XCTAssertTrue(scene.isPrintsOpen)
        let seasons = try XCTUnwrap(panel.subviews.compactMap { $0 as? NSSegmentedControl }.first)
        seasons.selectedSegment = 0
        XCTAssertTrue(seasons.sendAction(seasons.action, to: seasons.target))
        XCTAssertEqual(panel.page.season, .spring)
        let close = try XCTUnwrap(buttons(in: panel).first { $0.toolTip == "关闭印谱" })
        close.performClick(nil)
        XCTAssertFalse(scene.isOverlayOpen)
        XCTAssertEqual(scene.store.viewingDay, day)
    }
}
