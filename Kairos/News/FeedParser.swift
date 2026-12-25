import Foundation

struct FeedItem: Equatable {
    var title: String
    var link: URL
    var summary: String
    var publishedAt: Date
    var publisher: String
    var category: String
    var occurredAt: Date? = nil
}

enum FeedParser {
    static func parse(data: Data, publisher: String, category: String) -> [FeedItem] {
        let delegate = ParserDelegate(publisher: publisher, category: category)
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.parse()
        return delegate.items
    }

    static func plainText(_ raw: String) -> String {
        var text = raw.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        let entities = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&nbsp;": " "]
        for (key, value) in entities {
            text = text.replacingOccurrences(of: key, with: value)
        }
        return text.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func date(from raw: String) -> Date? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: trimmed) { return date }
        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: trimmed) { return date }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        for format in ["EEE, dd MMM yyyy HH:mm:ss Z", "EEE, dd MMM yyyy HH:mm:ss zzz"] {
            formatter.dateFormat = format
            if let date = formatter.date(from: trimmed) { return date }
        }
        return nil
    }
}

private final class ParserDelegate: NSObject, XMLParserDelegate {
    let publisher: String
    let category: String
    var items: [FeedItem] = []
    private var current: [String: String] = [:]
    private var text = ""
    private var insideItem = false
    private var linkHref: String?

    init(publisher: String, category: String) {
        self.publisher = publisher
        self.category = category
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "item" || name == "entry" {
            insideItem = true
            current = [:]
            linkHref = nil
        }
        if insideItem, name == "link", let href = attributes["href"], attributes["rel"] != "self" {
            linkHref = href
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        text += string
    }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        guard insideItem else { return }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if ["title", "link", "description", "summary", "pubDate", "updated", "published"].contains(name), current[name] == nil, !value.isEmpty {
            current[name] = value
        }
        if name == "item" || name == "entry" {
            insideItem = false
            if let item = makeItem() { items.append(item) }
        }
    }

    private func makeItem() -> FeedItem? {
        guard let title = current["title"].map(FeedParser.plainText), !title.isEmpty else { return nil }
        let linkText = linkHref ?? current["link"] ?? ""
        guard let url = URL(string: linkText), url.scheme == "https" || url.scheme == "http" else { return nil }
        let dateText = current["pubDate"] ?? current["published"] ?? current["updated"] ?? ""
        guard let published = FeedParser.date(from: dateText) else { return nil }
        let summary = FeedParser.plainText(current["description"] ?? current["summary"] ?? "")
        return FeedItem(title: title, link: url, summary: summary, publishedAt: published, publisher: publisher, category: category)
    }
}

enum EventSelector {
    static func magnitude(in title: String) -> Double? {
        guard let match = title.range(of: #"M\s*([0-9]+(?:\.[0-9]+)?)"#, options: .regularExpression) else { return nil }
        let number = title[match].replacingOccurrences(of: "M", with: "").trimmingCharacters(in: .whitespaces)
        return Double(number)
    }

    static func accept(_ item: FeedItem) -> Bool {
        if item.publisher == "USGS" {
            return (magnitude(in: item.title) ?? 0) >= 6
        }
        if item.title.hasPrefix("APOD:") { return false }
        return item.title.count >= 12
    }

    static func score(_ event: DailyEvent) -> Double {
        if let priority = event.releasePriority { return 100 + Double(priority) }
        if let kp = event.geomagneticKp { return kp >= 9 ? 88 : 86 }
        if let magnitude = event.magnitude {
            return 80 + magnitude
        }
        if event.source.publisher == "UN News" { return 60 }
        if event.source.publisher == "NASA" { return 50 }
        return 10
    }

    static func event(from item: FeedItem, calendar: Calendar) -> DailyEvent? {
        guard accept(item), let occurredAt = item.occurredAt else { return nil }
        let day = CivilDate.today(calendar: calendar, now: occurredAt)
        let summary: String
        if item.publisher == "USGS" {
            summary = "美国地质调查局公开记录：\(item.title)。发生时间以该机构发布的事件时间为准。"
        } else if item.summary.isEmpty {
            summary = item.title
        } else {
            summary = String(item.summary.prefix(180))
        }
        return DailyEvent(
            id: item.link.absoluteString,
            tag: item.category,
            title: item.title,
            summary: summary,
            occurredDate: day.description,
            publishedAt: item.publishedAt,
            occurredAt: occurredAt,
            source: NewsSource(publisher: item.publisher, url: item.link, publishedAt: item.publishedAt),
            magnitude: magnitude(in: item.title),
            isFixture: false
        )
    }
}


enum EarthquakeFeed {
    private struct Feed: Decodable {
        let type: String
        let features: [Feature]
    }

