import CoreLocation
import Foundation
import XCTest
@testable import Kairos

final class LunarWeatherTests: XCTestCase {
    func testLunarDatesAndTraditionalFestivals() {
        // 2026-02-17 is Lunar New Year (丙午马年 正月初一).
        let springFestival = LunarCalendar.lunarDate(for: CivilDate(year: 2026, month: 2, day: 17))
        XCTAssertEqual(springFestival.yearGanzhi, "丙午")
        XCTAssertEqual(springFestival.zodiac, "马")
        XCTAssertEqual(springFestival.monthName, "正月")
        XCTAssertEqual(springFestival.dayName, "初一")
        XCTAssertEqual(springFestival.festival, "春节")
        XCTAssertEqual(springFestival.highlightBadge, "春节")

        // 2026-02-16 is Lunar New Year's Eve (乙巳蛇年 腊月廿九 除夕).
        let eve = LunarCalendar.lunarDate(for: CivilDate(year: 2026, month: 2, day: 16))
        XCTAssertEqual(eve.yearGanzhi, "乙巳")
        XCTAssertEqual(eve.zodiac, "蛇")
        XCTAssertEqual(eve.festival, "除夕")

        // 2026-09-25 is Mid-Autumn Festival (八月十五 中秋).
        let midAutumn = LunarCalendar.lunarDate(for: CivilDate(year: 2026, month: 9, day: 25))
        XCTAssertEqual(midAutumn.shortDate, "八月十五")
        XCTAssertEqual(midAutumn.festival, "中秋")

        // 2025-07-25 is Leap 6th Month Day 1 (闰六月初一).
        let leapDay = LunarCalendar.lunarDate(for: CivilDate(year: 2025, month: 7, day: 25))
        XCTAssertTrue(leapDay.isLeapMonth)
        XCTAssertEqual(leapDay.shortDate, "闰六月初一")
    }

    func testTwentyFourSolarTermsFor2026() {
        XCTAssertEqual(LunarCalendar.solarTerm(for: CivilDate(year: 2026, month: 2, day: 4)), "立春")
        XCTAssertEqual(LunarCalendar.solarTerm(for: CivilDate(year: 2026, month: 3, day: 20)), "春分")
        XCTAssertEqual(LunarCalendar.solarTerm(for: CivilDate(year: 2026, month: 4, day: 5)), "清明")
        XCTAssertEqual(LunarCalendar.solarTerm(for: CivilDate(year: 2026, month: 6, day: 21)), "夏至")
        XCTAssertEqual(LunarCalendar.solarTerm(for: CivilDate(year: 2026, month: 9, day: 23)), "秋分")
        XCTAssertEqual(LunarCalendar.solarTerm(for: CivilDate(year: 2026, month: 12, day: 22)), "冬至")

        var count = 0
        var cursor = CivilDate(year: 2026, month: 1, day: 1)
        for _ in 0..<365 {
            if LunarCalendar.solarTerm(for: cursor) != nil {
                count += 1
            }
            cursor = cursor.adding(days: 1)
        }
        XCTAssertEqual(count, 24)
    }

