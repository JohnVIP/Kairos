import Foundation

enum FixtureNews {
    static let sample = DailyEvent(
        id: "fixture-sample",
        tag: "科学",
        title: "深海观测项目公布阶段性发现",
        summary: "这里展示一条当天值得关注的科学事件。实际内容会由可信来源提供，并注明事件发生时间和出处。",
        occurredDate: "2026-12-24",
        publishedAt: Date(timeIntervalSince1970: 0),
        source: NewsSource(publisher: "示例", url: URL(string: "https://example.invalid/fixture")!, publishedAt: Date(timeIntervalSince1970: 0)),
        magnitude: nil,
        isFixture: true
    )
}
