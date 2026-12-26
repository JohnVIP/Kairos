import AppKit
import Foundation

enum CalendarSize: String, CaseIterable {
    case small
    case medium
    case large

    var scale: CGFloat {
        switch self {
        case .small: return 0.82
        case .medium: return 1
        case .large: return 1.2
        }
    }

    var title: String {
        switch self {
        case .small: return "小"
        case .medium: return "中"
        case .large: return "大"
        }
    }
}

enum AppearancePreference: String, CaseIterable {
    case system
    case ivory
    case graphite

    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .ivory: return "暖白纸"
        case .graphite: return "石墨纸"
        }
    }

    func resolvedDark(systemDark: Bool) -> Bool {
        switch self {
        case .system: return systemDark
        case .ivory: return false
        case .graphite: return true
        }
    }
}

enum WeekStart: String, CaseIterable {
    case monday
    case sunday

    var title: String {
        switch self {
        case .monday: return "周一"
        case .sunday: return "周日"
        }
    }
}

enum RefreshInterval: String, CaseIterable {
    case thirtyMinutes
    case hourly
    case daily

    var seconds: TimeInterval {
        switch self {
        case .thirtyMinutes: return 30 * 60
        case .hourly: return 60 * 60
        case .daily: return 24 * 60 * 60
        }
    }

    var title: String {
        switch self {
        case .thirtyMinutes: return "每 30 分钟"
        case .hourly: return "每小时"
        case .daily: return "每天一次"
        }
    }
}

struct SavedPlacement: Equatable {
    var displayID: UInt32
    var originX: CGFloat
    var originY: CGFloat
}

struct DisplayCalibration: Equatable {
    var pointsPerMillimeter: CGFloat
}

enum BottomCardMode: String, CaseIterable {
    case dailyTodo
    case aiEvents

    var title: String {
        switch self {
        case .dailyTodo: return "每日待办（含日签兜底）"
        case .aiEvents: return "每日 AI 事件"
        }
    }
}

enum StatusBarDisplayStyle: String, CaseIterable {
    case dynamicCalendarIcon
    case appIcon
    case appName
    case dayNumber
    case fullDate
    case lunar
    case weather
    case iconAndWeather

    var title: String {
        switch self {
        case .dynamicCalendarIcon: return "动态日历图标"
        case .appIcon: return "应用图标（知时）"
        case .appName: return "应用名称（知时）"
        case .dayNumber: return "仅当日数字"
        case .fullDate: return "完整日期"
        case .lunar: return "农历 / 节气"
        case .weather: return "当日天气"
        case .iconAndWeather: return "图标 + 天气"
        }
    }

    var usesWeather: Bool {
        self == .weather || self == .iconAndWeather
    }
}

struct PaperLook: Equatable {
    var dark: Bool
    var festivalEnabled: Bool
    var weekStartsOnMonday: Bool
    var temperatureUnit: TemperatureUnit = .celsius
    var bottomCardMode: BottomCardMode = .dailyTodo
    var theatreEnabled = false
    var hasMail = false

    static func current(systemDark: Bool, settings: SettingsStore = .shared) -> PaperLook {
        PaperLook(
            dark: settings.appearance.resolvedDark(systemDark: systemDark),
            festivalEnabled: settings.festivalEnabled,
            weekStartsOnMonday: settings.weekStart == .monday,
            temperatureUnit: settings.temperatureUnit,
            bottomCardMode: settings.bottomCardMode,
            theatreEnabled: settings.theatreEnabled,
            hasMail: LetterBox.shared.arrivals(on: .today()) > 0
        )
    }
}

extension Notification.Name {
    static let kairosSettingsDidChange = Notification.Name("kairosSettingsDidChange")
}

enum WeatherMode: String, CaseIterable {
    case automatic
    case manual
    case hidden

    var title: String {
        switch self {
        case .automatic: return "自动定位"
        case .manual: return "手动选城"
        case .hidden: return "隐藏天气"
        }
    }
}

final class SettingsStore {
    static let shared = SettingsStore()
    private let defaults: UserDefaults
    private var batchingChanges = false
    private var hasChanges = false

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var size: CalendarSize {
        get { CalendarSize(rawValue: defaults.string(forKey: "size") ?? "") ?? .medium }
        set { set(newValue.rawValue, forKey: "size") }
    }