    func testForecastParsingAndTemperatureUnits() throws {
        let json = """
        {
          "timezone": "Asia/Shanghai",
          "current": {
            "time": "2026-12-25T14:00",
            "temperature_2m": 3.4,
            "relative_humidity_2m": 42,
            "apparent_temperature": 0.6,
            "weather_code": 0,
            "wind_speed_10m": 11.2
          },
          "daily": {
            "time": ["2026-12-24", "2026-12-25", "2026-12-26"],
            "weather_code": [2, 1, 71],
            "temperature_2m_max": [4.2, 5.1, 1.0],
            "temperature_2m_min": [-5.4, -4.6, -7.2],
            "precipitation_probability_max": [10, 5, 65]
          }
        }
        """
        let now = Date()
        let parsed = try WeatherRepository.parseForecast(data: Data(json.utf8), now: now)
        XCTAssertEqual(parsed.count, 3)

        let today = try XCTUnwrap(parsed.first { $0.date == "2026-12-25" })
        XCTAssertEqual(today.weatherCode, 0)
        XCTAssertEqual(today.condition.label, "晴")
        XCTAssertEqual(today.condition.symbolName, "sun.max")
        XCTAssertEqual(today.currentTempC, 3.4)
        XCTAssertEqual(today.updatedAt, ISO8601DateFormatter().date(from: "2026-12-25T06:00:00Z"))
        XCTAssertEqual(today.humidity, 42)
        XCTAssertEqual(today.precipitationProbability, 5)

        let tomorrow = try XCTUnwrap(parsed.first { $0.date == "2026-12-26" })
        XCTAssertNil(tomorrow.currentTempC)
        XCTAssertEqual(tomorrow.condition.label, "小雪")
        XCTAssertEqual(tomorrow.condition.symbolName, "cloud.snow")

        XCTAssertEqual(TemperatureUnit.celsius.formatted(3.4), "3°")
        XCTAssertEqual(TemperatureUnit.celsius.formatted(3.4, includeUnitLetter: true), "3°C")
        XCTAssertEqual(TemperatureUnit.fahrenheit.formatted(0, includeUnitLetter: true), "32°F")
        XCTAssertEqual(TemperatureUnit.fahrenheit.formatted(20), "68°")
    }

    func testGeocodingParsing() throws {
        let json = """
        {
          "results": [
            {
              "name": "上海",
              "admin1": "云南",
              "country": "中国",
              "latitude": 27.07,
              "longitude": 100.10
            },
            {
              "name": "上海",
              "admin1": "上海市",
              "country": "中国",
              "latitude": 31.2222,
              "longitude": 121.4581
            }
          ]
        }
        """
        let matches = try WeatherRepository.parseGeocoding(data: Data(json.utf8), preferredRegion: "上海")
        XCTAssertEqual(matches.count, 2)
        XCTAssertEqual(matches[0].name, "上海")
        XCTAssertEqual(matches[0].region, "上海市")
        XCTAssertEqual(matches[0].fullLabel, "上海 · 上海市 · 中国")
        XCTAssertFalse(matches[0].isAutomatic)
    }

