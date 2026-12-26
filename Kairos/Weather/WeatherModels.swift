import Foundation

enum TemperatureUnit: String, CaseIterable, Codable {
    case celsius
    case fahrenheit

    var title: String {
        switch self {
        case .celsius: return "摄氏度 (°C)"
        case .fahrenheit: return "华氏度 (°F)"
        }
    }

    var shortSymbol: String {
        switch self {
        case .celsius: return "°"
        case .fahrenheit: return "°F"
        }
    }

    func convert(_ celsius: Double) -> Double {
        switch self {
        case .celsius: return celsius
        case .fahrenheit: return celsius * 9.0 / 5.0 + 32.0
        }
    }

    func formatted(_ celsius: Double, includeUnitLetter: Bool = false) -> String {
        let value = Int(convert(celsius).rounded())
        if includeUnitLetter {
            return self == .celsius ? "\(value)°C" : "\(value)°F"
        }
        return "\(value)°"
    }
}

struct WeatherLocation: Equatable, Codable {
    var name: String
    var region: String?
    var country: String?
    var latitude: Double
    var longitude: Double
    var isAutomatic: Bool

    var displayName: String {
        name
    }

    var fullLabel: String {
        let parts = [name, region, country]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        var deduped: [String] = []
        for part in parts where !deduped.contains(part) {
            deduped.append(part)
        }
        return deduped.joined(separator: " · ")
    }

