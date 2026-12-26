import AppKit

enum WindowMode: String {
    case desktop
    case window
}

final class CalendarPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
}

final class DesktopWindowController: NSWindowController, NSWindowDelegate {
    let store: CalendarStore
    let scene: CalendarSceneView
    var mode: WindowMode
    var locked: Bool
    var size: CalendarSize
    private let settings: SettingsStore
    private var hitTimer: Timer?
    private var applyingFrame = false

    init(store: CalendarStore = CalendarStore(), settings: SettingsStore = .shared) {
        self.store = store
        self.settings = settings
        self.mode = ProcessInfo.processInfo.arguments.contains("--window") ? .window : settings.mode
        self.locked = settings.locked
        self.size = settings.size
        scene = CalendarSceneView(store: store)
        let screen = NSScreen.main
        let windowSize = CalendarLayout.windowSize(for: size, on: screen, calibration: settings.calibration(for: screen.map(Self.displayID) ?? 0))
        let panel = CalendarPanel(
            contentRect: NSRect(origin: .zero, size: windowSize),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.acceptsMouseMovedEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary]
        panel.contentView = scene
        super.init(window: panel)
        panel.delegate = self
        scene.lockedPosition = locked
        scene.onMoveWindow = { [weak self] pointer, offset in
            guard let self, !self.locked, let window = self.window else { return }
            let candidate = NSPoint(x: pointer.x - offset.x, y: pointer.y - offset.y)
            let screen = NSScreen.screens.first { $0.frame.contains(pointer) } ?? window.screen
            let origin = screen.map { CalendarLayout.clampedOrigin(candidate, size: window.frame.size, on: $0) } ?? candidate
            window.setFrameOrigin(origin)
        }
        applyMode()
        restoreOrPlace()
        startHitTesting()
        NotificationCenter.default.addObserver(self, selector: #selector(screenChanged), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .kairosSettingsDidChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func applyMode() {
        guard let window else { return }
        switch mode {
        case .desktop:
            window.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
        case .window:
            window.level = .normal
        }
        settings.mode = mode
    }

    func toggleMode() {
        mode = mode == .desktop ? .window : .desktop
        applyMode()
    }

    func toggleLock() {
        scene.movingCalendar = false
        locked.toggle()
        settings.locked = locked
        scene.lockedPosition = locked
    }

    func setSize(_ size: CalendarSize) {
        settings.size = size
    }

    var currentDisplayID: UInt32 {
        screenID(window?.screen ?? NSScreen.main ?? NSScreen.screens[0])
    }

    var currentPaperWidthPoints: CGFloat {
        CalendarLayout.paperWidthPoints(windowWidth: window?.frame.width ?? 0)
    }

    func calibrateCurrentDisplay(measuredWidthMM: CGFloat) -> Bool {
        guard measuredWidthMM > 20, currentPaperWidthPoints > 1 else { return false }
        settings.setCalibration(
            DisplayCalibration(pointsPerMillimeter: currentPaperWidthPoints / measuredWidthMM),
            for: currentDisplayID
        )
        applySize(keepingOrigin: true)
        return true
    }

    func clearCurrentCalibration() {
        settings.setCalibration(nil, for: currentDisplayID)
        applySize(keepingOrigin: true)
    }

    func scaleSummary() -> String {
        let screen = window?.screen ?? NSScreen.main
        let calibration = settings.calibration(for: currentDisplayID)
        let scale = CalendarLayout.appliedScale(for: size, on: screen, calibration: calibration)
        let percent = Int((scale.actual * 100).rounded())
        if calibration == nil {
            if scale.constrained {
                return "未校准，已按屏幕空间缩放至 \(percent)%。"
            }
            return "未校准。用直尺测量当前纸宽，即可按实际尺寸显示。"
        }
        if scale.constrained, scale.actual > scale.requested {
            return "已校准。当前按最小可操作尺寸显示，请核对实测纸宽。"
        }
        if scale.constrained {
            return "已校准。当前受屏幕限制，缩放 \(percent)%。"
        }
        return "已校准。中号纸宽按 105 mm 显示。"
    }

    func hideCalendar() {
        scene.interruptTurn()
        scene.refreshStatic()
        window?.orderOut(nil)
    }

    func showCalendar() {
        applyMode()
        window?.orderFrontRegardless()
        updateClickThrough()
    }

    func windowDidMove(_ notification: Notification) {
        savePlacement()
    }

    func windowDidChangeScreen(_ notification: Notification) {
        guard !applyingFrame else { return }
        applySize(keepingOrigin: true)
        scene.refreshStatic()
    }

    func windowDidResize(_ notification: Notification) {
        scene.fitToWindow()
    }

    @objc private func screenChanged() {
        let previousFrame = window?.frame
        restoreOrPlace()
        guard window?.frame != previousFrame else { return }
        scene.refreshStatic()
    }

    @objc private func settingsChanged() {
        if size != settings.size {
            size = settings.size
            applySize(keepingOrigin: true)
        }
    }

    private func applySize(keepingOrigin: Bool) {
        guard let window else { return }
        let screen = window.screen ?? NSScreen.main
        let calibration = settings.calibration(for: screen.map(screenID) ?? 0)
        let newSize = CalendarLayout.windowSize(for: size, on: screen, calibration: calibration)
        var frame = window.frame
        let topLeftAnchor = NSPoint(x: frame.minX, y: frame.maxY - newSize.height)
        let origin = keepingOrigin ? topLeftAnchor : (screen.map { CalendarLayout.defaultOrigin(for: newSize, on: $0) } ?? frame.origin)
        frame.size = newSize
        frame.origin = screen.map { CalendarLayout.clampedOrigin(origin, size: newSize, on: $0) } ?? origin
        applyingFrame = true
        window.setFrame(frame, display: true)
        applyingFrame = false
        scene.fitToWindow()
        savePlacement()
    }

    private func restoreOrPlace() {
        guard let window else { return }
        let screens = NSScreen.screens
        let target = screens.first(where: { screenID($0) == settings.placement?.displayID }) ?? NSScreen.main ?? screens.first
        guard let target else { return }
        let windowSize = CalendarLayout.windowSize(for: size, on: target, calibration: settings.calibration(for: screenID(target)))
        let origin: NSPoint
        if let saved = settings.placement {
            var candidate = NSPoint(x: saved.originX, y: saved.originY)
            if !settings.usesCompactPlacement {
                let medium = CalendarLayout.mediumSceneSize(calibration: settings.calibration(for: screenID(target)))
                let nominal = medium.width / DesignMetrics.sceneWidth
                let visible = target.visibleFrame
                let oldScale = min(nominal * size.scale, visible.height * 0.8 / 748, visible.width * 0.92 / 680)
                candidate.x += 162 * oldScale
                candidate.y += (748 - 180) * oldScale - (windowSize.height - DesignMetrics.paperOriginY * windowSize.height / DesignMetrics.sceneHeight)
            }
            origin = CalendarLayout.clampedOrigin(candidate, size: windowSize, on: target)
        } else {
            origin = CalendarLayout.defaultOrigin(for: windowSize, on: target)
        }
        let frame = NSRect(origin: origin, size: windowSize)
        if window.frame != frame {
            applyingFrame = true
            window.setFrame(frame, display: true)
            applyingFrame = false
            scene.fitToWindow()
        }
        savePlacement()
    }

    private func savePlacement() {
        guard !applyingFrame, let window, let screen = window.screen ?? NSScreen.main else { return }
        settings.placement = SavedPlacement(displayID: screenID(screen), originX: window.frame.origin.x, originY: window.frame.origin.y)
    }

    private func screenID(_ screen: NSScreen) -> UInt32 {
        Self.displayID(screen)
    }

    private static func displayID(_ screen: NSScreen) -> UInt32 {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value ?? 0
    }

    private func startHitTesting() {
        hitTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
            self?.updateClickThrough()
        }
        hitTimer?.tolerance = 0.006
        if let hitTimer {
            RunLoop.main.add(hitTimer, forMode: .common)
        }
    }

    private func updateClickThrough() {
        guard let window, window.isVisible else { return }
        if scene.isHandlingPointerDrag {
            window.ignoresMouseEvents = false
            return
        }
        let mouse = NSEvent.mouseLocation
        guard window.frame.contains(mouse) else {
            if window.ignoresMouseEvents { window.ignoresMouseEvents = false }
            return
        }
        let local = scene.convert(window.convertPoint(fromScreen: mouse), from: nil)
        window.ignoresMouseEvents = !scene.containsInteractivePoint(local)
    }
}
