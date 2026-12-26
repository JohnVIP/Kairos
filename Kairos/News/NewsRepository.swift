import Foundation

final class NewsRepository {
    static let shared = NewsRepository()
    private typealias Feed = AIReleaseProject

    private struct FeedStatus {
        var checkedDay: String?
        var lastSuccess: Date?
        var retryAfter: Date?
        var failures = 0
    }

    private enum FeedResult {
        case updated([DailyPage])
        case failed(retry: Date?)
    }

    private let session: URLSession
    private var feedStatus: [Feed: FeedStatus] = [:]
    private let lock = NSLock()
    private var pages: [String: DailyPage] = [:]
    private var lastSuccess: Date?
    private var lastAttempt: Date?
    private var requestID: UUID?
    private var timeZoneID = TimeZone.current.identifier
    private var lastFailure: Date?
    private let cacheURL: URL
    var onChange: (() -> Void)?

    init(cacheURL: URL? = nil, session: URLSession = .shared) {
        self.session = session
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Kairos", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.cacheURL = cacheURL ?? folder.appendingPathComponent("ai-events-v1.json")
        load()
    }

    var nextRetryDate: Date? {
        let now = Date()
        return lock.withLock {
            let nextSource = Feed.allCases.map { feedStatus[$0]?.retryAfter ?? .distantPast }.min() ?? .distantPast
            let nextRequest = max(nextSource, lastAttempt?.addingTimeInterval(60) ?? .distantPast)
            return nextRequest > now ? nextRequest : nil
        }
    }

    var partialRetryDate: Date? {
        let now = Date()
        return lock.withLock {
            let failedRetries = Feed.allCases.compactMap { feed -> Date? in
                guard let status = feedStatus[feed], status.failures > 0, let retry = status.retryAfter, retry > now else { return nil }
                return retry
            }
            return failedRetries.min()
        }
    }

    var updateStatus: String? {
        let now = Date()
        return lock.withLock {
            let nextSource = Feed.allCases.map { feedStatus[$0]?.retryAfter ?? .distantPast }.min() ?? .distantPast
            let nextRequest = max(nextSource, lastAttempt?.addingTimeInterval(60) ?? .distantPast)
            let failedRetries = Feed.allCases.compactMap { feed -> Date? in
                guard let status = feedStatus[feed], status.failures > 0, let retry = status.retryAfter, retry > now else { return nil }
                return retry
            }
            return FeedBackoff.updateStatus(
                lastSuccess: lastSuccess,
                retryAt: nextRequest,
                partialRetryAt: failedRetries.min(),
                now: now
            )
        }
    }

    var isRefreshing: Bool { lock.withLock { requestID != nil } }

    var refreshSummary: String {
        lock.withLock {
            if lastFailure != nil { return "AI 来源暂不可用" }
            if feedStatus.values.contains(where: { $0.failures > 0 }) { return "部分 AI 来源未更新" }
            return lastSuccess == nil ? "AI 核对已取消" : "AI 事件已核对"
        }
    }

    func state(for day: CivilDate, today: CivilDate) -> PageContentState {
        if day > today { return .future }
        let (page, checked, failed, unavailable, partial) = lock.withLock {
            resetForTimeZoneIfNeeded(TimeZone.current.identifier)
            let unavailable = Set(feedStatus.compactMap { feed, status in status.failures > 0 ? feed.publisher : nil })
            let checkedToday = feedStatus.values.filter { $0.checkedDay == today.description && $0.failures == 0 }.count
            let partial = checkedToday > 0 && checkedToday < Feed.allCases.count
            return (pages[day.description], lastSuccess, lastFailure != nil, unavailable, partial)
        }
        if let page, let primary = page.primary {
            let status: String
            if page.failed {
                status = "离线 · 上次核对 \(Self.timeText(page.checkedAt))"
            } else if unavailable.contains(primary.source.publisher) {
                status = "来源暂不可用 · 缓存记录"
            } else {
                status = primary.correctedAt.map { "来源已更正 · \(Self.timeText($0))" } ?? primary.source.publisher
            }
            return .event(primary, secondary: [], status: status)
        }
        if let removal = page?.removals?.max(by: { $0.revision < $1.revision }) { return .removed(removal) }
        if day == today {
            if page?.failed == true || (page == nil && failed) {
                return .offlineEmpty
            }
            if partial || !unavailable.isEmpty { return .partiallyChecked }
            if page == nil && checked == nil { return .waiting }
            return .emptyToday
        }
        return .emptyHistory
    }

