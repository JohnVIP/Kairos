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
}

struct WeatherCondition: Equatable {
    var code: Int
    var label: String
    var symbolName: String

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