    /// Clean region/country subtitle without repeating the city or country name (e.g. "上海" + "中国上海市" + "中国" -> "中国").
    var cleanSubtitle: String {
        let normName = Self.stripAdminSuffix(name)
        var parts: [String] = []
        let trimmedCountry = country?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if var reg = region?.trimmingCharacters(in: .whitespacesAndNewlines), !reg.isEmpty {
            if !trimmedCountry.isEmpty, reg.hasPrefix(trimmedCountry) {
                reg = String(reg.dropFirst(trimmedCountry.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            let normReg = Self.stripAdminSuffix(reg)
            if !reg.isEmpty, normReg != normName, normReg != trimmedCountry {
                parts.append(reg)
            }
        }
        if !trimmedCountry.isEmpty, Self.stripAdminSuffix(trimmedCountry) != normName, !parts.contains(trimmedCountry) {
            parts.append(trimmedCountry)
        }
        return parts.joined(separator: " · ")
    }

    private static func stripAdminSuffix(_ raw: String) -> String {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        for suffix in ["特别行政区", "自治区", "自治州", "地区", "省", "市"] where value.count > suffix.count && value.hasSuffix(suffix) {
            value = String(value.dropLast(suffix.count))
            break
        }
        return value
    }
}

enum WeatherAtmosphere: Equatable {
    case clear
    case partlyCloudy
    case overcast
    case fog
    case rain
    case storm
    case snow
}

struct WeatherCondition: Equatable {
    var code: Int
    var label: String
    var symbolName: String

    var atmosphere: WeatherAtmosphere {
        switch code {
        case 0, 1: return .clear
        case 2: return .partlyCloudy
        case 3: return .overcast
        case 45, 48: return .fog
        case 51, 53, 55, 56, 57, 61, 63, 65, 66, 67, 80, 81, 82: return .rain
        case 71, 73, 75, 77, 85, 86: return .snow
        case 95, 96, 99: return .storm
        default: return .partlyCloudy
        }
    }

    static func from(wmoCode: Int) -> WeatherCondition {
        switch wmoCode {
        case 0:
            return WeatherCondition(code: wmoCode, label: "晴", symbolName: "sun.max")
        case 1:
            return WeatherCondition(code: wmoCode, label: "晴间多云", symbolName: "sun.max")
        case 2:
            return WeatherCondition(code: wmoCode, label: "多云", symbolName: "cloud.sun")
        case 3:
            return WeatherCondition(code: wmoCode, label: "阴", symbolName: "cloud")
        case 45, 48:
            return WeatherCondition(code: wmoCode, label: "雾", symbolName: "cloud.fog")
        case 51, 53, 55:
            return WeatherCondition(code: wmoCode, label: "毛毛雨", symbolName: "cloud.drizzle")
        case 56, 57:
            return WeatherCondition(code: wmoCode, label: "冻雨", symbolName: "cloud.sleet")
        case 61:
            return WeatherCondition(code: wmoCode, label: "小雨", symbolName: "cloud.rain")
        case 63:
            return WeatherCondition(code: wmoCode, label: "中雨", symbolName: "cloud.rain")
        case 65:
            return WeatherCondition(code: wmoCode, label: "大雨", symbolName: "cloud.heavyrain")
        case 66, 67:
            return WeatherCondition(code: wmoCode, label: "冻雨", symbolName: "cloud.sleet")
        case 71:
            return WeatherCondition(code: wmoCode, label: "小雪", symbolName: "cloud.snow")
        case 73:
            return WeatherCondition(code: wmoCode, label: "中雪", symbolName: "cloud.snow")
        case 75:
            return WeatherCondition(code: wmoCode, label: "大雪", symbolName: "cloud.snow")
        case 77:
            return WeatherCondition(code: wmoCode, label: "米雪", symbolName: "cloud.snow")
        case 80, 81:
            return WeatherCondition(code: wmoCode, label: "阵雨", symbolName: "cloud.rain")
        case 82:
            return WeatherCondition(code: wmoCode, label: "强阵雨", symbolName: "cloud.heavyrain")
        case 85, 86:
            return WeatherCondition(code: wmoCode, label: "阵雪", symbolName: "cloud.snow")
        case 95:
            return WeatherCondition(code: wmoCode, label: "雷阵雨", symbolName: "cloud.bolt.rain")
        case 96, 99:
            return WeatherCondition(code: wmoCode, label: "雷暴冰雹", symbolName: "cloud.bolt.rain")
        default:
            return WeatherCondition(code: wmoCode, label: "多云", symbolName: "cloud")
        }
    }
}

struct DailyWeather: Equatable, Codable {
    var date: String
    var weatherCode: Int
    var tempMaxC: Double
    var tempMinC: Double
    var precipitationProbability: Int?
    var currentTempC: Double?
    var apparentTempC: Double?
    var humidity: Int?
    var windSpeedKmh: Double?
    var updatedAt: Date

    var condition: WeatherCondition {
        WeatherCondition.from(wmoCode: weatherCode)
    }

    var apparentFeelLabel: String? {
        guard let c = apparentTempC else { return nil }
        switch c {
        case ..<0: return "严寒"
        case 0..<8: return "偏冷"
        case 8..<15: return "微凉"
        case 15..<24: return "舒适"
        case 24..<29: return "偏暖"
        default: return "炎热"
        }
    }

    var humidityFeelLabel: String? {
        guard let h = humidity else { return nil }
        switch h {
        case ..<30: return "干燥"
        case 30..<45: return "偏干"
        case 45...65: return "适宜"
        case 66...80: return "偏湿"
        default: return "潮湿"
        }
    }

    var windLevelLabel: String? {
        guard let kmh = windSpeedKmh else { return nil }
        switch kmh {
        case ..<1: return "静风"
        case 1..<6: return "软风"
        case 6..<12: return "轻风"
        case 12..<20: return "微风"
        case 20..<29: return "和风"
        case 29..<39: return "清风"
        case 39..<50: return "强风"
        default: return "劲风"
        }
    }

    var precipitationFeelLabel: String? {
        guard let p = precipitationProbability else { return nil }
        switch p {
        case ...5: return "无雨"
        case 6...25: return "极低"
        case 26...55: return "可能有雨"
        case 56...80: return "较大概率"
        default: return "明显降水"
        }
    }
}

enum WeatherDisplayState: Equatable {
    case available(DailyWeather, location: WeatherLocation, isLiveToday: Bool, offline: Bool)
    case needsSetup
    case hidden
    case loading
    case outOfRange
    case unavailable
}

struct WeatherCacheEnvelope: Codable {
    var location: WeatherLocation
    var timeZoneID: String
    var updatedAt: Date
    var days: [DailyWeather]
}
