import XCTest
@testable import Kairos

final class NewsFeedTests: XCTestCase {
    func testParserReadsRSSDateAndLink() {
        let xml = """
        <rss><channel>
        <item>
          <title>NASA telescope spots a changing atmosphere</title>
          <link>https://science.nasa.gov/example</link>
          <pubDate>Thu, 24 Dec 2026 10:00:00 +0000</pubDate>
          <description>Official release text.</description>
        </item>
        </channel></rss>
        """.data(using: .utf8)!
        let items = FeedParser.parse(data: xml, publisher: "NASA", category: "科学")
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0].link.absoluteString, "https://science.nasa.gov/example")
        XCTAssertNotNil(FeedParser.date(from: "2026-12-25T03:17:53.378Z"))
    }

    func testParserRejectsItemWithoutDate() {
        let xml = """
        <rss><channel>
        <item>
          <title>Undated bulletin that should not appear</title>
          <link>https://science.nasa.gov/undated</link>
        </item>
        </channel></rss>
        """.data(using: .utf8)!
        XCTAssertTrue(FeedParser.parse(data: xml, publisher: "NASA", category: "科学").isEmpty)
    }

    func testSmallEarthquakesAreRejected() {
        let item = FeedItem(
            title: "M 5.2 - 8 km NNW of Minto, Alaska",
            link: URL(string: "https://earthquake.usgs.gov/example")!,
            summary: "",
            publishedAt: Date(),
            publisher: "USGS",
            category: "自然"
        )
        XCTAssertFalse(EventSelector.accept(item))
        var major = item
        major.title = "M 7.4 - 274 km ESE of Attu Station, Alaska"
        XCTAssertTrue(EventSelector.accept(major))
    }

    func testRSSPublicationDateAloneDoesNotEstablishOccurrence() {
        let item = FeedItem(title: "An older event with a new press release",
                            link: URL(string: "https://www.nasa.gov/example")!,
                            summary: "", publishedAt: Date(), publisher: "NASA", category: "科学")
        XCTAssertNil(EventSelector.event(from: item, calendar: .kairos))
    }

    func testEarthquakeIsFiledOnOccurrenceDateDespiteLaterRevision() throws {
        var calendar = Calendar.kairos
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        let day = CivilDate(year: 2026, month: 12, day: 24)
        let occurrence = day.noonDate(calendar: calendar)
        let revision = day.adding(days: 1, calendar: calendar).noonDate(calendar: calendar)
        let json = """
        {"type":"FeatureCollection","features":[{"id":"example","properties":{
        "type":"earthquake","mag":6.7,"time":\(occurrence.timeIntervalSince1970 * 1000),
        "updated":\(revision.timeIntervalSince1970 * 1000),
        "url":"https://earthquake.usgs.gov/earthquakes/eventpage/example"
        }}]}
        """
        let events = try EarthquakeFeed.events(from: Data(json.utf8), calendar: calendar, now: revision)
        let event = try XCTUnwrap(events.first)
        XCTAssertEqual(event.occurredDate, day.description)
        XCTAssertEqual(event.occurredAt, occurrence)
        XCTAssertEqual(event.publishedAt, revision)
        XCTAssertThrowsError(try EarthquakeFeed.events(from: Data("<html>".utf8), calendar: calendar, now: revision))
    }

    func testSameEventRevisionAndEmptySnapshotPreserveCorrectedRecord() {
        let repo = NewsRepository(cacheURL: FileManager.default.temporaryDirectory
            .appendingPathComponent("kairos-revision-\(UUID().uuidString).json"))
        let day = CivilDate.today()
        let now = Date()
        var event = FixtureNews.sample
        event.occurredDate = day.description
        event.occurredAt = now
        event.publishedAt = now
        func apply(_ item: DailyEvent?) {
            repo.apply(pages: [DailyPage(date: day.description, primary: item, secondary: [],
                                         checkedAt: now, failed: false)], success: true)
        }
        apply(event)
        event.title = "Corrected event"
        event.publishedAt = now.addingTimeInterval(1)
        apply(event)
        apply(nil)
        XCTAssertEqual(repo.card(for: day, today: day).title, "Corrected event")
    }

    func testUSGSDetailDistinguishesWithdrawalAndMagnitudeCorrection() throws {
        var original = FixtureNews.sample
        original.id = "usgs:example"
        original.publishedAt = Date(timeIntervalSince1970: 100)
        let now = Date(timeIntervalSince1970: 300)
        func revision(status: String, magnitude: Double, updated: Int = 200000) throws -> EarthquakeFeed.Revision? {
            let json = """
            {"type":"Feature","id":"example","properties":{
            "type":"earthquake","status":"\(status)","mag":\(magnitude),"updated":\(updated)}}
            """
            return try EarthquakeFeed.revision(from: Data(json.utf8), for: original, calendar: .kairos, now: now)
        }
        guard case .removal(let withdrawn)? = try revision(status: "deleted", magnitude: 7),
              case .removal(let corrected)? = try revision(status: "reviewed", magnitude: 5.8) else {
            return XCTFail("Expected two different kinds of confirmed removal")
        }
        XCTAssertEqual(withdrawn.reason, .withdrawn)
        XCTAssertEqual(corrected.reason, .noLongerQualifies)
        XCTAssertNil(try revision(status: "deleted", magnitude: 7, updated: 90000))
        XCTAssertNil(try revision(status: "reviewed", magnitude: 7))
    }

    func testWithdrawalSurvivesReloadAndRejectsOlderSnapshots() {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("kairos-withdrawal-\(UUID().uuidString).json")
        let day = CivilDate.today()
        let now = Date()
        var event = FixtureNews.sample
        event.id = "usgs:example"
        event.occurredDate = day.description
        event.occurredAt = now
        event.publishedAt = now.addingTimeInterval(-60)
        let cached = DailyPage(date: day.description, primary: event, secondary: [], checkedAt: now, failed: false)
        let notice = EventRemoval(id: event.id, revision: now, reason: .withdrawn)
        let removal = DailyPage(date: day.description, primary: nil, secondary: [], checkedAt: now,
                                failed: false, removals: [notice])
        let repo = NewsRepository(cacheURL: path)
        repo.apply(pages: [cached], success: true)
        repo.apply(pages: [removal], success: true)
        XCTAssertEqual(repo.state(for: day, today: day), .removed(notice))

        let reloaded = NewsRepository(cacheURL: path)
        reloaded.apply(pages: [cached], success: true)
        XCTAssertEqual(reloaded.state(for: day, today: day), .removed(notice))

        event.publishedAt = now.addingTimeInterval(60)
        var restored = cached
        restored.primary = event
        reloaded.apply(pages: [restored], success: true)
        XCTAssertEqual(reloaded.card(for: day, today: day).title, event.title)
    }

    func testOlderCrossDaySnapshotCannotMoveCorrectedEventBack() {
        let path = FileManager.default.temporaryDirectory.appendingPathComponent("kairos-date-change-\(UUID().uuidString).json")
        let repo = NewsRepository(cacheURL: path)
        let day = CivilDate.today()
        let yesterday = day.adding(days: -1)
        var event = FixtureNews.sample
        event.occurredDate = yesterday.description
        event.occurredAt = yesterday.noonDate()
        event.publishedAt = Date().addingTimeInterval(-60)
        let old = DailyPage(date: event.occurredDate, primary: event, secondary: [], checkedAt: Date(), failed: false)
        repo.apply(pages: [old], success: true)
        event.occurredDate = day.description
        event.occurredAt = day.noonDate()
        event.publishedAt = Date()
        repo.apply(pages: [DailyPage(date: event.occurredDate, primary: event, secondary: [],
                                     checkedAt: Date(), failed: false)], success: true)
        repo.apply(pages: [old], success: true)
        XCTAssertEqual(repo.state(for: yesterday, today: day), .emptyHistory)
        XCTAssertTrue(repo.card(for: day, today: day).status.contains("已更正"))
    }

    func testGeomagneticFeedUsesLocalDateAndOnlyTheStrongestCompletedObservation() throws {
        var calendar = Calendar.kairos
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let now = ISO8601DateFormatter().date(from: "2026-12-25T10:00:00Z")!
        let data = Data("""
            [
              {"time_tag":"2026-12-24T15:00:00","Kp":7.67,"station_count":8},
              {"time_tag":"2026-12-24T18:00:00","Kp":8.67,"station_count":8},
              {"time_tag":"2026-12-24T21:00:00","Kp":9.0,"station_count":8},
              {"time_tag":"2026-12-25T00:00:00","Kp":9.0,"station_count":8},
              {"time_tag":"2026-12-25T09:00:00","Kp":9.0,"station_count":8},
              {"time_tag":"2026-12-26T00:00:00","Kp":9.0,"station_count":8}
            ]
            """.utf8)
        let events = try GeomagneticFeed.events(from: data, calendar: calendar, now: now)
        XCTAssertEqual(events.count, 1)
        let storm = try XCTUnwrap(events.first)
        XCTAssertEqual(storm.id, "noaa:kp:2026-12-25")
        XCTAssertEqual(storm.occurredAt, ISO8601DateFormatter().date(from: "2026-12-24T21:00:00Z"))
        XCTAssertEqual(storm.geomagneticKp, 9)
        XCTAssertEqual(storm.title, "观测到 G5 级地磁暴")
        XCTAssertThrowsError(try GeomagneticFeed.events(from: data, calendar: calendar,
                                                         now: now.addingTimeInterval(3 * 86400)))
    }

    func testAIReleaseOnlyUsesStableFeatureVersionsAndActualPublicationDate() throws {
        var calendar = Calendar.kairos
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600)!
        let now = ISO8601DateFormatter().date(from: "2026-12-25T10:00:00Z")!
        let catalog = [
            Self.release("v2.10.0", at: "2026-12-24T20:00:00Z"),
            Self.release("v2.10.1", at: "2026-12-25T01:00:00Z"),
            Self.release("v2.11.0", at: "2026-12-25T02:00:00Z", prerelease: true),
            Self.release("v2.12.0", at: "2026-12-25T03:00:00Z", draft: true),
            Self.release("v2.13.0", at: "2026-12-26T02:00:00Z"),
            Self.release("v2.14.0", at: nil)
        ]
        let events = try AIReleaseFeed.events(from: JSONSerialization.data(withJSONObject: catalog),
                                              project: .pytorch, calendar: calendar, now: now)
        XCTAssertEqual(events.map(\.id), ["ai:pytorch/pytorch:2.10.0"])
        XCTAssertEqual(events.first?.occurredDate, "2026-12-25")
        XCTAssertEqual(events.first?.source.url.host, "github.com")
    }

    func testAIRefreshSelectsOneEventDespitePartialOutage() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MultiSourceURLProtocol.self]
        let session = URLSession(configuration: config)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kairos-ai-\(UUID()).json")
        let repo = NewsRepository(cacheURL: url, session: session)
        let today = CivilDate.today()
        let releaseDay = CivilDate.today(now: Date().addingTimeInterval(-3600))

        let refreshed = expectation(description: "AI projects refreshed")
        repo.onChange = { refreshed.fulfill() }
        repo.refresh()
        wait(for: [refreshed], timeout: 5)
        repo.onChange = nil
        guard case .event(let primary, let secondary, _) = repo.state(for: releaseDay, today: today) else {
            return XCTFail("Expected one AI event")
        }
        XCTAssertEqual(repo.refreshSummary, "部分 AI 来源未更新")
        XCTAssertFalse(repo.isRefreshing)
        XCTAssertEqual(primary.title, "Transformers 5.0.0 正式发布")
        XCTAssertTrue(secondary.isEmpty)
        session.invalidateAndCancel()
    }

    fileprivate static func release(_ tag: String, at date: String?, project: AIReleaseProject = .pytorch,
                                    prerelease: Bool = false, draft: Bool = false) -> [String: Any] {
        ["tag_name": tag, "html_url": "https://github.com/\(project.rawValue)/releases/tag/\(tag)",
         "draft": draft, "prerelease": prerelease, "created_at": "2026-12-20T00:00:00Z",
         "published_at": date.map { $0 as Any } ?? NSNull()]
    }

    func testFailedRefreshDoesNotEraseCachedEvent() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kairos-news-test.json")
        let repo = NewsRepository(cacheURL: url)
        let event = DailyEvent(
            id: "cached",
            tag: "科学",
            title: "Cached official bulletin for the day",
            summary: "Cached summary",
            occurredDate: "2026-12-24",
            publishedAt: Date(),
            source: NewsSource(publisher: "NASA", url: URL(string: "https://science.nasa.gov/cached")!, publishedAt: Date()),
            magnitude: nil,
            isFixture: false
        )
        repo.apply(pages: [DailyPage(date: "2026-12-24", primary: event, secondary: [], checkedAt: Date(), failed: false)], success: true)
        repo.apply(pages: [], success: false)
        let day = CivilDate(year: 2026, month: 12, day: 24)
        let card = repo.card(for: day, today: day)
        XCTAssertEqual(card.title, event.title)
        XCTAssertTrue(card.status.contains("离线"))
    }

    func testSuccessfulCheckWithoutTodayEventIsEmptyNotWaiting() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kairos-empty-today-\(UUID().uuidString).json")
        let repo = NewsRepository(cacheURL: url)
        let day = CivilDate(year: 2026, month: 12, day: 25)
        repo.apply(pages: [DailyPage(date: "2026-12-24", primary: nil, secondary: [], checkedAt: Date(), failed: false)], success: true)
        let card = repo.card(for: day, today: day)
        XCTAssertEqual(card.title, "今日暂无重要正式发行")
        XCTAssertEqual(repo.refreshSummary, "AI 事件已核对")
        XCTAssertFalse(repo.isRefreshing)
        XCTAssertEqual(card.tag, "AI")
    }

    func testPartialOutageReportsLastSuccessAndRetryTimeWithoutDuplicateRequests() {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [MultiSourceURLProtocol.self]
        let session = URLSession(configuration: config)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kairos-partial-retry-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        let repo = NewsRepository(cacheURL: url, session: session)

        let refreshed = expectation(description: "Partial AI outage completed")
        repo.onChange = { refreshed.fulfill() }
        repo.refresh()
        wait(for: [refreshed], timeout: 5)
        repo.onChange = nil

        XCTAssertNotNil(repo.nextRetryDate)
        XCTAssertNotNil(repo.partialRetryDate)
        let status = repo.updateStatus ?? ""
        XCTAssertTrue(status.contains("上次成功"))
        XCTAssertTrue(status.contains("可再次刷新") || status.contains("部分来源可重试"))

        // During cooldown/backoff waiting window, forced refresh must not start duplicate requests.
        repo.refresh(force: true)
        XCTAssertFalse(repo.isRefreshing)
        session.invalidateAndCancel()
    }

    func testFeedBackoffStatusFormattingForCooldownAndPartialRetry() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let success = now.addingTimeInterval(-300)
        let fullStatus = FeedBackoff.updateStatus(lastSuccess: success, retryAt: now.addingTimeInterval(45), now: now)
        XCTAssertTrue(fullStatus?.contains("上次成功 · ") == true)
        XCTAssertTrue(fullStatus?.contains("可再次刷新 · ") == true)

        let partialStatus = FeedBackoff.updateStatus(
            lastSuccess: success,
            retryAt: now.addingTimeInterval(-10),
            partialRetryAt: now.addingTimeInterval(180),
            now: now
        )
        XCTAssertTrue(partialStatus?.contains("上次成功 · ") == true)
        XCTAssertTrue(partialStatus?.contains("部分来源可重试 · ") == true)
    }
}

private final class MultiSourceURLProtocol: URLProtocol {
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        guard let url = request.url else { return }
        let project = AIReleaseProject.allCases.first { url.path == "/repos/\($0.rawValue)/releases" }
        let status = (url.host == "api.github.com" && (project == .transformers || project == .vllm)) ? 200 : 503
        let time = ISO8601DateFormatter().string(from: Date().addingTimeInterval(-3600))
        let releases = project.map { [NewsFeedTests.release($0 == .transformers ? "v5.0.0" : "v0.11.0", at: time, project: $0)] } ?? []
        let data = try! JSONSerialization.data(withJSONObject: releases)
        let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: nil,
                                       headerFields: ["Retry-After": "120"])!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: data)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}