    func card(for day: CivilDate, today: CivilDate) -> (tag: String, title: String, status: String) {
        switch state(for: day, today: today) {
        case .event(let event, _, let status):
            return (event.tag, event.title, status)
        case .waiting:
            return ("AI", "正在核对今日发行…", "PyTorch · Transformers · vLLM")
        case .future:
            return ("未至", "等这一天到来", "发布后再来看看")
        case .emptyToday:
            return ("AI", "今日暂无重要正式发行", "已核对三个官方项目")
        case .partiallyChecked:
            return ("AI", "已核对项目暂无新发行", "部分来源暂不可用 · 点此查看")
        case .emptyHistory:
            return ("记录", "暂无这一天的发行记录", "仅保留近期官方发行")
        case .removed(let removal):
            return ("记录更新", removal.reason.title, "来源更新于 \(Self.timeText(removal.revision))")
        case .offlineEmpty:
            return ("离线", "暂无法连接发行来源", "点此查看重试时间")
        }
    }

    func refresh(force: Bool = false, calendar: Calendar = .kairos) {
        let now = Date()
        let today = CivilDate.today(calendar: calendar, now: now).description
        let work = lock.withLock { () -> (UUID, [Feed])? in
            resetForTimeZoneIfNeeded(calendar.timeZone.identifier)
            guard requestID == nil else { return nil }
            if force, let lastAttempt, now.timeIntervalSince(lastAttempt) < 60 { return nil }
            let feeds = Feed.allCases.filter { feed in
                let status = feedStatus[feed]
                if let retry = status?.retryAfter, retry > now { return false }
                if force || (status?.failures ?? 0) > 0 || status?.checkedDay != today { return true }
                guard let checked = status?.lastSuccess else { return true }
                return now.timeIntervalSince(checked) >= SettingsStore.shared.refreshInterval.seconds
            }
            guard !feeds.isEmpty else { return nil }
            let token = UUID()
            requestID = token
            lastAttempt = now
            return (token, feeds)
        }
        guard let (token, feeds) = work else { return }
        Task.detached { [weak self] in
            guard let self else { return }
            let results = await withTaskGroup(of: (Feed, FeedResult).self) { group in
                for feed in feeds {
                    group.addTask { (feed, await self.fetch(feed, calendar: calendar)) }
                }
                var results: [Feed: FeedResult] = [:]
                for await (feed, result) in group { results[feed] = result }
                return results
            }
            self.finish(token, calendar: calendar, results: results)
        }
    }

    func clearCache() {
        lock.withLock {
            resetCacheState()
            try? FileManager.default.removeItem(at: cacheURL)
        }
        notify()
    }

    func apply(pages newPages: [DailyPage], success: Bool) {
        lock.withLock {
            mergeLocked(newPages, success: success, now: Date())
        }
        notify()
    }

