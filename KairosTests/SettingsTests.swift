import AppKit
import XCTest
@testable import Kairos

final class SettingsTests: XCTestCase {
    func testHolidayPaperRepeatsAcrossYearsAndRespectsSetting() {
        for year in [2026, 2027, 2030] {
            let christmas = CivilDate(year: year, month: 12, day: 25)
            let newYear = CivilDate(year: year, month: 1, day: 1)
            let yearEnd = CivilDate(year: year, month: 12, day: 31)
            XCTAssertEqual(PaperTheme.resolve(day: christmas, dark: true).kind, .forest)
            XCTAssertEqual(PaperTheme.resolve(day: christmas, dark: true, festivalEnabled: false).kind, .graphite)
            XCTAssertEqual(PaperTheme.resolve(day: newYear, dark: true).festivalLabel, "元旦")
            XCTAssertEqual(PaperTheme.resolve(day: yearEnd, dark: false).festivalLabel, "岁末")
        }
    }

    func testSettingsPersistAppearanceAndWeekStart() {
        let suite = "kairos.settings.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = SettingsStore(defaults: defaults)
        store.appearance = .graphite
        store.weekStart = .sunday
        store.festivalEnabled = false
        store.refreshInterval = .daily
        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.appearance, .graphite)
        XCTAssertEqual(reloaded.weekStart, .sunday)
        XCTAssertFalse(reloaded.festivalEnabled)
        XCTAssertEqual(reloaded.refreshInterval, .daily)
        defaults.removePersistentDomain(forName: suite)
    }

    func testSundayWeekStart() {
        let friday = CivilDate(year: 2026, month: 12, day: 25)
        XCTAssertEqual(friday.startOfWeek(monday: false), CivilDate(year: 2026, month: 12, day: 20))
        XCTAssertEqual(friday.startOfWeek(monday: true), CivilDate(year: 2026, month: 12, day: 21))
    }

    func testFestivalCanBeDisabled() {
        let christmas = CivilDate(year: 2026, month: 12, day: 25)
        XCTAssertEqual(PaperTheme.resolve(day: christmas, dark: false, festivalEnabled: true).kind, .forest)
        XCTAssertEqual(PaperTheme.resolve(day: christmas, dark: false, festivalEnabled: false).kind, .ivory)
        XCTAssertEqual(PaperTheme.resolve(day: christmas, dark: true, festivalEnabled: false).kind, .graphite)
    }

    func testCalibrationUsesMeasuredPaperWidth() {
        let calibration = DisplayCalibration(pointsPerMillimeter: 340 / 105)
        let medium = CalendarLayout.mediumSceneSize(calibration: calibration)
        XCTAssertEqual(medium.width, DesignMetrics.sceneWidth, accuracy: 0.01)
        let larger = CalendarLayout.mediumSceneSize(calibration: DisplayCalibration(pointsPerMillimeter: 4))
        XCTAssertEqual(CalendarLayout.paperWidthPoints(windowWidth: larger.width), 420, accuracy: 0.01)
    }

    func testUnusuallySmallCalibrationKeepsDetailsReachable() {
        let calibration = DisplayCalibration(pointsPerMillimeter: 0.34)
        for size in CalendarSize.allCases {
            let window = CalendarLayout.windowSize(for: size, on: nil, calibration: calibration)
            XCTAssertGreaterThanOrEqual(window.width, 224)
            XCTAssertTrue(CalendarLayout.appliedScale(for: size, on: nil, calibration: calibration).constrained)
        }
        XCTAssertFalse(CalendarLayout.appliedScale(for: .small, on: nil).constrained)
    }

    func testCompactPanelCanAlignWithVisibleScreenTop() {
        let screen = NSRect(x: -1600, y: 40, width: 1600, height: 850)
        let panel = CalendarLayout.baseScene
        let origin = CalendarLayout.clampedOrigin(NSPoint(x: -100, y: 2000), size: panel, within: screen)
        XCTAssertEqual(origin.y + panel.height, screen.maxY)
        XCTAssertEqual(origin.x + panel.width, screen.maxX)
        XCTAssertLessThanOrEqual(DesignMetrics.paperOriginY, 34)
        XCTAssertLessThan(panel.width - DesignMetrics.paperWidth, 20)
    }

    func testAppearancePreferenceOverridesSystem() {
        XCTAssertFalse(AppearancePreference.ivory.resolvedDark(systemDark: true))
        XCTAssertTrue(AppearancePreference.graphite.resolvedDark(systemDark: false))
        XCTAssertTrue(AppearancePreference.system.resolvedDark(systemDark: true))
    }
}