    var mode: WindowMode {
        get { WindowMode(rawValue: defaults.string(forKey: "mode") ?? "") ?? .desktop }
        set { set(newValue.rawValue, forKey: "mode") }
    }

    var locked: Bool {
        get { defaults.bool(forKey: "locked") }
        set { set(newValue, forKey: "locked") }
    }

    var appearance: AppearancePreference {
        get { AppearancePreference(rawValue: defaults.string(forKey: "appearance") ?? "") ?? .system }
        set { set(newValue.rawValue, forKey: "appearance") }
    }

    var festivalEnabled: Bool {
        get {
            if defaults.object(forKey: "festivalEnabled") == nil { return true }
            return defaults.bool(forKey: "festivalEnabled")
        }
        set { set(newValue, forKey: "festivalEnabled") }
    }

    var weekStart: WeekStart {
        get { WeekStart(rawValue: defaults.string(forKey: "weekStart") ?? "") ?? .monday }
        set { set(newValue.rawValue, forKey: "weekStart") }
    }

    var refreshInterval: RefreshInterval {
        get { RefreshInterval(rawValue: defaults.string(forKey: "refreshInterval") ?? "") ?? .hourly }
        set { set(newValue.rawValue, forKey: "refreshInterval") }
    }

    var launchAtLogin: Bool {
        get { defaults.bool(forKey: "launchAtLogin") }
        set { set(newValue, forKey: "launchAtLogin") }
    }

    var temperatureUnit: TemperatureUnit {
        get { TemperatureUnit(rawValue: defaults.string(forKey: "temperatureUnit") ?? "") ?? .celsius }
        set { set(newValue.rawValue, forKey: "temperatureUnit") }
    }

    var theatreEnabled: Bool {
        get { (defaults.object(forKey: "theatreEnabled") as? Bool) ?? true }
        set { set(newValue, forKey: "theatreEnabled") }
    }

    var bottomCardMode: BottomCardMode {
        get { BottomCardMode(rawValue: defaults.string(forKey: "bottomCardMode") ?? "") ?? .dailyTodo }
        set { set(newValue.rawValue, forKey: "bottomCardMode") }
    }

    var statusBarStyle: StatusBarDisplayStyle {
        get { StatusBarDisplayStyle(rawValue: defaults.string(forKey: "statusBarStyle") ?? "") ?? .dynamicCalendarIcon }
        set { set(newValue.rawValue, forKey: "statusBarStyle") }
    }

    var weatherMode: WeatherMode? {
        get {
            if let raw = defaults.string(forKey: "weatherMode"), let mode = WeatherMode(rawValue: raw) { return mode }
            return weatherLocation == nil ? nil : .manual
        }
        set {
            if let newValue { set(newValue.rawValue, forKey: "weatherMode") }
        }
    }

    var weatherLocation: WeatherLocation? {
        get {
            guard let data = defaults.data(forKey: "weatherLocation") else { return nil }
            return try? JSONDecoder().decode(WeatherLocation.self, from: data)
        }
        set {
            if let newValue, let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: "weatherLocation")
            } else {
                defaults.removeObject(forKey: "weatherLocation")
            }
            notify()
        }
    }

    var usesCompactPlacement: Bool { defaults.bool(forKey: "compactPlacement") }

    var placement: SavedPlacement? {
        get {
            guard defaults.object(forKey: "originX") != nil else { return nil }
            return SavedPlacement(
                displayID: UInt32(defaults.integer(forKey: "displayID")),
                originX: CGFloat(defaults.double(forKey: "originX")),
                originY: CGFloat(defaults.double(forKey: "originY"))
            )
        }
        set {
            guard let newValue else {
                defaults.removeObject(forKey: "originX")
                return
            }
            defaults.set(true, forKey: "compactPlacement")
            defaults.set(Int(newValue.displayID), forKey: "displayID")
            defaults.set(Double(newValue.originX), forKey: "originX")
            defaults.set(Double(newValue.originY), forKey: "originY")
        }
    }

    func calibration(for displayID: UInt32) -> DisplayCalibration? {
        let map = defaults.dictionary(forKey: "calibrations") as? [String: Double] ?? [:]
        guard let value = map[String(displayID)], value > 0 else { return nil }
        return DisplayCalibration(pointsPerMillimeter: CGFloat(value))
    }

    func setCalibration(_ calibration: DisplayCalibration?, for displayID: UInt32) {
        var map = defaults.dictionary(forKey: "calibrations") as? [String: Double] ?? [:]
        if let calibration, calibration.pointsPerMillimeter > 0 {
            map[String(displayID)] = Double(calibration.pointsPerMillimeter)
        } else {
            map.removeValue(forKey: String(displayID))
        }
        defaults.set(map, forKey: "calibrations")
        notify()
    }

    func updatePreferences(_ update: () -> Void) {
        batchingChanges = true
        update()
        batchingChanges = false
        if hasChanges {
            hasChanges = false
            notify()
        }
    }

    private func set(_ value: Any, forKey key: String) {
        if let old = defaults.object(forKey: key) as? NSObject, old == value as? NSObject { return }
        defaults.set(value, forKey: key)
        notify()
    }

    private func notify() {
        if batchingChanges {
            hasChanges = true
            return
        }
        NotificationCenter.default.post(name: .kairosSettingsDidChange, object: self)
    }
}

