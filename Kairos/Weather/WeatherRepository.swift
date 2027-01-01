import Foundation

extension Notification.Name {
    static let kairosWeatherDidChange = Notification.Name("kairosWeatherDidChange")
}

final class WeatherRepository {
    static let shared = WeatherRepository()

    private let session: URLSession
    private let settings: SettingsStore
    private var requestTask: Task<Void, Never>?
    private var mode: WeatherMode?
    private var preferredLocation: WeatherLocation?
    private let lock = NSLock()
    private let cacheURL: URL
    private let useCoreLocation: Bool
    private var location: WeatherLocation?
    private var locationResolvedAt: Date?
    private var days: [String: DailyWeather] = [:]
    private var lastSuccess: Date?
    private var lastAttempt: Date?
    private var lastFailure: Date?
    private var retryAfter: Date?
    private var failures = 0
    private var requestID: UUID?
    private var timeZoneID = TimeZone.current.identifier
    var onChange: (() -> Void)?

    init(cacheURL: URL? = nil, session: URLSession = .shared, useCoreLocation: Bool = true,
         settings: SettingsStore = .shared) {
        self.settings = settings
        self.mode = settings.weatherMode
        self.preferredLocation = settings.weatherMode == .manual ? settings.weatherLocation : nil
        self.session = session
        self.useCoreLocation = useCoreLocation
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
            .appendingPathComponent("Kairos", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        self.cacheURL = cacheURL ?? folder.appendingPathComponent("weather-v1.json")
        load()
        if useCoreLocation {
            Task { @MainActor [weak self] in
                CoreLocationProvider.shared.onAuthorizationGranted = { [weak self] in
                    guard let self, self.settings.weatherMode == .automatic else { return }
                    self.refresh(force: true)
                }
            }
        }
    }

    var nextRetryDate: Date? {
        let now = Date()
        return lock.withLock {
            let next = max(retryAfter ?? .distantPast, lastAttempt?.addingTimeInterval(5) ?? .distantPast)
            return next > now ? next : nil
        }
    }

    var updateStatus: String? {
        let now = Date()
        return lock.withLock {
            FeedBackoff.updateStatus(
                lastSuccess: lastSuccess,
                retryAt: max(retryAfter ?? .distantPast, lastAttempt?.addingTimeInterval(5) ?? .distantPast),
                now: now
            )
        }
    }

    var isRefreshing: Bool { lock.withLock { requestID != nil } }

    var activeLocation: WeatherLocation? {
        lock.withLock {
            synchronizeLocationLocked()
            guard mode != .hidden, mode != nil else { return nil }
            return preferredLocation ?? location
        }
    }

    func state(for day: CivilDate, today: CivilDate) -> WeatherDisplayState {
        if settings.weatherMode == .hidden { return .hidden }
        if settings.weatherMode == nil || (settings.weatherMode == .manual && settings.weatherLocation == nil) {
            return .needsSetup
        }
        let delta = today.days(until: day)
        guard (-31...15).contains(delta) else { return .outOfRange }
        let (weather, resolvedLocation, checked, failed, inFlight) = lock.withLock {
            resetForTimeZoneIfNeeded(TimeZone.current.identifier)
            synchronizeLocationLocked()
            let loc = preferredLocation ?? location
            return (loc == location ? days[day.description] : nil, loc, lastSuccess, lastFailure != nil, requestID != nil)
        }
        if let weather, let resolvedLocation {
            let age = Date().timeIntervalSince(weather.updatedAt)
            let stale = failed || !(0..<3600).contains(age)
            let isLive = day == today && weather.currentTempC != nil && !stale
            return .available(weather, location: resolvedLocation, isLiveToday: isLive, offline: stale)
        }
        if checked == nil && (inFlight || !failed) {
            return .loading
        }
        if failed {
            return .unavailable
        }
        return .outOfRange
    }

    func nearbyForecast(around day: CivilDate, today: CivilDate, maxDays: Int = 5) -> [(day: CivilDate, weather: DailyWeather)] {
        guard maxDays > 0, settings.weatherMode != .hidden else { return [] }
        return lock.withLock {
            synchronizeLocationLocked()
            let loc = preferredLocation ?? location
            guard loc != nil, loc == location else { return [] }
            let startOffset = day == today ? 0 : -1
            let candidateOffsets = Array(startOffset..<(startOffset + maxDays))
            var result: [(day: CivilDate, weather: DailyWeather)] = []
            for offset in candidateOffsets {
                let target = day.adding(days: offset)
                if let item = days[target.description] {
                    result.append((target, item))
                }
            }
            if result.count < maxDays {
                // If viewing near the right edge of forecast, slide window left to fill up to maxDays.
                let earliest = result.first?.day ?? day
                for back in 1...maxDays where result.count < maxDays {
                    let target = earliest.adding(days: -back)
                    if let item = days[target.description], !result.contains(where: { $0.day == target }) {
                        result.insert((target, item), at: 0)
                    }
                }
            }
            return result
        }
    }

    func refresh(force: Bool = false, allowLocationPrompt: Bool = false, calendar: Calendar = .kairos) {
        let now = Date()
        let pending: (UUID, WeatherLocation?)? = lock.withLock {
            resetForTimeZoneIfNeeded(calendar.timeZone.identifier)
            synchronizeLocationLocked()
            guard requestID == nil, mode == .automatic || (mode == .manual && preferredLocation != nil) else { return nil }
            if let retryAfter, retryAfter > now { return nil }
            if !force {
                if let lastSuccess, now.timeIntervalSince(lastSuccess) < 1800 {
                    if let today = days[CivilDate.today(calendar: calendar, now: now).description],
                       (0..<3600).contains(now.timeIntervalSince(today.updatedAt)) {
                        return nil
                    }
                }
            } else if let lastAttempt, now.timeIntervalSince(lastAttempt) < 5 {
                return nil
            }
            let id = UUID()
            requestID = id
            lastAttempt = now
            return (id, preferredLocation)
        }
        guard let (token, selection) = pending else { return }

        let task = Task.detached { [weak self] in
            guard let self, !Task.isCancelled else { return }
            let result = await self.performFetch(
                preferredLocation: selection,
                force: force,
                allowLocationPrompt: allowLocationPrompt,
                calendar: calendar
            )
            guard !Task.isCancelled else { return }
            self.finish(token: token, calendar: calendar, result: result)
        }
        lock.withLock {
            if requestID == token { requestTask = task }
            else { task.cancel() }
        }
    }

    func setLocation(_ newLocation: WeatherLocation?) {
        configure(newLocation == nil ? .automatic : .manual, location: newLocation)
    }

    func configure(_ mode: WeatherMode, location: WeatherLocation? = nil) {
        let previousMode = settings.weatherMode
        settings.updatePreferences {
            settings.weatherMode = mode
            settings.weatherLocation = mode == .manual ? location : nil
        }
        lock.withLock { synchronizeLocationLocked(forceReset: true) }
        notify()
        refresh(force: true, allowLocationPrompt: mode == .automatic && previousMode != .automatic)
    }

    // Settings notifications are synchronous. Observers can read the repository
    // before setLocation returns, or settings can change outside this instance.
    private func synchronizeLocationLocked(forceReset: Bool = false) {
        let newMode = settings.weatherMode
        let selected = newMode == .manual ? settings.weatherLocation : nil
        guard forceReset || selected != preferredLocation || newMode != mode else { return }
        mode = newMode
        preferredLocation = selected
        location = selected
        locationResolvedAt = nil
        clearCacheLocked()
    }

    func clearCache() {
        lock.withLock { clearCacheLocked() }
        notify()
    }

    private func clearCacheLocked() {
        requestTask?.cancel()
        requestTask = nil
        days.removeAll()
        lastSuccess = nil
        lastFailure = nil
        lastAttempt = nil
        retryAfter = nil
        failures = 0
        requestID = nil
        try? FileManager.default.removeItem(at: cacheURL)
    }

    func apply(days newDays: [DailyWeather], location newLocation: WeatherLocation, success: Bool, now: Date = Date()) {
        lock.withLock {
            if success {
                location = newLocation
                locationResolvedAt = now
                days = Dictionary(newDays.map { ($0.date, $0) }, uniquingKeysWith: { _, latest in latest })
                lastSuccess = now
                lastFailure = nil
                failures = 0
                retryAfter = nil
                pruneAndSaveLocked()
            } else {
                lastFailure = now
                failures += 1
            }
        }
        notify()
    }

    func searchCities(query: String, countryCode: String? = nil) async throws -> [WeatherLocation] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        var items = [
            URLQueryItem(name: "name", value: trimmed),
            URLQueryItem(name: "count", value: "8"),
            URLQueryItem(name: "language", value: "zh"),
            URLQueryItem(name: "format", value: "json")
        ]
        if let countryCode, !countryCode.isEmpty {
            items.append(URLQueryItem(name: "countryCode", value: countryCode))
        }
        components.queryItems = items
        guard let url = components.url else { return [] }
        var request = URLRequest(url: url, timeoutInterval: 10)
        request.setValue("Kairos desktop calendar", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw URLError(.badServerResponse)
        }
        return try Self.parseGeocoding(data: data)
    }

