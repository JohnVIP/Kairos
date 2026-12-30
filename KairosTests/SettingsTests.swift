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

    func testStatusBarStyleDefaultsToDynamicCalendarIconAndPersists() {
        let suite = "kairos.statusbar.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = SettingsStore(defaults: defaults)
        XCTAssertEqual(store.statusBarStyle, .dynamicCalendarIcon)
        for style in StatusBarDisplayStyle.allCases {
            store.statusBarStyle = style
            XCTAssertEqual(SettingsStore(defaults: defaults).statusBarStyle, style)
        }
    }

    func testStatusBarPresenterCoversAllModesAndFallbacks() throws {
        let day = CivilDate(year: 2026, month: 12, day: 26)
        let solstice = CivilDate(year: 2026, month: 12, day: 22)
        let newYear = CivilDate(year: 2027, month: 1, day: 1)
        let shanghai = WeatherLocation(name: "上海", region: "上海市", country: "中国",
                                       latitude: 31.23, longitude: 121.47, isAutomatic: true)
        let weather = DailyWeather(date: day.description, weatherCode: 0, tempMaxC: 2, tempMinC: -3,
                                   precipitationProbability: 0, currentTempC: 0, apparentTempC: -6,
                                   humidity: 38, windSpeedKmh: 14, updatedAt: Date())
        let liveWeather = WeatherDisplayState.available(weather, location: shanghai, isLiveToday: true, offline: false)
        let cachedWeather = WeatherDisplayState.available(weather, location: shanghai, isLiveToday: false, offline: true)

        // 1. Dynamic calendar icon (default)
        let dyn = StatusBarPresenter.content(style: .dynamicCalendarIcon, today: day, weatherState: liveWeather, temperatureUnit: .celsius)
        XCTAssertTrue(dyn.title.isEmpty)
        XCTAssertEqual(dyn.image?.isTemplate, true)
        XCTAssertEqual(dyn.image?.size, StatusBarIconRenderer.iconSize)
        XCTAssertTrue(dyn.toolTip.contains("2026年12月26日"))
        XCTAssertTrue(dyn.toolTip.contains("上海 0°C 晴"))

        // 2. App brand monochrome icon
        let appIcon = StatusBarPresenter.content(style: .appIcon, today: day, weatherState: liveWeather, temperatureUnit: .celsius)
        XCTAssertTrue(appIcon.title.isEmpty)
        XCTAssertEqual(appIcon.image?.isTemplate, true)
        XCTAssertEqual(appIcon.image?.size, StatusBarIconRenderer.iconSize)

        // 3. App name
        let name = StatusBarPresenter.content(style: .appName, today: day, weatherState: liveWeather, temperatureUnit: .celsius)
        XCTAssertNil(name.image)
        XCTAssertEqual(name.title, "知时")

        // 4. Day number
        let num = StatusBarPresenter.content(style: .dayNumber, today: day, weatherState: liveWeather, temperatureUnit: .celsius)
        XCTAssertNil(num.image)
        XCTAssertEqual(num.title, "26")

        // 5. Full date
        let full = StatusBarPresenter.content(style: .fullDate, today: day, weatherState: liveWeather, temperatureUnit: .celsius)
        XCTAssertNil(full.image)
        XCTAssertEqual(full.title, "12月26日 周六")

        // 6. Lunar / solar term / festival
        let lunarOrdinary = StatusBarPresenter.content(style: .lunar, today: day, weatherState: liveWeather, temperatureUnit: .celsius)
        XCTAssertEqual(lunarOrdinary.title, "冬月十八")
        let lunarSolstice = StatusBarPresenter.content(style: .lunar, today: solstice, weatherState: .hidden, temperatureUnit: .celsius)
        XCTAssertEqual(lunarSolstice.title, "冬至")
        let lunarNewYear = StatusBarPresenter.content(style: .lunar, today: newYear, weatherState: .hidden, temperatureUnit: .celsius)
        XCTAssertEqual(lunarNewYear.title, "元旦")

        // 7. Weather (Celsius, Fahrenheit, cached non-live, and hidden fallback)
        let wxC = StatusBarPresenter.content(style: .weather, today: day, weatherState: liveWeather, temperatureUnit: .celsius)
        XCTAssertEqual(wxC.image?.isTemplate, true)
        XCTAssertEqual(wxC.title, "0°C")
        XCTAssertFalse(wxC.isFallback)

        let wxF = StatusBarPresenter.content(style: .weather, today: day, weatherState: liveWeather, temperatureUnit: .fahrenheit)
        XCTAssertEqual(wxF.title, "32°F")

        let wxCached = StatusBarPresenter.content(style: .weather, today: day, weatherState: cachedWeather, temperatureUnit: .celsius)
        XCTAssertEqual(wxCached.title, "高 2°C")

        let wxFallback = StatusBarPresenter.content(style: .weather, today: day, weatherState: .hidden, temperatureUnit: .celsius)
        XCTAssertTrue(wxFallback.isFallback)
        XCTAssertEqual(wxFallback.image?.isTemplate, true)
        XCTAssertTrue(wxFallback.title.isEmpty)
        XCTAssertTrue(wxFallback.toolTip.contains("天气已隐藏"))

        // 8. Icon + weather (available and fallback)
        let combo = StatusBarPresenter.content(style: .iconAndWeather, today: day, weatherState: liveWeather, temperatureUnit: .celsius)
        XCTAssertFalse(combo.isFallback)
        XCTAssertEqual(combo.image?.isTemplate, true)
        XCTAssertGreaterThan(combo.image?.size.width ?? 0, 30)
        XCTAssertEqual(combo.title, "0°C")

        let comboFallback = StatusBarPresenter.content(style: .iconAndWeather, today: day, weatherState: .needsSetup, temperatureUnit: .celsius)
        XCTAssertTrue(comboFallback.isFallback)
        XCTAssertEqual(comboFallback.image?.size, StatusBarIconRenderer.iconSize)

        // Optional visual preview contact sheet when requested.
        if ProcessInfo.processInfo.environment["KAIROS_SAVE_STATUSBAR_PREVIEW"] == "1" {
            let sheetSize = NSSize(width: 460, height: 112)
            let rep = try XCTUnwrap(NSBitmapImageRep(
                bitmapDataPlanes: nil,
                pixelsWide: Int(sheetSize.width * 2),
                pixelsHigh: Int(sheetSize.height * 2),
                bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
            ))
            rep.size = sheetSize
            NSGraphicsContext.saveGraphicsState()
            let gctx = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: rep))
            NSGraphicsContext.current = gctx
            let samples: [StatusBarContent] = [
                StatusBarPresenter.content(style: .appIcon, today: day, weatherState: liveWeather, temperatureUnit: .celsius),
                StatusBarPresenter.content(style: .dynamicCalendarIcon, today: CivilDate(year: 2027, month: 1, day: 1), weatherState: liveWeather, temperatureUnit: .celsius),
                dyn,
                name,
                num,
                full,
                lunarOrdinary,
                wxC,
                combo
            ]
            for (row, dark) in [(0, false), (1, true)] {
                let barRect = NSRect(x: 0, y: CGFloat(row == 0 ? 56 : 0), width: sheetSize.width, height: 56)
                (dark ? NSColor(hex: 0x1f2321) : NSColor(hex: 0xebeae6)).setFill()
                barRect.fill()
                let fg: NSColor = dark ? .white : .black
                var x: CGFloat = 14
                let cy = barRect.midY
                for item in samples {
                    if let img = item.image {
                        let tinted = NSImage(size: img.size, flipped: false) { rect in
                            img.draw(in: rect)
                            fg.set()
                            rect.fill(using: .sourceAtop)
                            return true
                        }
                        tinted.draw(in: NSRect(x: x, y: cy - img.size.height / 2, width: img.size.width, height: img.size.height))
                        x += img.size.width + (item.title.isEmpty ? 0 : 4)
                    }
                    if !item.title.isEmpty {
                        let attr = NSAttributedString(string: item.title, attributes: [
                            .font: NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular),
                            .foregroundColor: fg
                        ])
                        let sz = attr.size()
                        attr.draw(at: NSPoint(x: x, y: cy - sz.height / 2))
                        x += sz.width
                    }
                    x += 14
                }
            }
            NSGraphicsContext.restoreGraphicsState()
            let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
            try png.write(to: FileManager.default.temporaryDirectory.appendingPathComponent("kairos-statusbar-preview.png"))
        }
    }
}

