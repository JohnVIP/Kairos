import CoreLocation
import Foundation
import MapKit

@MainActor
final class CoreLocationProvider: NSObject, CLLocationManagerDelegate {
    static let shared = CoreLocationProvider()

    private var manager: CLLocationManager?
    private var continuations: [CheckedContinuation<CLLocation?, Never>] = []
    private var pendingAuthUpgrade = false
    private var hasRequestedAuthorizationInSession = false
    var onAuthorizationGranted: (() -> Void)?

    nonisolated static func shouldRequestAuthorization(
        status: CLAuthorizationStatus,
        allowPrompt: Bool,
        alreadyPrompted: Bool
    ) -> Bool {
        status == .notDetermined && allowPrompt && !alreadyPrompted
    }

    private override init() {
        super.init()
    }

    private func ensureManager() -> CLLocationManager {
        if let manager { return manager }
        let created = CLLocationManager()
        created.delegate = self
        created.desiredAccuracy = kCLLocationAccuracyKilometer
        manager = created
        return created
    }

    /// Attempts to obtain a city-level physical location from macOS CoreLocation (Wi-Fi positioning).
    /// Returns nil quickly if permission is denied, restricted, or not yet granted.
    /// Never pops up a system authorization prompt during silent background refreshes (`allowAuthorizationPrompt == false`).
    func resolveCurrentLocation(timeout: TimeInterval = 5.0, allowAuthorizationPrompt: Bool = false) async -> WeatherLocation? {
        guard CLLocationManager.locationServicesEnabled() else { return nil }
        let manager = ensureManager()
        let status = manager.authorizationStatus

        switch status {
        case .denied, .restricted:
            return nil
        case .notDetermined:
            if Self.shouldRequestAuthorization(
                status: status,
                allowPrompt: allowAuthorizationPrompt,
                alreadyPrompted: hasRequestedAuthorizationInSession
            ) {
                // Trigger system permission prompt non-blockingly at most once on explicit opt-in;
                // GeoIP fallback handles immediate weather, and granting permission upgrades immediately.
                hasRequestedAuthorizationInSession = true
                pendingAuthUpgrade = true
                manager.requestWhenInUseAuthorization()
            }
            return nil
        case .authorized, .authorizedAlways:
            break
        @unknown default:
            return nil
        }

        if let cached = manager.location, abs(cached.timestamp.timeIntervalSinceNow) < 1800 {
            return await reverseGeocode(cached)
        }

        guard let coordinateLocation = await requestOneShotLocation(manager: manager, timeout: timeout) else {
            return nil
        }
        return await reverseGeocode(coordinateLocation)
    }

    private func requestOneShotLocation(manager: CLLocationManager, timeout: TimeInterval) async -> CLLocation? {
        await withCheckedContinuation { continuation in
            continuations.append(continuation)
            if continuations.count == 1 {
                manager.requestLocation()
                Task { @MainActor [weak self] in
                    try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                    self?.completeAll(with: nil)
                }
            }
        }
    }

    private func completeAll(with location: CLLocation?) {
        guard !continuations.isEmpty else { return }
        let waiting = continuations
        continuations.removeAll()
        for continuation in waiting {
            continuation.resume(returning: location)
        }
    }

    private func reverseGeocode(_ location: CLLocation) async -> WeatherLocation {
        let locale = Locale(identifier: "zh_Hans_CN")
        if #available(macOS 26.0, *) {
            if let request = MKReverseGeocodingRequest(location: location) {
                request.preferredLocale = locale
                if let item = try? await request.mapItems.first,
                   let address = item.addressRepresentations {
                    let rawCity = address.cityName ?? address.cityWithContext ?? "当前位置"
                    let normalized = Self.normalizeCityName(rawCity)
                    return WeatherLocation(
                        name: normalized,
                        region: address.cityWithContext,
                        country: address.regionName,
                        latitude: location.coordinate.latitude,
                        longitude: location.coordinate.longitude,
                        isAutomatic: true
                    )
                }
            }
        } else if let legacy = await Self.legacyReverseGeocode(location, locale: locale) {
            return legacy
        }
        return WeatherLocation(
            name: "当前位置",
            region: nil,
            country: nil,
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            isAutomatic: true
        )
    }

    @available(macOS, deprecated: 26.0)
    private static func legacyReverseGeocode(_ location: CLLocation, locale: Locale) async -> WeatherLocation? {
        let geocoder = CLGeocoder()
        guard let placemarks = try? await geocoder.reverseGeocodeLocation(location, preferredLocale: locale),
              let placemark = placemarks.first else { return nil }
        let rawCity = placemark.locality
            ?? placemark.subAdministrativeArea
            ?? placemark.administrativeArea
            ?? "当前位置"
        return WeatherLocation(
            name: normalizeCityName(rawCity),
            region: placemark.administrativeArea,
            country: placemark.country,
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            isAutomatic: true
        )
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let latest = locations.last
        Task { @MainActor in
            self.completeAll(with: latest)
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        Task { @MainActor in
            self.completeAll(with: nil)
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            if status == .authorized || status == .authorizedAlways {
                if self.pendingAuthUpgrade {
                    self.pendingAuthUpgrade = false
                    self.onAuthorizationGranted?()
                }
            } else if status == .denied || status == .restricted {
                self.pendingAuthUpgrade = false
                self.completeAll(with: nil)
            }
        }
    }

    nonisolated static func normalizeCityName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "当前位置" }
        for suffix in ["特别行政区", "自治州", "地区", "市"] {
            if trimmed.hasSuffix(suffix), trimmed.count > suffix.count + 1 {
                return String(trimmed.dropLast(suffix.count))
            }
        }
        return trimmed
    }
}