    static func parseGeocoding(data: Data, preferredRegion: String? = nil) throws -> [WeatherLocation] {
        struct Response: Decodable {
            struct Item: Decodable {
                let name: String
                let admin1: String?
                let country: String?
                let latitude: Double
                let longitude: Double
            }
            let results: [Item]?
        }
        let decoded = try JSONDecoder().decode(Response.self, from: data)
        var list = (decoded.results ?? []).map {
            WeatherLocation(
                name: CoreLocationProvider.normalizeCityName($0.name),
                region: $0.admin1,
                country: $0.country,
                latitude: $0.latitude,
                longitude: $0.longitude,
                isAutomatic: false
            )
        }
        if let region = preferredRegion?.trimmingCharacters(in: .whitespacesAndNewlines), !region.isEmpty {
            let normRegion = CoreLocationProvider.normalizeCityName(region)
            list.sort { a, b in
                let aMatch = Self.regionMatches(a.region, target: normRegion)
                let bMatch = Self.regionMatches(b.region, target: normRegion)
                if aMatch != bMatch { return aMatch }
                return false
            }
        }
        return list
    }

    private static func regionMatches(_ candidate: String?, target: String) -> Bool {
        guard let candidate else { return false }
        let norm = CoreLocationProvider.normalizeCityName(candidate)
        return norm == target || candidate.contains(target) || target.contains(norm)
    }