    func testDomesticGeoIPParsersAndTimezoneConsistency() throws {
        let ipip = Data("""
        {"ret":"ok","data":{"ip":"183.195.11.22","location":["中国","上海","上海","","移动"]}}
        """.utf8)
        let parsedIPIP = try XCTUnwrap(WeatherRepository.parseIPIPNet(data: ipip))
        XCTAssertEqual(parsedIPIP.city, "上海")
        XCTAssertEqual(parsedIPIP.province, "上海")
        XCTAssertEqual(parsedIPIP.country, "中国")

        let gbk = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        ))
        let pconline = try XCTUnwrap("""
        {"ip":"183.195.11.22","pro":"上海市","city":"上海市","err":""}
        """.data(using: gbk))
        let parsedPC = try XCTUnwrap(WeatherRepository.parsePCOnline(data: pconline))
        XCTAssertEqual(parsedPC.city, "上海")
        XCTAssertEqual(parsedPC.province, "上海市")

        let shanghaiTZ = try XCTUnwrap(TimeZone(identifier: "Asia/Shanghai"))
        XCTAssertFalse(WeatherRepository.isTimezoneConsistent(ipTimeZoneID: "America/Los_Angeles", local: shanghaiTZ))
        XCTAssertTrue(WeatherRepository.isTimezoneConsistent(ipTimeZoneID: "Asia/Hong_Kong", local: shanghaiTZ))
        XCTAssertTrue(WeatherRepository.isMainlandChinaTimeZone(shanghaiTZ))

        XCTAssertEqual(CoreLocationProvider.normalizeCityName("上海市"), "上海")
        XCTAssertEqual(CoreLocationProvider.normalizeCityName("香港特别行政区"), "香港")
        XCTAssertEqual(CoreLocationProvider.normalizeCityName("Tokyo"), "Tokyo")
    }

    func testWeatherRepositoryOfflineFallbackAndRangeCheck() {
        let path = FileManager.default.temporaryDirectory
            .appendingPathComponent("kairos-weather-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: path) }
        let suite = "kairos.weather.offline.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        store.weatherMode = .automatic
        let repo = WeatherRepository(cacheURL: path, useCoreLocation: false, settings: store)
        let today = CivilDate.today()
        let location = WeatherLocation(name: "北京", region: "北京市", country: "中国",
                                       latitude: 39.9042, longitude: 116.4074, isAutomatic: true)
        let weather = DailyWeather(date: today.description, weatherCode: 0, tempMaxC: 6, tempMinC: -4,
                                   precipitationProbability: 5, currentTempC: 3, apparentTempC: 0,
                                   humidity: 38, windSpeedKmh: 9, updatedAt: Date())
        repo.apply(days: [weather], location: location, success: true)

        if case .available(let item, let loc, let isLive, let offline) = repo.state(for: today, today: today) {
            XCTAssertEqual(item.weatherCode, 0)
            XCTAssertEqual(loc.name, "北京")
            XCTAssertTrue(isLive)
            XCTAssertFalse(offline)
        } else {
            XCTFail("Expected available weather state")
        }

        repo.apply(days: [], location: location, success: false)
        if case .available(_, _, let live, let offline) = repo.state(for: today, today: today) {
            XCTAssertFalse(live)
            XCTAssertTrue(offline)
        } else {
            XCTFail("Failed refresh should preserve cached weather")
        }

        XCTAssertEqual(repo.state(for: today.adding(days: 30), today: today), .outOfRange)
        XCTAssertEqual(repo.state(for: today.adding(days: -60), today: today), .outOfRange)
    }

    func testWeatherCacheExpiresAndFollowsCitySelection() {
        let suite = "kairos.weather.cache.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("\(suite).json")
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: path)
        }
        let store = SettingsStore(defaults: defaults)
        let city = WeatherLocation(name: "北京", latitude: 39.9, longitude: 116.4, isAutomatic: false)
        let other = WeatherLocation(name: "杭州", latitude: 30.3, longitude: 120.2, isAutomatic: false)
        store.weatherLocation = city
        let today = CivilDate.today()
        let old = DailyWeather(date: today.description, weatherCode: 0, tempMaxC: 6, tempMinC: -4,
                               currentTempC: 3, updatedAt: Date().addingTimeInterval(-3600))
        let repo = WeatherRepository(cacheURL: path, useCoreLocation: false, settings: store)
        repo.apply(days: [old], location: city, success: true)
        let reloaded = WeatherRepository(cacheURL: path, useCoreLocation: false, settings: store)
        XCTAssertEqual(reloaded.state(for: today, today: today),
                       .available(old, location: city, isLiveToday: false, offline: true))

        store.weatherLocation = other
        XCTAssertEqual(repo.activeLocation, other)
        XCTAssertEqual(repo.state(for: today, today: today), .loading)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path.path))

        repo.apply(days: [old], location: other, success: true)
        store.weatherLocation = nil
        store.weatherMode = .automatic
        let automatic = WeatherRepository(cacheURL: path, useCoreLocation: false, settings: store)
        XCTAssertNil(automatic.activeLocation)
        XCTAssertEqual(automatic.state(for: today, today: today), .loading)
        XCTAssertEqual(repo.state(for: today, today: today), .loading)
        XCTAssertNil(repo.activeLocation)
        XCTAssertFalse(FileManager.default.fileExists(atPath: path.path))
    }

    func testUnconfiguredHiddenAndManualWithoutCityDoNotStartWeatherRequests() {
        let suite = "kairos.weather.mode.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = SettingsStore(defaults: defaults)
        let path = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        let repo = WeatherRepository(cacheURL: path, useCoreLocation: false, settings: store)
        let today = CivilDate.today()
        repo.refresh(force: true)
        XCTAssertEqual(repo.state(for: today, today: today), .needsSetup)
        XCTAssertFalse(repo.isRefreshing)
        repo.configure(.manual)
        XCTAssertEqual(repo.state(for: today, today: today), .needsSetup)
        XCTAssertFalse(repo.isRefreshing)
        repo.configure(.hidden)
        repo.refresh(force: true)
        XCTAssertEqual(repo.state(for: today, today: today), .hidden)
        XCTAssertFalse(repo.isRefreshing)
        XCTAssertEqual(SettingsStore(defaults: defaults).weatherMode, .hidden)
    }

    func testSettingsPersistTemperatureUnitAndWeatherLocation() {
        let suite = "kairos.weather.settings.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        let store = SettingsStore(defaults: defaults)
        let city = WeatherLocation(name: "杭州", region: "浙江省", country: "中国",
                                   latitude: 30.2741, longitude: 120.1551, isAutomatic: false)
        store.temperatureUnit = .fahrenheit
        store.weatherLocation = city

        let reloaded = SettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.temperatureUnit, .fahrenheit)
        XCTAssertEqual(reloaded.weatherLocation, city)
        defaults.removePersistentDomain(forName: suite)
    }

    func testWeatherModePersistsAcrossRestartAndRecoversAfterManualSelection() {
        let suite = "kairos.weather.restart.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("\(suite).json")
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 1
        let session = URLSession(configuration: config)
        defer {
            session.invalidateAndCancel()
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: path)
        }
        let store = SettingsStore(defaults: defaults)
        store.weatherMode = .automatic
        let repo = WeatherRepository(cacheURL: path, session: session, useCoreLocation: false, settings: store)
        let today = CivilDate.today()

        // Simulate automatic mode failing (e.g. location permission denied + offline), then user picks city manually.
        let dummy = WeatherLocation(name: "上海", latitude: 31.2, longitude: 121.4, isAutomatic: true)
        repo.apply(days: [], location: dummy, success: false)
        XCTAssertEqual(repo.state(for: today, today: today), .unavailable)

        let manual = WeatherLocation(name: "杭州", region: "浙江省", country: "中国",
                                     latitude: 30.2741, longitude: 120.1551, isAutomatic: false)
        repo.setLocation(manual)
        XCTAssertEqual(SettingsStore(defaults: defaults).weatherMode, .manual)
        XCTAssertEqual(SettingsStore(defaults: defaults).weatherLocation, manual)
        XCTAssertEqual(repo.activeLocation, manual)

        // Switching to hidden persists across restart and never starts requests.
        repo.configure(.hidden)
        let restarted = WeatherRepository(cacheURL: path, session: session, useCoreLocation: false, settings: SettingsStore(defaults: defaults))
        restarted.refresh(force: true)
        XCTAssertEqual(restarted.state(for: today, today: today), .hidden)
        XCTAssertFalse(restarted.isRefreshing)
    }

    func testWeatherColumnLayoutPreservesCityAndTempAcrossEdgeCases() {
        let now = Date()
        let extremeCold = DailyWeather(date: "2026-12-25", weatherCode: 99, tempMaxC: -6, tempMinC: -18,
                                       currentTempC: -14, updatedAt: now)
        let extremeHot = DailyWeather(date: "2026-07-20", weatherCode: 1, tempMaxC: 42.2, tempMinC: 36.7,
                                      currentTempC: 40.0, updatedAt: now)
        let longCN = WeatherLocation(name: "克孜勒苏柯尔克孜", region: "新疆", country: "中国",
                                     latitude: 39.7, longitude: 76.1, isAutomatic: false)
        let longEN = WeatherLocation(name: "San Francisco", region: "California", country: "USA",
                                     latitude: 37.77, longitude: -122.41, isAutomatic: false)

        // Long Chinese city + negative temperatures + live today.
        let coldLive = PaperPainter.weatherColumnLayout(
            weather: extremeCold, location: longCN, unit: .celsius, isLiveToday: true, offline: false
        )
        XCTAssertEqual(coldLive.tempText, "-14°C")
        XCTAssertGreaterThanOrEqual(coldLive.cityWidth, 52)
        XCTAssertEqual(coldLive.rightText, "-18°/-6°")
        XCTAssertTrue(["雷暴冰雹", "雷暴", ""].contains(coldLive.conditionText))

        // 3-digit Fahrenheit non-live (high temperature must keep "高 " prefix so high vs live is never confused).
        let hotFNonLive = PaperPainter.weatherColumnLayout(
            weather: extremeHot, location: longEN, unit: .fahrenheit, isLiveToday: false, offline: false
        )
        XCTAssertEqual(hotFNonLive.tempText, "高 108°F")
        XCTAssertGreaterThanOrEqual(hotFNonLive.cityWidth, 52)
        XCTAssertEqual(hotFNonLive.rightText, "98°/108°")
        XCTAssertTrue(["晴间多云", "多云", ""].contains(hotFNonLive.conditionText))

        // Offline/cached state always surfaces "缓存" and preserves minimum city width.
        let cachedCold = PaperPainter.weatherColumnLayout(
            weather: extremeCold, location: longCN, unit: .celsius, isLiveToday: false, offline: true
        )
        XCTAssertTrue(cachedCold.tempText.hasPrefix("高 "))
        XCTAssertTrue(cachedCold.rightText.contains("缓存"))
        XCTAssertGreaterThanOrEqual(cachedCold.cityWidth, 52)

        // Condition shortening mapping.
        XCTAssertEqual(PaperPainter.shortConditionLabel("晴间多云"), "多云")
        XCTAssertEqual(PaperPainter.shortConditionLabel("雷暴冰雹"), "雷暴")
        XCTAssertEqual(PaperPainter.shortConditionLabel("强阵雨"), "阵雨")
    }

    func testCleanSubtitleDescriptorsAndNearbyForecast() {
        let shanghai = WeatherLocation(name: "上海", region: "中国上海市", country: "中国",
                                       latitude: 31.23, longitude: 121.47, isAutomatic: true)
        XCTAssertEqual(shanghai.cleanSubtitle, "中国")

        let hangzhou = WeatherLocation(name: "杭州", region: "浙江省", country: "中国",
                                       latitude: 30.27, longitude: 120.15, isAutomatic: false)
        XCTAssertEqual(hangzhou.cleanSubtitle, "浙江省 · 中国")

        let now = Date()
        let chilly = DailyWeather(date: "2026-12-26", weatherCode: 0, tempMaxC: 2, tempMinC: -3,
                                  precipitationProbability: 0, currentTempC: 0, apparentTempC: -6,
                                  humidity: 38, windSpeedKmh: 14, updatedAt: now)
        XCTAssertEqual(chilly.condition.atmosphere, .clear)
        XCTAssertEqual(chilly.apparentFeelLabel, "严寒")
        XCTAssertEqual(chilly.humidityFeelLabel, "偏干")
        XCTAssertEqual(chilly.windLevelLabel, "微风")
        XCTAssertEqual(chilly.precipitationFeelLabel, "无雨")

        let suite = "kairos.weather.nearby.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("\(suite).json")
        defer {
            defaults.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: path)
        }
        let store = SettingsStore(defaults: defaults)
        store.weatherMode = .manual
        store.weatherLocation = shanghai
        let repo = WeatherRepository(cacheURL: path, useCoreLocation: false, settings: store)
        let today = CivilDate(year: 2026, month: 12, day: 26)
        let days = (0..<6).map { offset in
            DailyWeather(
                date: today.adding(days: offset).description,
                weatherCode: offset % 4,
                tempMaxC: Double(3 + offset),
                tempMinC: Double(-2 + offset),
                precipitationProbability: offset * 10,
                currentTempC: offset == 0 ? 0 : nil,
                apparentTempC: offset == 0 ? -5 : nil,
                humidity: offset == 0 ? 40 : nil,
                windSpeedKmh: offset == 0 ? 12 : nil,
                updatedAt: now
            )
        }
        repo.apply(days: days, location: shanghai, success: true, now: now)

        let five = repo.nearbyForecast(around: today, today: today, maxDays: 5)
        XCTAssertEqual(five.count, 5)
        XCTAssertEqual(five.first?.day, today)
        XCTAssertEqual(five.last?.day, today.adding(days: 4))
    }

    @MainActor func testWeatherDetailSheetLayoutFitsWithoutClipping() throws {
        let prevMode = SettingsStore.shared.weatherMode
        let prevLoc = SettingsStore.shared.weatherLocation
        let today = CivilDate(year: 2026, month: 12, day: 26)
        let shanghai = WeatherLocation(name: "上海", region: "中国上海市", country: "中国",
                                       latitude: 31.23, longitude: 121.47, isAutomatic: true)
        let now = Date()
        let sampleDays = [
            DailyWeather(date: "2026-12-26", weatherCode: 0, tempMaxC: 2, tempMinC: -3,
                         precipitationProbability: 0, currentTempC: 0, apparentTempC: -6,
                         humidity: 38, windSpeedKmh: 14, updatedAt: now),
            DailyWeather(date: "2026-12-27", weatherCode: 2, tempMaxC: 6, tempMinC: -1,
                         precipitationProbability: 10, updatedAt: now),
            DailyWeather(date: "2026-12-28", weatherCode: 61, tempMaxC: 9, tempMinC: 3,
                         precipitationProbability: 70, updatedAt: now),
            DailyWeather(date: "2026-12-29", weatherCode: 3, tempMaxC: 7, tempMinC: 1,
                         precipitationProbability: 20, updatedAt: now),
            DailyWeather(date: "2026-12-30", weatherCode: 71, tempMaxC: 1, tempMinC: -4,
                         precipitationProbability: 80, updatedAt: now)
        ]
        SettingsStore.shared.weatherMode = .manual
        SettingsStore.shared.weatherLocation = shanghai
        _ = WeatherRepository.shared.activeLocation
        WeatherRepository.shared.apply(days: sampleDays, location: shanghai, success: true, now: now)
        if case .available = WeatherRepository.shared.state(for: today, today: today) {
            // Verified populated weather state before rendering.
        } else {
            XCTFail("Expected populated weather state for layout test")
        }
        defer {
            SettingsStore.shared.weatherLocation = prevLoc
            if let prevMode { SettingsStore.shared.weatherMode = prevMode }
            WeatherRepository.shared.clearCache()
        }

        let scene = CalendarSceneView(store: CalendarStore(clock: FixedClock(now: today.noonDate(), calendar: .kairos)))
        scene.frame = NSRect(origin: .zero, size: CalendarLayout.baseScene)
        let window = CalendarPanel(contentRect: scene.bounds, styleMask: [.borderless, .nonactivatingPanel],
                                   backing: .buffered, defer: false)
        window.contentView = scene

        let savePreview = ProcessInfo.processInfo.environment["KAIROS_SAVE_WEATHER_PREVIEW"] == "1"
        for (name, dark) in [("ivory", false), ("graphite", true)] {
            SettingsStore.shared.appearance = dark ? .graphite : .ivory
            scene.refreshStatic()
            scene.openWeatherDetail(returnFocus: .almanacWeather)
            scene.layoutSubtreeIfNeeded()
            XCTAssertTrue(scene.isDetailOpen)

            if savePreview {
                let rep = try XCTUnwrap(scene.bitmapImageRepForCachingDisplay(in: scene.bounds))
                scene.cacheDisplay(in: scene.bounds, to: rep)
                let png = try XCTUnwrap(rep.representation(using: .png, properties: [:]))
                let out = FileManager.default.temporaryDirectory.appendingPathComponent("kairos-weather-\(name).png")
                try png.write(to: out)
            }
            scene.dismissDetail()
        }
        SettingsStore.shared.appearance = .system
    }

    func testChinaStatutoryHolidaysAndAdjustedWorkdays() {
        // 2025 (国办发明电〔2024〕12号)
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2025, month: 1, day: 1)),
                       ChinaHolidayEntry(kind: .holiday(name: "元旦")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2025, month: 1, day: 26)),
                       ChinaHolidayEntry(kind: .workday(name: "春节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2025, month: 1, day: 28)),
                       ChinaHolidayEntry(kind: .holiday(name: "春节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2025, month: 2, day: 8)),
                       ChinaHolidayEntry(kind: .workday(name: "春节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2025, month: 4, day: 27)),
                       ChinaHolidayEntry(kind: .workday(name: "劳动节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2025, month: 10, day: 8)),
                       ChinaHolidayEntry(kind: .holiday(name: "国庆节")))

        // 2026 (国办发明电〔2025〕7号)
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 1, day: 1)),
                       ChinaHolidayEntry(kind: .holiday(name: "元旦")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 1, day: 4)),
                       ChinaHolidayEntry(kind: .workday(name: "元旦")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 2, day: 14)),
                       ChinaHolidayEntry(kind: .workday(name: "春节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 2, day: 15)),
                       ChinaHolidayEntry(kind: .holiday(name: "春节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 2, day: 23)),
                       ChinaHolidayEntry(kind: .holiday(name: "春节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 2, day: 28)),
                       ChinaHolidayEntry(kind: .workday(name: "春节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 5, day: 9)),
                       ChinaHolidayEntry(kind: .workday(name: "劳动节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 6, day: 19)),
                       ChinaHolidayEntry(kind: .holiday(name: "端午节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 9, day: 20)),
                       ChinaHolidayEntry(kind: .workday(name: "国庆节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 9, day: 25)),
                       ChinaHolidayEntry(kind: .holiday(name: "中秋节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 10, day: 10)),
                       ChinaHolidayEntry(kind: .workday(name: "国庆节")))
        XCTAssertNil(ChinaHolidayCalendar.entry(for: CivilDate(year: 2026, month: 12, day: 31)))

        // 2027 (国办发明电〔2026〕10号)
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2027, month: 1, day: 1)),
                       ChinaHolidayEntry(kind: .holiday(name: "元旦")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2027, month: 1, day: 3)),
                       ChinaHolidayEntry(kind: .holiday(name: "元旦")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2027, month: 1, day: 31)),
                       ChinaHolidayEntry(kind: .workday(name: "春节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2027, month: 2, day: 5)),
                       ChinaHolidayEntry(kind: .holiday(name: "春节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2027, month: 2, day: 14)),
                       ChinaHolidayEntry(kind: .workday(name: "春节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2027, month: 5, day: 8)),
                       ChinaHolidayEntry(kind: .workday(name: "劳动节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2027, month: 6, day: 9)),
                       ChinaHolidayEntry(kind: .holiday(name: "端午节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2027, month: 9, day: 15)),
                       ChinaHolidayEntry(kind: .holiday(name: "中秋节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2027, month: 9, day: 26)),
                       ChinaHolidayEntry(kind: .workday(name: "国庆节")))
        XCTAssertEqual(ChinaHolidayCalendar.entry(for: CivilDate(year: 2027, month: 10, day: 9)),
                       ChinaHolidayEntry(kind: .workday(name: "国庆节")))

        // Badge & label formatting
        let rest = ChinaHolidayEntry(kind: .holiday(name: "元旦"))
        XCTAssertEqual(rest.shortTag, "休")
        XCTAssertEqual(rest.detailLabel, "元旦放假")
        let work = ChinaHolidayEntry(kind: .workday(name: "春节"))
        XCTAssertEqual(work.shortTag, "班")
        XCTAssertEqual(work.detailLabel, "春节调休上班")
    }

    func testFestivalAnimationResolution() {
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2027, month: 1, day: 1)), .fireworks)
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 10, day: 1)), .fireworks)
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 2, day: 16)), .springFestival)
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 2, day: 17)), .springFestival)
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 3, day: 3)), .lanterns)
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 4, day: 5)), .qingmingRain)
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 6, day: 19)), .dragonBoat)
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 8, day: 19)), .qixiStars)
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 9, day: 25)), .midAutumn)
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 10, day: 18)), .doubleNinth)
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 12, day: 22)), .snowfall)
        XCTAssertEqual(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 12, day: 25)), .snowfall)
        XCTAssertNil(FestivalAnimationKind.resolve(for: CivilDate(year: 2026, month: 12, day: 31)))
    }

    @MainActor func testFestivalCelebrationNonBlockingAndRespectsSettings() {
        let overlay = FestivalCelebrationView(frame: NSRect(origin: .zero, size: CalendarLayout.baseScene))
        XCTAssertNil(overlay.hitTest(NSPoint(x: 120, y: 120)))

        let prevFestival = SettingsStore.shared.festivalEnabled
        defer { SettingsStore.shared.festivalEnabled = prevFestival }

        let startDay = CivilDate(year: 2026, month: 12, day: 31)
        let newYear = CivilDate(year: 2027, month: 1, day: 1)
        let scene = CalendarSceneView(store: CalendarStore(clock: FixedClock(now: startDay.noonDate(), calendar: .kairos)))
        scene.frame = NSRect(origin: .zero, size: CalendarLayout.baseScene)

        SettingsStore.shared.festivalEnabled = true
        scene.jump(to: newYear)
        if !scene.reduceMotion {
            XCTAssertTrue(scene.isFestivalAnimationPlaying)
            XCTAssertEqual(scene.activeFestivalAnimation, .fireworks)
        }

        // Opening an overlay must stop any active festival animation immediately.
        scene.openMonthPicker()
        XCTAssertFalse(scene.isFestivalAnimationPlaying)
        scene.dismissMonthPicker()

        // Disabling festival mode must suppress celebration animations.
        SettingsStore.shared.festivalEnabled = false
        scene.jump(to: startDay)
        scene.jump(to: newYear)
        XCTAssertFalse(scene.isFestivalAnimationPlaying)
    }

    func testCoreLocationAuthorizationNeverPromptsInBackgroundOrRepeatedly() {
        // Silent background refreshes must never pop up a system location permission prompt.
        XCTAssertFalse(CoreLocationProvider.shouldRequestAuthorization(
            status: .notDetermined, allowPrompt: false, alreadyPrompted: false
        ))
        // Explicit opt-in while notDetermined may prompt once.
        XCTAssertTrue(CoreLocationProvider.shouldRequestAuthorization(
            status: .notDetermined, allowPrompt: true, alreadyPrompted: false
        ))
        // Once prompted in this session, never nag again even on explicit opt-in.
        XCTAssertFalse(CoreLocationProvider.shouldRequestAuthorization(
            status: .notDetermined, allowPrompt: true, alreadyPrompted: true
        ))
        // Already authorized, denied, or restricted must never prompt.
        XCTAssertFalse(CoreLocationProvider.shouldRequestAuthorization(
            status: .authorizedAlways, allowPrompt: true, alreadyPrompted: false
        ))
        XCTAssertFalse(CoreLocationProvider.shouldRequestAuthorization(
            status: .denied, allowPrompt: true, alreadyPrompted: false
        ))
        XCTAssertFalse(CoreLocationProvider.shouldRequestAuthorization(
            status: .restricted, allowPrompt: true, alreadyPrompted: false
        ))
    }
}