    private func fetch(_ feed: Feed, calendar: Calendar) async -> FeedResult {
        var request = URLRequest(url: feed.url, timeoutInterval: 12)
        request.setValue("Kairos desktop calendar", forHTTPHeaderField: "User-Agent")
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .failed(retry: nil) }
            guard http.statusCode == 200 else {
                var retry = FeedBackoff.retryDate(from: http.value(forHTTPHeaderField: "Retry-After"))
                if http.value(forHTTPHeaderField: "X-RateLimit-Remaining") == "0",
                   let raw = http.value(forHTTPHeaderField: "X-RateLimit-Reset"), let seconds = Double(raw), seconds.isFinite {
                    let reset = Date(timeIntervalSince1970: seconds)
                    retry = max(retry ?? reset, reset)
                }
                return .failed(retry: retry)
            }
            let now = Date()
            let events = try AIReleaseFeed.events(from: data, project: feed, calendar: calendar, now: now)
            let grouped = Dictionary(grouping: events, by: \.occurredDate)
            var pages = grouped.map { date, events in
                DailyPage(date: date, primary: events.first, secondary: Array(events.dropFirst()), checkedAt: now, failed: false)
            }
            let today = CivilDate.today(calendar: calendar, now: now).description
            if grouped[today] == nil {
                pages.append(DailyPage(date: today, primary: nil, secondary: [], checkedAt: now, failed: false))
            }
            return .updated(pages)
        } catch {
            return .failed(retry: nil)
        }
    }

    private func finish(_ token: UUID, calendar: Calendar, results: [Feed: FeedResult]) {
        let applied = lock.withLock {
            guard requestID == token, timeZoneID == calendar.timeZone.identifier,
                  TimeZone.current.identifier == timeZoneID else { return false }
            requestID = nil
            let now = Date()
            var incoming: [DailyPage] = []
            for (feed, result) in results {
                var status = feedStatus[feed, default: FeedStatus()]
                switch result {
                case .updated(let updates):
                    incoming += updates
                    if let checkedAt = updates.map(\.checkedAt).max() {
                        status.lastSuccess = checkedAt
                        status.checkedDay = CivilDate.today(calendar: calendar, now: checkedAt).description
                    }
                    status.failures = 0
                    status.retryAfter = nil
                case .failed(let retry):
                    status.failures += 1
                    let backoff = now.addingTimeInterval(FeedBackoff.delay(failureCount: status.failures))
                    status.retryAfter = max(backoff, retry ?? backoff)
                }
                feedStatus[feed] = status
            }
            let allFailed = Feed.allCases.allSatisfy { (feedStatus[$0]?.failures ?? 0) > 0 }
            if !incoming.isEmpty {
                for day in pages.keys { pages[day]?.failed = false }
            }
            if !incoming.isEmpty || allFailed {
                mergeLocked(incoming, success: !incoming.isEmpty, now: now)
            }
            return true
        }
        if applied { notify() }
    }

    private func mergeLocked(_ incoming: [DailyPage], success: Bool, now: Date) {
        guard success else {
            for key in pages.keys { pages[key]?.failed = true }
            lastFailure = now
            return
        }
        let existingEvents = pages.values.flatMap { [$0.primary].compactMap { $0 } + $0.secondary }
        var latest = Dictionary(existingEvents.map { ($0.id, $0) }, uniquingKeysWith: Self.newer)
        for page in incoming {
            for var event in [page.primary].compactMap({ $0 }) + page.secondary {
                if let old = latest[event.id], old.publishedAt <= event.publishedAt {
                    event.correctedAt = old.correctedAt
                    if event.geomagneticKp == nil,
                       old.title != event.title || old.magnitude != event.magnitude || old.occurredAt != event.occurredAt {
                        event.correctedAt = event.publishedAt
                    }
                }
                latest[event.id] = latest[event.id].map { Self.newer($0, event) } ?? event
            }
        }

        var removalsByDay: [String: [String: EventRemoval]] = [:]
        for page in Array(pages.values) + incoming {
            for removal in page.removals ?? [] {
                let prior = removalsByDay[page.date]?[removal.id]
                if prior.map({ $0.revision <= removal.revision }) ?? true {
                    removalsByDay[page.date, default: [:]][removal.id] = removal
                }
            }
        }
        let newestRemoval = Dictionary(removalsByDay.values.flatMap { $0.values.map { ($0.id, $0.revision) } },
                                       uniquingKeysWith: max)
        for date in Array(removalsByDay.keys) {
            for removal in removalsByDay[date, default: [:]].values {
                if let event = latest[removal.id], event.publishedAt > removal.revision {
                    removalsByDay[date]?.removeValue(forKey: removal.id)
                }
            }
        }

        for (id, revision) in newestRemoval {
            if let event = latest[id], event.publishedAt <= revision { latest.removeValue(forKey: id) }
        }
        let byDay = Dictionary(grouping: latest.values, by: \.occurredDate)
        let checked = Dictionary(incoming.map { ($0.date, $0.checkedAt) }, uniquingKeysWith: max)
        for day in Set(pages.keys).union(checked.keys).union(byDay.keys) {
            let ranked = (byDay[day] ?? []).sorted {
                let score = EventSelector.score($0)
                let otherScore = EventSelector.score($1)
                return score == otherScore ? $0.id < $1.id : score > otherScore
            }
            let removals = Array(removalsByDay[day, default: [:]].values)
            pages[day] = DailyPage(date: day, primary: ranked.first, secondary: Array(ranked.dropFirst().prefix(2)),
                                   checkedAt: checked[day] ?? pages[day]?.checkedAt ?? now,
                                   failed: checked[day] == nil && (pages[day]?.failed ?? false),
                                   removals: removals.isEmpty ? nil : removals)
        }
        lastSuccess = now
        lastFailure = nil
        let cutoff = CivilDate.today().adding(days: -90).description
        pages = pages.filter { $0.key >= cutoff }
        saveLocked()
    }

    private static func newer(_ a: DailyEvent, _ b: DailyEvent) -> DailyEvent {
        a.publishedAt > b.publishedAt ? a : b
    }

    private func notify() {
        DispatchQueue.main.async { [weak self] in
            guard let self, let onChange = self.onChange else { return }
            PaperPainter.clearCache()
            onChange()
        }
    }

    private func resetCacheState() {
        pages.removeAll()
        requestID = nil
        lastSuccess = nil
        lastAttempt = nil
        lastFailure = nil
        feedStatus.removeAll()
    }

    private func resetForTimeZoneIfNeeded(_ identifier: String) {
        guard timeZoneID != identifier else { return }
        resetCacheState()
        timeZoneID = identifier
    }

    private func load() {
        guard let data = try? Data(contentsOf: cacheURL),
              let envelope = try? JSONDecoder().decode(NewsCacheEnvelope.self, from: data),
              envelope.timeZoneID == timeZoneID else { return }
        for page in envelope.pages {
            let events = ([page.primary].compactMap { $0 } + page.secondary).filter { $0.occurredAt != nil }
            // Older entries used publication date for occurrence and must be verified again.
            let primary = events.first
            pages[page.date] = DailyPage(date: page.date, primary: primary,
                                         secondary: Array(events.dropFirst()),
                                         checkedAt: page.checkedAt, failed: page.failed, removals: page.removals)
        }
        lastSuccess = pages.values.map(\.checkedAt).max()
    }

    private func saveLocked() {
        let envelope = NewsCacheEnvelope(timeZoneID: timeZoneID, pages: Array(pages.values))
        if let data = try? JSONEncoder().encode(envelope) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    private static func timeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: date)
    }
}