    private struct Feature: Decodable {
        let type: String?

        struct Properties: Decodable {
            let status: String?
            let mag: Double?
            let title: String?
            let place: String?
            let time: Double?
            let updated: Double?
            let url: URL?
            let type: String?
        }

        let id: String
        let properties: Properties
    }

    static func events(from data: Data, calendar: Calendar, now: Date) throws -> [DailyEvent] {
        let feed = try JSONDecoder().decode(Feed.self, from: data)
        guard feed.type == "FeatureCollection" else { throw URLError(.cannotParseResponse) }
        return feed.features.compactMap { event(from: $0, calendar: calendar, now: now) }
    }

    enum Revision {
        case event(DailyEvent)
        case removal(EventRemoval)
    }

    static func revision(from data: Data, for original: DailyEvent, calendar: Calendar, now: Date) throws -> Revision? {
        let entry = try JSONDecoder().decode(Feature.self, from: data)
        guard entry.type == "Feature", "usgs:\(entry.id)" == original.id,
              let updated = entry.properties.updated, updated > 0 else { return nil }
        let revision = Date(timeIntervalSince1970: updated / 1000)
        guard revision >= original.publishedAt, revision <= now else { return nil }
        let item = entry.properties
        if item.status == "deleted" {
            return .removal(EventRemoval(id: original.id, revision: revision, reason: .withdrawn))
        }
        if let type = item.type, type != "earthquake" || (item.mag.map { $0 < 6 } ?? false) {
            return .removal(EventRemoval(id: original.id, revision: revision, reason: .noLongerQualifies))
        }
        return event(from: entry, calendar: calendar, now: now).map(Revision.event)
    }

    private static func event(from entry: Feature, calendar: Calendar, now: Date) -> DailyEvent? {
        let item = entry.properties
        guard item.status != "deleted", item.type == "earthquake", let magnitude = item.mag, magnitude >= 6,
              let timestamp = item.time, let updated = item.updated,
              let url = item.url, url.scheme == "https", url.host == "earthquake.usgs.gov" else { return nil }
        let occurred = Date(timeIntervalSince1970: timestamp / 1000)
        let revision = Date(timeIntervalSince1970: updated / 1000)
        guard occurred <= now, timestamp > 0 else { return nil }
        let title = item.title ?? "M \(magnitude) · \(item.place ?? "地点未公布")"
        return DailyEvent(
            id: "usgs:\(entry.id)", tag: "自然", title: title,
            summary: "美国地质调查局记录的地震，震级 M \(magnitude)。点开原始来源查看地点、发生时间和更新记录。",
            occurredDate: CivilDate.today(calendar: calendar, now: occurred).description,
            publishedAt: revision, occurredAt: occurred,
            source: NewsSource(publisher: "USGS", url: url, publishedAt: revision),
            magnitude: magnitude, isFixture: false
        )
    }
}

enum GeomagneticFeed {
    private struct Observation: Decodable {
        let timeTag: String
        let kp: Double?
        let stationCount: Int?

        enum CodingKeys: String, CodingKey {
            case timeTag = "time_tag"
            case kp = "Kp"
            case stationCount = "station_count"
        }
    }

    static let publisher = "NOAA SWPC"