    static func parseIPIPNet(data: Data) -> (city: String, province: String?, country: String?)? {
        struct Response: Decodable {
            struct Payload: Decodable {
                let location: [String]?
            }
            let ret: String?
            let data: Payload?
        }
        guard let decoded = try? JSONDecoder().decode(Response.self, from: data),
              decoded.ret == "ok",
              let parts = decoded.data?.location, parts.count >= 2 else { return nil }
        let country = parts[0].trimmingCharacters(in: .whitespacesAndNewlines)
        let province = parts[1].trimmingCharacters(in: .whitespacesAndNewlines)
        let cityRaw = (parts.count >= 3 ? parts[2] : "").trimmingCharacters(in: .whitespacesAndNewlines)
        let chosen = !cityRaw.isEmpty ? cityRaw : province
        guard !chosen.isEmpty else { return nil }
        return (CoreLocationProvider.normalizeCityName(chosen), province.isEmpty ? nil : province, country.isEmpty ? nil : country)
    }

    static func parsePCOnline(data: Data) -> (city: String, province: String?)? {
        struct Response: Decodable {
            let pro: String?
            let city: String?
            let err: String?
        }
        let gbk = String.Encoding(rawValue: CFStringConvertEncodingToNSStringEncoding(
            CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue)
        ))
        let text = String(data: data, encoding: gbk) ?? String(data: data, encoding: .utf8)
        guard let trimmed = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              let utf8 = trimmed.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(Response.self, from: utf8) else { return nil }
        let cityRaw = decoded.city?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let proRaw = decoded.pro?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let chosen = !cityRaw.isEmpty ? cityRaw : proRaw
        guard !chosen.isEmpty else { return nil }
        return (CoreLocationProvider.normalizeCityName(chosen), proRaw.isEmpty ? nil : proRaw)
    }

    static func isTimezoneConsistent(ipTimeZoneID: String?, local: TimeZone) -> Bool {
        guard let ipTimeZoneID, let remote = TimeZone(identifier: ipTimeZoneID) else { return true }
        return abs(remote.secondsFromGMT() - local.secondsFromGMT()) <= 7200
    }

    static func isMainlandChinaTimeZone(_ timeZone: TimeZone) -> Bool {
        let chinaIDs: Set<String> = ["Asia/Shanghai", "Asia/Chongqing", "Asia/Harbin", "Asia/Urumqi", "Asia/Kashgar"]
        return chinaIDs.contains(timeZone.identifier)
    }

    static func parseForecast(data: Data, now: Date = Date()) throws -> [DailyWeather] {
        struct ForecastResponse: Decodable {
            struct Current: Decodable {
                let time: String?
                let temperature2m: Double?
                let apparentTemperature: Double?
                let relativeHumidity2m: Int?
                let weatherCode: Int?
                let windSpeed10m: Double?

                enum CodingKeys: String, CodingKey {
                    case time
                    case temperature2m = "temperature_2m"
                    case apparentTemperature = "apparent_temperature"
                    case relativeHumidity2m = "relative_humidity_2m"
                    case weatherCode = "weather_code"
                    case windSpeed10m = "wind_speed_10m"
                }
            }

            struct Daily: Decodable {
                let time: [String]
                let weatherCode: [Int?]
                let tempMax: [Double?]
                let tempMin: [Double?]
                let precipitationProbMax: [Int?]?

                enum CodingKeys: String, CodingKey {
                    case time
                    case weatherCode = "weather_code"
                    case tempMax = "temperature_2m_max"
                    case tempMin = "temperature_2m_min"
                    case precipitationProbMax = "precipitation_probability_max"
                }
            }

            let current: Current?
            let daily: Daily
            let timezone: String?
        }

        let decoded = try JSONDecoder().decode(ForecastResponse.self, from: data)
        // A delayed forecast response must retain the observation's actual age.
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = decoded.timezone.flatMap { TimeZone(identifier: $0) } ?? .current
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm"
        let observedAt = decoded.current?.time.flatMap { formatter.date(from: $0) }
        let currentDayPrefix = observedAt.map { String(formatter.string(from: $0).prefix(10)) }
        var output: [DailyWeather] = []

        for index in decoded.daily.time.indices {
            let dateStr = decoded.daily.time[index]
            guard index < decoded.daily.weatherCode.count,
                  index < decoded.daily.tempMax.count,
                  index < decoded.daily.tempMin.count,
                  let maxT = decoded.daily.tempMax[index],
                  let minT = decoded.daily.tempMin[index]
            else { continue }
            let dailyCode = decoded.daily.weatherCode[index] ?? 0
            let precip: Int? = {
                guard let list = decoded.daily.precipitationProbMax, index < list.count else { return nil }
                return list[index]
            }()
            let isCurrentDay = (dateStr == currentDayPrefix)
            let code = (isCurrentDay ? decoded.current?.weatherCode : nil) ?? dailyCode

            output.append(DailyWeather(
                date: dateStr,
                weatherCode: code,
                tempMaxC: maxT,
                tempMinC: minT,
                precipitationProbability: precip,
                currentTempC: isCurrentDay ? decoded.current?.temperature2m : nil,
                apparentTempC: isCurrentDay ? decoded.current?.apparentTemperature : nil,
                humidity: isCurrentDay ? decoded.current?.relativeHumidity2m : nil,
                windSpeedKmh: isCurrentDay ? decoded.current?.windSpeed10m : nil,
                updatedAt: isCurrentDay ? (observedAt ?? now) : now
            ))
        }
        return output
    }

    private enum FetchOutcome {
        case success(WeatherLocation, [DailyWeather])
        case failure(retry: Date?)
    }

    private func performFetch(
        preferredLocation: WeatherLocation?,
        force: Bool,
        allowLocationPrompt: Bool,
        calendar: Calendar
    ) async -> FetchOutcome {
        let resolvedLocation: WeatherLocation?
        if let preferredLocation {
            resolvedLocation = preferredLocation
        } else {
            let (cached, resolvedAt) = lock.withLock { (location, locationResolvedAt) }
            let cacheFresh = cached != nil && cached?.isAutomatic == true
                && resolvedAt.map { Date().timeIntervalSince($0) < 1800 } == true
            if !force, cacheFresh, let cached {
                resolvedLocation = cached
            } else if let detected = await detectAutomaticLocation(
                timeZone: calendar.timeZone,
                allowLocationPrompt: allowLocationPrompt
            ) {
                resolvedLocation = detected
            } else if let cached, cached.isAutomatic {
                resolvedLocation = cached
            } else {
                resolvedLocation = nil
            }
        }
        guard !Task.isCancelled, let targetLocation = resolvedLocation else {
            return .failure(retry: nil)
        }

        func coordinate(_ value: Double) -> String {
            String(format: targetLocation.isAutomatic ? "%.2f" : "%.4f", locale: Locale(identifier: "en_US_POSIX"), value)
        }
        var components = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        components.queryItems = [
            URLQueryItem(name: "latitude", value: coordinate(targetLocation.latitude)),
            URLQueryItem(name: "longitude", value: coordinate(targetLocation.longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,relative_humidity_2m,apparent_temperature,weather_code,wind_speed_10m"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max"),
            URLQueryItem(name: "past_days", value: "31"),
            URLQueryItem(name: "forecast_days", value: "16"),
            URLQueryItem(name: "timezone", value: calendar.timeZone.identifier)
        ]
        guard let url = components.url else { return .failure(retry: nil) }
        var request = URLRequest(url: url, timeoutInterval: 12)
        request.setValue("Kairos desktop calendar", forHTTPHeaderField: "User-Agent")

        do {
            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else { return .failure(retry: nil) }
            guard http.statusCode == 200 else {
                let retry = FeedBackoff.retryDate(from: http.value(forHTTPHeaderField: "Retry-After"))
                return .failure(retry: retry)
            }
            let parsed = try Self.parseForecast(data: data, now: Date())
            guard !parsed.isEmpty else { return .failure(retry: nil) }
            return .success(targetLocation, parsed)
        } catch {
            return .failure(retry: nil)
        }
    }

    /// 3-tier VPN-safe automatic location detection:
    /// 1) macOS native CoreLocation (Wi-Fi positioning — unaffected by VPN/proxy)
    /// 2) Domestic direct-routed GeoIP when system timezone is Mainland China (bypasses proxy rules)
    /// 3) Global GeoIP with timezone consistency validation (rejects distant VPN exit nodes)
    private func detectAutomaticLocation(timeZone: TimeZone, allowLocationPrompt: Bool) async -> WeatherLocation? {
        if useCoreLocation,
           let native = await CoreLocationProvider.shared.resolveCurrentLocation(allowAuthorizationPrompt: allowLocationPrompt) {
            return native
        }

        guard !Task.isCancelled else { return nil }
        if Self.isMainlandChinaTimeZone(timeZone) {
            if let domestic = await fetchDomesticChinaLocation() {
                return domestic
            }
        }

        guard !Task.isCancelled else { return nil }
        if let geo = await fetchGeoJS(localTimeZone: timeZone) {
            return await localizeLocationName(geo)
        }
        guard !Task.isCancelled else { return nil }
        if let geo = await fetchIPWhoIs(localTimeZone: timeZone) {
            return await localizeLocationName(geo)
        }
        return nil
    }

    private func fetchDomesticChinaLocation() async -> WeatherLocation? {
        if let parsed = await fetchIPIPNet(),
           let resolved = await geocodeDomesticCity(city: parsed.city, province: parsed.province, country: parsed.country) {
            return resolved
        }
        if let parsed = await fetchPCOnline(),
           let resolved = await geocodeDomesticCity(city: parsed.city, province: parsed.province, country: "中国") {
            return resolved
        }
        return nil
    }

    private func fetchIPIPNet() async -> (city: String, province: String?, country: String?)? {
        guard let url = URL(string: "https://myip.ipip.net/json") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 6)
        request.setValue("Kairos desktop calendar", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
        return Self.parseIPIPNet(data: data)
    }

    private func fetchPCOnline() async -> (city: String, province: String?)? {
        guard let url = URL(string: "https://whois.pconline.com.cn/ipJson.jsp?json=true") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 6)
        request.setValue("Kairos desktop calendar", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
        return Self.parsePCOnline(data: data)
    }

    private func geocodeDomesticCity(city: String, province: String?, country: String?) async -> WeatherLocation? {
        guard let url = geocodingURL(query: city, countryCode: (country == nil || country == "中国") ? "CN" : nil) else {
            return nil
        }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("Kairos desktop calendar", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              var match = (try? Self.parseGeocoding(data: data, preferredRegion: province))?.first
        else { return nil }
        match.isAutomatic = true
        return match
    }

    private func geocodingURL(query: String, countryCode: String?) -> URL? {
        var components = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        var items = [
            URLQueryItem(name: "name", value: query),
            URLQueryItem(name: "count", value: "8"),
            URLQueryItem(name: "language", value: "zh"),
            URLQueryItem(name: "format", value: "json")
        ]
        if let countryCode, !countryCode.isEmpty {
            items.append(URLQueryItem(name: "countryCode", value: countryCode))
        }
        components.queryItems = items
        return components.url
    }

    private func fetchGeoJS(localTimeZone: TimeZone) async -> WeatherLocation? {
        struct GeoJS: Decodable {
            let city: String?
            let region: String?
            let country: String?
            let latitude: String?
            let longitude: String?
            let timezone: String?
        }
        guard let url = URL(string: "https://get.geojs.io/v1/ip/geo.json") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("Kairos desktop calendar", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let geo = try? JSONDecoder().decode(GeoJS.self, from: data),
              Self.isTimezoneConsistent(ipTimeZoneID: geo.timezone, local: localTimeZone),
              let lat = geo.latitude.flatMap(Double.init),
              let lon = geo.longitude.flatMap(Double.init)
        else { return nil }
        let name = CoreLocationProvider.normalizeCityName((geo.city?.isEmpty == false ? geo.city : geo.region) ?? "当前位置")
        return WeatherLocation(name: name, region: geo.region, country: geo.country,
                               latitude: lat, longitude: lon, isAutomatic: true)
    }

    private func fetchIPWhoIs(localTimeZone: TimeZone) async -> WeatherLocation? {
        struct IPWho: Decodable {
            struct TZ: Decodable { let id: String? }
            let success: Bool?
            let city: String?
            let region: String?
            let country: String?
            let latitude: Double?
            let longitude: Double?
            let timezone: TZ?
        }
        guard let url = URL(string: "https://ipwho.is/") else { return nil }
        var request = URLRequest(url: url, timeoutInterval: 8)
        request.setValue("Kairos desktop calendar", forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await session.data(for: request),
              let http = response as? HTTPURLResponse, http.statusCode == 200,
              let geo = try? JSONDecoder().decode(IPWho.self, from: data),
              geo.success != false,
              Self.isTimezoneConsistent(ipTimeZoneID: geo.timezone?.id, local: localTimeZone),
              let lat = geo.latitude, let lon = geo.longitude
        else { return nil }
        let name = CoreLocationProvider.normalizeCityName((geo.city?.isEmpty == false ? geo.city : geo.region) ?? "当前位置")
        return WeatherLocation(name: name, region: geo.region, country: geo.country,
                               latitude: lat, longitude: lon, isAutomatic: true)
    }

    /// Translates an English IP-detected city name (e.g., "Shanghai") to Chinese ("上海") via Open-Meteo Geocoding when available.
    private func localizeLocationName(_ raw: WeatherLocation) async -> WeatherLocation {
        guard raw.name.allSatisfy(\.isASCII), raw.name != "当前位置" else { return raw }
        guard let candidates = try? await searchCities(query: raw.name), !candidates.isEmpty else { return raw }
        let nearest = candidates.min { a, b in
            let da = hypot(a.latitude - raw.latitude, a.longitude - raw.longitude)
            let db = hypot(b.latitude - raw.latitude, b.longitude - raw.longitude)
            return da < db
        }
        guard let nearest, hypot(nearest.latitude - raw.latitude, nearest.longitude - raw.longitude) < 1.5 else {
            return raw
        }
        return WeatherLocation(
            name: nearest.name,
            region: nearest.region ?? raw.region,
            country: nearest.country ?? raw.country,
            latitude: raw.latitude,
            longitude: raw.longitude,
            isAutomatic: true
        )
    }

    private func finish(token: UUID, calendar: Calendar, result: FetchOutcome) {
        let shouldNotify: Bool = lock.withLock {
            synchronizeLocationLocked()
            guard requestID == token, timeZoneID == calendar.timeZone.identifier else { return false }
            requestID = nil
            requestTask = nil
            let now = Date()
            switch result {
            case .success(let resolvedLocation, let newDays):
                location = resolvedLocation
                locationResolvedAt = now
                days = Dictionary(newDays.map { ($0.date, $0) }, uniquingKeysWith: { _, latest in latest })
                lastSuccess = now
                lastFailure = nil
                failures = 0
                retryAfter = nil
                pruneAndSaveLocked()
                return true
            case .failure(let retry):
                failures += 1
                lastFailure = now
                let backoff = now.addingTimeInterval(FeedBackoff.delay(failureCount: failures))
                retryAfter = max(backoff, retry ?? backoff)
                return true
            }
        }
        if shouldNotify { notify() }
    }

    private func resetForTimeZoneIfNeeded(_ identifier: String) {
        guard timeZoneID != identifier else { return }
        timeZoneID = identifier
        requestTask?.cancel()
        requestTask = nil
        days.removeAll()
        locationResolvedAt = nil
        lastAttempt = nil
        lastSuccess = nil
        lastFailure = nil
        retryAfter = nil
        failures = 0
        requestID = nil
    }

    private func pruneAndSaveLocked() {
        let cutoff = CivilDate.today().adding(days: -90).description
        days = days.filter { $0.key >= cutoff }
        guard let location else { return }
        let envelope = WeatherCacheEnvelope(
            location: location,
            timeZoneID: timeZoneID,
            updatedAt: lastSuccess ?? Date(),
            days: Array(days.values)
        )
        if let data = try? JSONEncoder().encode(envelope) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    private func load() {
        guard let data = try? Data(contentsOf: cacheURL),
              let envelope = try? JSONDecoder().decode(WeatherCacheEnvelope.self, from: data),
              envelope.timeZoneID == timeZoneID else { return }
        guard mode == .automatic || preferredLocation != nil else { return }
        if let manual = preferredLocation {
            guard envelope.location == manual else { return }
        } else if !envelope.location.isAutomatic { return }
        location = envelope.location
        locationResolvedAt = envelope.updatedAt
        for day in envelope.days {
            days[day.date] = day
        }
        lastSuccess = envelope.updatedAt
    }

    private func notify() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            PaperPainter.clearCache()
            self.onChange?()
            NotificationCenter.default.post(name: .kairosWeatherDidChange, object: self)
        }
    }
}
