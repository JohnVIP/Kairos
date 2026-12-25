import XCTest
@testable import Kairos

final class HardeningTests: XCTestCase {
    func testRetryAfterSeconds() {
        let now = Date(timeIntervalSince1970: 1_000)
        let date = FeedBackoff.retryDate(from: "120", now: now)
        XCTAssertEqual(date?.timeIntervalSince1970, 1_120)
    }

    func testRetryAfterHTTPDate() {
        let date = FeedBackoff.retryDate(from: "Fri, 25 Dec 2026 08:00:00 GMT")
        XCTAssertNotNil(date)
    }

    func testBackoffCapsAtOneHour() {
        XCTAssertEqual(FeedBackoff.delay(failureCount: 1), 30)
        XCTAssertEqual(FeedBackoff.delay(failureCount: 2), 60)
        XCTAssertEqual(FeedBackoff.delay(failureCount: 8), 3600)
    }

    func testFailedRefreshKeepsCacheAndMarksOffline() {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("kairos-backoff-\(UUID().uuidString).json")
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
        let card = repo.card(for: CivilDate(year: 2026, month: 12, day: 24), today: CivilDate(year: 2026, month: 12, day: 24))
        XCTAssertEqual(card.title, event.title)
        XCTAssertTrue(card.status.contains("离线"))
    }
}