    static func events(from data: Data, calendar: Calendar, now: Date) throws -> [DailyEvent] {
        let observations = try JSONDecoder().decode([Observation].self, from: data)
        let formatter = ISO8601DateFormatter()
        var peaks: [CivilDate: (time: Date, kp: Double)] = [:]
        var latestCompleted: Date?
        for observation in observations {
            // NOAA's timezone-free timestamps are UTC, in three-hour observation bins.
            guard let time = formatter.date(from: observation.timeTag + "Z"),
                  time.addingTimeInterval(3 * 3600) <= now,
                  let kp = observation.kp, (0...9).contains(kp),
                  (observation.stationCount ?? 0) > 0 else { continue }
            latestCompleted = max(time, latestCompleted ?? time)
            guard kp >= 8 else { continue }
            let day = CivilDate.today(calendar: calendar, now: time)
            if let peak = peaks[day], peak.kp > kp || (peak.kp == kp && peak.time <= time) { continue }
            peaks[day] = (time, kp)
        }
        guard let latestCompleted, now.timeIntervalSince(latestCompleted) <= 24 * 3600 else {
            throw URLError(.cannotParseResponse)
        }
        return peaks.map { day, peak in
            let level = peak.kp >= 9 ? "G5" : "G4"
            let reading = String(format: "%.2f", peak.kp)
            return DailyEvent(
                id: "noaa:kp:\(day)", tag: "空间天气", title: "观测到 \(level) 级地磁暴",
                summary: "NOAA 空间天气预报中心的三小时估算行星 Kp 指数达到 \(reading)。台历按该观测时段起点的本地日期归档，等级反映地磁扰动强度。",
                occurredDate: day.description, publishedAt: now, occurredAt: peak.time,
                source: NewsSource(publisher: publisher, url: URL(string: "https://www.swpc.noaa.gov/products/planetary-k-index")!,
                                   publishedAt: now),
                magnitude: nil, isFixture: false, geomagneticKp: peak.kp
            )
        }
    }
}

enum AIReleaseFeed {
    private struct Release: Decodable {
        let tag: String
        let url: URL
        let draft: Bool
        let prerelease: Bool
        let publishedAt: String?

        enum CodingKeys: String, CodingKey {
            case tag = "tag_name"
            case url = "html_url"
            case draft, prerelease
            case publishedAt = "published_at"
        }
    }

    static func events(from data: Data, project: AIReleaseProject, calendar: Calendar, now: Date) throws -> [DailyEvent] {
        let releases = try JSONDecoder().decode([Release].self, from: data)
        return releases.compactMap { release in
            guard !release.draft, !release.prerelease,
                  let publishedAt = release.publishedAt.flatMap(FeedParser.date(from:)), publishedAt <= now,
                  release.url.scheme == "https", release.url.host == "github.com",
                  release.url.path.hasPrefix("/\(project.rawValue)/releases/tag/"),
                  release.tag.range(of: #"^v?[0-9]+\.[0-9]+\.0$"#, options: .regularExpression) != nil
            else { return nil }
            let version = release.tag.hasPrefix("v") ? String(release.tag.dropFirst()) : release.tag
            let components = version.split(separator: ".")
            let majorRelease = components[1] == "0" && components[0] != "0"
            let kind = majorRelease ? "主要版本" : "功能版本"
            return DailyEvent(
                id: "ai:\(project.rawValue):\(version)", tag: "AI", title: "\(project.projectName) \(version) 正式发布",
                summary: "\(project.projectName) 正式发布 \(version)，这是一个\(kind)。该项目是\(project.description) 本条以项目官方发行记录的发布时间归档，具体更新可查看发行说明。",
                occurredDate: CivilDate.today(calendar: calendar, now: publishedAt).description,
                publishedAt: publishedAt, occurredAt: publishedAt,
                source: NewsSource(publisher: project.publisher, url: release.url, publishedAt: publishedAt),
                magnitude: nil, isFixture: false, releasePriority: (majorRelease ? 20 : 10) + project.priority
            )
        }
    }
}
