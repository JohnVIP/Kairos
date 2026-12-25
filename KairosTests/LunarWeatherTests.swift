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
        let repo = WeatherRepository(cacheURL: path)
        let today = CivilDate(year: 2026, month: 12, day: 25)
        let location = WeatherLocation(name: "北京", region: "北京市", country: "中国",
                                       latitude: 39.9042, longitude: 116.4074, isAutomatic: false)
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
        if case .available(_, _, _, let offline) = repo.state(for: today, today: today) {
            XCTAssertTrue(offline)
        } else {
            XCTFail("Failed refresh should preserve cached weather")
        }

        XCTAssertEqual(repo.state(for: today.adding(days: 30), today: today), .outOfRange)
        XCTAssertEqual(repo.state(for: today.adding(days: -60), today: today), .outOfRange)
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
}