enum CalendarLayout {
    static let baseScene = NSSize(width: DesignMetrics.sceneWidth, height: DesignMetrics.sceneHeight)
    static let a6WidthMM: CGFloat = 105
    static let a6HeightMM: CGFloat = 148

    static func mediumSceneSize(calibration: DisplayCalibration?) -> NSSize {
        guard let calibration else { return baseScene }
        let paperWidth = a6WidthMM * calibration.pointsPerMillimeter
        let scale = paperWidth / DesignMetrics.paperWidth
        return NSSize(width: baseScene.width * scale, height: baseScene.height * scale)
    }

    static func windowSize(for size: CalendarSize, on screen: NSScreen?, calibration: DisplayCalibration? = nil) -> NSSize {
        let visible = screen?.visibleFrame.size ?? NSSize(width: 1280, height: 800)
        let medium = mediumSceneSize(calibration: calibration)
        // A 200 pt detail card needs room for the paper margins at every size.
        let minimumWidth: CGFloat = 224
        var scale = min(max(size.scale, minimumWidth / medium.width), (visible.height * 0.80) / medium.height)
        scale = min(scale, (visible.width * 0.92) / medium.width)
        return NSSize(width: (medium.width * scale).rounded(), height: (medium.height * scale).rounded())
    }

    static func appliedScale(for size: CalendarSize, on screen: NSScreen?, calibration: DisplayCalibration? = nil) -> (requested: CGFloat, actual: CGFloat, constrained: Bool) {
        let medium = mediumSceneSize(calibration: calibration)
        let window = windowSize(for: size, on: screen, calibration: calibration)
        let requested = size.scale
        let actual = window.width / medium.width
        return (requested, actual, abs(window.width - medium.width * requested) > 0.5)
    }

    static func paperWidthPoints(windowWidth: CGFloat) -> CGFloat {
        windowWidth * (DesignMetrics.paperWidth / DesignMetrics.sceneWidth)
    }

    static func estimatedPointsPerMillimeter(screen: NSScreen) -> CGFloat? {
        guard let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber else { return nil }
        let millimeters = CGDisplayScreenSize(display.uint32Value)
        guard millimeters.width > 1, screen.frame.width > 1 else { return nil }
        return screen.frame.width / millimeters.width
    }

    static func defaultOrigin(for windowSize: NSSize, on screen: NSScreen) -> NSPoint {
        let visible = screen.visibleFrame
        return clampedOrigin(NSPoint(x: visible.maxX - windowSize.width, y: visible.maxY - windowSize.height),
                             size: windowSize, within: visible)
    }

    static func clampedOrigin(_ origin: NSPoint, size: NSSize, on screen: NSScreen) -> NSPoint {
        clampedOrigin(origin, size: size, within: screen.visibleFrame)
    }

    static func clampedOrigin(_ origin: NSPoint, size: NSSize, within visible: NSRect) -> NSPoint {
        let x = min(max(origin.x, visible.minX), max(visible.minX, visible.maxX - size.width))
        let y = min(max(origin.y, visible.minY), max(visible.minY, visible.maxY - size.height))
        return NSPoint(x: x, y: y)
    }
}