extension SettingsTests {
    @MainActor func testPreferenceNavigationAndInputFeedback() throws {
        let controller = PreferencesWindowController(desktop: DesktopWindowController())
        let window = try XCTUnwrap(controller.window)
        defer { window.orderOut(nil) }
        controller.show(focusCity: true)
        let root = try XCTUnwrap(window.contentView)
        let scroll = try XCTUnwrap(root.subviews.compactMap { $0 as? NSScrollView }.first)
        let doc = try XCTUnwrap(scroll.documentView)
        let nav = root.subviews.flatMap(\.subviews).compactMap { $0 as? NSButton }
        func fields() -> [NSTextField] {
            doc.subviews.compactMap { $0 as? NSTextField }.filter { !$0.isHidden }
        }
        func pressReturn(_ field: NSTextField) throws {
            window.makeFirstResponder(field)
            let editor = try XCTUnwrap(field.currentEditor() as? NSTextView)
            XCTAssertTrue(controller.control(field, textView: editor, doCommandBy: #selector(NSResponder.insertNewline(_:))))
        }
        let city = try XCTUnwrap(fields().first { $0.isEditable })
        XCTAssertNotNil(city.currentEditor())
        try pressReturn(city)
        XCTAssertTrue(fields().contains { $0.stringValue.contains("请输入城市名") })
        window.setContentSize(window.contentMinSize)
        for title in ["外观与纸面", "日历与内容", "天气", "菜单栏与启动", "尺寸校准"] {
            let button = try XCTUnwrap(nav.first { $0.title == title })
            XCTAssertTrue(button.sendAction(button.action, to: button.target))
            XCTAssertTrue(fields().contains { $0.stringValue == title })
            XCTAssertEqual(scroll.contentView.bounds.minY, 0, accuracy: 1)
            for view in doc.subviews where !view.isHidden {
                XCTAssertTrue(doc.bounds.contains(view.frame), "\(title) \(view)")
            }
        }
        let measurement = try XCTUnwrap(fields().first { $0.isEditable })
        measurement.stringValue = "0"
        try pressReturn(measurement)
        XCTAssertTrue(fields().contains { $0.stringValue.contains("请输入大于") })
        controller.show(focusUpdates: true)
        XCTAssertTrue(fields().contains { $0.stringValue == "软件更新" })
        XCTAssertTrue(doc.subviews.compactMap { $0 as? NSButton }.contains { !$0.isHidden && $0.title == "检查更新" })
    }
}

extension SettingsTests {
    func testUpdateSelectsOnlyNewerStableReleaseForCurrentArchitecture() throws {
        let current = try XCTUnwrap(ReleaseVersion("0.6.4"))
        func release(prerelease: Bool = false, draft: Bool = false, armURLHost: String = "github.com") throws -> GitHubRelease {
            let checksum = String(repeating: "a", count: 64)
            let assets = ["arm64", "x86_64"].map { arch in
                let name = "Kairos-0.6.10-macos-\(arch).dmg"
                let host = arch == "arm64" ? armURLHost : "github.com"
                return ["name": name, "state": "uploaded", "size": 20,
                        "digest": "sha256:\(checksum)",
                        "browser_download_url": "https://\(host)/JohnVIP/Kairos/releases/download/v0.6.10/\(name)"] as [String: Any]
            }
            let json = try JSONSerialization.data(withJSONObject: [
                "tag_name": "v0.6.10", "draft": draft, "prerelease": prerelease, "assets": assets
            ])
            return try JSONDecoder().decode(GitHubRelease.self, from: json)
        }
        XCTAssertEqual(try release().update(after: current, architecture: "arm64")?.name, "Kairos-0.6.10-macos-arm64.dmg")
        XCTAssertEqual(try release().update(after: current, architecture: "x86_64")?.name, "Kairos-0.6.10-macos-x86_64.dmg")
        XCTAssertNil(try release(prerelease: true).update(after: current, architecture: "arm64"))
        XCTAssertNil(try release(draft: true).update(after: current, architecture: "arm64"))
        XCTAssertNil(try release().update(after: XCTUnwrap(ReleaseVersion("0.6.10")), architecture: "arm64"))
        XCTAssertNil(try release().update(after: XCTUnwrap(ReleaseVersion("1.0.0")), architecture: "arm64"))
        XCTAssertThrowsError(try release(armURLHost: "example.com").update(after: current, architecture: "arm64"))
        XCTAssertNil(ReleaseVersion("0.6.5-beta.1"))
    }

    func testUpdateRejectsCorruptOrTruncatedInstaller() throws {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: file) }
        let asset = UpdateAsset(version: try XCTUnwrap(ReleaseVersion("0.6.5")),
                                url: URL(fileURLWithPath: "/Kairos-test.dmg"),
                                sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
                                bytes: 3)
        try Data("abc".utf8).write(to: file)
        XCTAssertTrue(try UpdateClient.matches(file, asset: asset))
        try Data("abd".utf8).write(to: file)
        XCTAssertFalse(try UpdateClient.matches(file, asset: asset))
        try Data("ab".utf8).write(to: file)
        XCTAssertFalse(try UpdateClient.matches(file, asset: asset))
    }
}
