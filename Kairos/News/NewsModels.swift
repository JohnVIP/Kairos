import Foundation

struct NewsSource: Equatable, Codable {
    var publisher: String
    var url: URL
    var publishedAt: Date
}

struct DailyEvent: Equatable, Codable {
    var id: String
    var tag: String
    var title: String
    var summary: String
    var occurredDate: String
    var publishedAt: Date
    var occurredAt: Date? = nil
    var source: NewsSource
    var magnitude: Double?
    var isFixture: Bool
    var correctedAt: Date? = nil
    var geomagneticKp: Double? = nil
    var releasePriority: Int? = nil

    var sourceLabel: String {
        isFixture ? "示例内容 · 待接入实时来源" : source.publisher
    }
}

enum EventRemovalReason: String, Codable {
    case withdrawn
    case noLongerQualifies

    var title: String {
        switch self {
        case .withdrawn: return "来源已撤回这条事件"
        case .noLongerQualifies: return "来源已更正这条事件"
        }
    }
}

struct EventRemoval: Equatable, Codable {
    var id: String
    var revision: Date
    var reason: EventRemovalReason
}

enum PageContentState: Equatable {
    case event(DailyEvent, secondary: [DailyEvent], status: String)
    case waiting
    case future
    case emptyToday
    case emptyHistory
    case offlineEmpty
    case partiallyChecked
    case removed(EventRemoval)
}

struct DailyPage: Equatable, Codable {
    var date: String
    var primary: DailyEvent?
    var secondary: [DailyEvent]
    var checkedAt: Date
    var failed: Bool
    var removals: [EventRemoval]? = nil
}

struct NewsCacheEnvelope: Codable {
    var timeZoneID: String
    var pages: [DailyPage]
}
