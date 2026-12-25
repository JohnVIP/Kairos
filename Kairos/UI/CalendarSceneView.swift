import AppKit

final class CalendarSceneView: NSView, GestureAdapterDelegate {
    let store: CalendarStore
    let engine: PageTurnEngine
    private let gestures = GestureAdapter()
    private var lastLook: PaperLook?
    private var settleTimeout: DispatchWorkItem?
    private var sceneImage: NSImage?
    private let flipView = PaperFlipView()
    private let detail = DetailPanel()
    private var dragStart: CGPoint?
    private var windowDragOffset: CGPoint?
    private var dragging = false
    private var dragMoved = false
    var scaleFactor: CGFloat = 2
    var onTurnIdle: (() -> Void)?
    var onDayChange: ((CivilDate) -> Void)?
    var lockedPosition = false
    var movingCalendar = false
    var onMoveWindow: ((NSPoint, NSPoint) -> Void)?

    init(store: CalendarStore) {
        self.store = store
        self.engine = PageTurnEngine(day: store.viewingDay)
        super.init(frame: NSRect(x: 0, y: 0, width: DesignMetrics.sceneWidth, height: DesignMetrics.sceneHeight))
        autoresizingMask = [.width, .height]
        wantsLayer = true
        gestures.delegate = self
        flipView.frame = bounds
        flipView.autoresizingMask = [.width, .height]
        addSubview(flipView)
        detail.frame = bounds
        detail.autoresizingMask = [.width, .height]
        detail.translatesAutoresizingMaskIntoConstraints = true
        detail.onClose = { [weak self] in self?.window?.makeFirstResponder(self) }
        addSubview(detail)
        refreshStatic()
        prewarm()
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        updateAccessibility()
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .kairosSettingsDidChange, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(settingsChanged), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if !detail.isHidden { return super.hitTest(point) }
        return containsInteractivePoint(local) ? self : nil
    }

    var isHandlingPointerDrag: Bool { dragging }
    var isDetailOpen: Bool { !detail.isHidden }

    func containsInteractivePoint(_ point: CGPoint) -> Bool {
        let paper = paperRect
        if isDetailOpen { return paper.contains(point) || detail.containsCard(point) }
        let scale = paper.width / DesignMetrics.paperWidth
        let shape = CGPath(roundedRect: paper, cornerWidth: DesignMetrics.paperCorner * scale,
                           cornerHeight: DesignMetrics.paperCorner * scale, transform: nil)
        if shape.contains(point) { return true }
        return DesignMetrics.ringCenters.contains { center in
            CGRect(x: paper.minX + (center - 11) * scale, y: paper.minY - 29 * scale,
                   width: 22 * scale, height: 39 * scale).contains(point)
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        window?.makeFirstResponder(self)
        scaleFactor = window?.backingScaleFactor ?? 2
        fitToWindow()
        refreshStatic()
    }

    override func viewDidChangeBackingProperties() {
        super.viewDidChangeBackingProperties()
        scaleFactor = window?.backingScaleFactor ?? 2
        refreshStatic()
        schedulePrewarm()
    }

    override func viewDidChangeEffectiveAppearance() {
        super.viewDidChangeEffectiveAppearance()
        refreshStatic()
        schedulePrewarm()
    }

    @objc private func settingsChanged() {
        if reduceMotion, engine.phase == .settlingCommit || engine.phase == .settlingCancel { completeSettle() }
        guard currentLook != lastLook else { return }
        refreshStatic()
        schedulePrewarm()
    }

    private var systemDark: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private var currentLook: PaperLook {
        PaperLook.current(systemDark: systemDark)
    }

    private var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    override func layout() {
        super.layout()
        flipView.frame = bounds
        detail.frame = bounds
    }

    override func draw(_ dirtyRect: NSRect) {
        sceneImage?.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    func fitToWindow() {
        guard let window else { return }
        let size = window.contentLayoutRect.size
        if frame.size != size {
            frame = NSRect(origin: .zero, size: size)
        }
        needsDisplay = true
    }

    func refreshStatic() {
        guard engine.isIdle else { return }
        store.reconcileToday()
        engine.syncDay(store.viewingDay)
        let look = currentLook
        lastLook = look
        sceneImage = PaperPainter.scene(day: store.viewingDay, today: store.today, look: look, scale: scaleFactor)
        needsDisplay = true
        updateAccessibility()
    }

    private func updateAccessibility() {
        let copy = NewsRepository.shared.card(for: store.viewingDay, today: store.today)
        let weekday = ["日", "一", "二", "三", "四", "五", "六"][store.viewingDay.weekday() - 1]
        let lunar = LunarCalendar.lunarDate(for: store.viewingDay)
        var weatherSummary = ""
        if case .available(let weather, let location, let isLive, _) = WeatherRepository.shared.state(for: store.viewingDay, today: store.today) {
            let unit = currentLook.temperatureUnit
            let temp = unit.formatted(isLive ? (weather.currentTempC ?? weather.tempMaxC) : weather.tempMaxC, includeUnitLetter: true)
            weatherSummary = "。\(location.displayName)天气 \(weather.condition.label) \(temp)"
        }
        setAccessibilityLabel("\(store.viewingDay.year)年\(store.viewingDay.month)月\(store.viewingDay.day)日 星期\(weekday)，\(lunar.fullDescription)\(weatherSummary)。\(copy.title)")
        setAccessibilityHelp("拖动纸页或使用方向键翻页，拖动线圈移动台历，双击日期回到今天")
        setAccessibilityCustomActions([
            NSAccessibilityCustomAction(name: "上一日", handler: { [weak self] in
                self?.turn(.previous)
                return true
            }),
            NSAccessibilityCustomAction(name: "下一日", handler: { [weak self] in
                self?.turn(.next)
                return true
            }),
            NSAccessibilityCustomAction(name: "回到今天", handler: { [weak self] in
                self?.goToday()
                return true
            }),
            NSAccessibilityCustomAction(name: "查看农历与天气", handler: { [weak self] in
                guard let self else { return false }
                self.detail.showAlmanacAndWeather(day: self.store.viewingDay, today: self.store.today, look: self.currentLook)
                return true
            }),
            NSAccessibilityCustomAction(name: "查看事件", handler: { [weak self] in
                guard let self else { return false }
                self.detail.show(day: self.store.viewingDay, today: self.store.today, look: self.currentLook)
                return true
            })
        ])
    }

    func goToday() {
        store.reconcileToday()
        jump(to: store.today)
    }

    func interruptTurn() {
        gestures.reset()
        dragging = false
        dragStart = nil
        windowDragOffset = nil
        movingCalendar = false
        settleTimeout?.cancel()
        settleTimeout = nil
        engine.interrupt()
        flipView.hideFlip()
        detail.dismiss()
    }

    func jump(to day: CivilDate) {
        interruptTurn()
        store.show(day)
        engine.jump(to: day)
        refreshStatic()
        onDayChange?(day)
    }

    func turn(_ direction: TurnDirection) {
        detail.dismiss()
        if reduceMotion, engine.isIdle {
            jump(to: store.viewingDay.adding(days: direction.rawValue))
            return
        }
        if engine.isIdle {
            beginProgrammatic(direction)
        } else {
            _ = engine.enqueue(direction)
        }
    }

    override func scrollWheel(with event: NSEvent) {
        guard detail.isHidden, !dragging else { return }
        gestures.engineIdle = engine.isIdle
        gestures.travel = 250 * (paperRect.width / DesignMetrics.paperWidth)
        gestures.handleScroll(event)
    }

    override func mouseDown(with event: NSEvent) {
        guard detail.isHidden else { return }
        gestures.cancelActive()
        let point = convert(event.locationInWindow, from: nil)
        dragStart = point
        if movingCalendar || !paperRect.contains(point) {
            windowDragOffset = event.locationInWindow
        } else {
            windowDragOffset = nil
        }
        dragging = true
        dragMoved = false
        if event.clickCount == 2, paperRect.contains(point), (0.29...0.60).contains((point.y - paperRect.minY) / paperRect.height) {
            goToday()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragging, let start = dragStart, detail.isHidden else { return }
        let point = convert(event.locationInWindow, from: nil)
        let dx = point.x - start.x
        let dy = point.y - start.y
        if hypot(dx, dy) > 8 { dragMoved = true }
        if let offset = windowDragOffset {
            if !lockedPosition, dragMoved, let window {
                onMoveWindow?(window.convertPoint(toScreen: event.locationInWindow), offset)
            }
        } else {
            gestures.engineIdle = engine.isIdle
            gestures.travel = 220 * (paperRect.height / DesignMetrics.paperHeight)
            gestures.handleDragChanged(deltaX: dx, deltaY: dy)
        }
    }

    override func mouseUp(with event: NSEvent) {
        defer {
            dragging = false
            dragStart = nil
            windowDragOffset = nil
            movingCalendar = false
        }
        guard dragging, detail.isHidden else { return }
        let point = convert(event.locationInWindow, from: nil)
        if !movingCalendar, !dragMoved, let dragStart, engine.isIdle {
            if cardRect.contains(dragStart), cardRect.contains(point) {
                detail.show(day: store.viewingDay, today: store.today, look: currentLook)
                return
            }
            if almanacWeatherRect.contains(dragStart), almanacWeatherRect.contains(point) {
                detail.showAlmanacAndWeather(day: store.viewingDay, today: store.today, look: currentLook)
                return
            }
        }
        if windowDragOffset != nil { return }
        if dragMoved {
            gestures.handleDragEnded()
        } else {
            gestures.cancelActive()
        }
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            if !detail.isHidden {
                detail.dismiss()
            } else {
                dragging = false
                dragStart = nil
                movingCalendar = false
                engine.cancelPending()
                gestures.cancelActive()
            }
            return
        }
        guard detail.isHidden else { return }
        switch event.keyCode {
        case 123, 125: turn(.previous)
        case 124, 126: turn(.next)
        case 115: goToday()
        default: super.keyDown(with: event)
        }
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        (NSApp.delegate as? AppDelegate)?.makeContextMenu()
    }

    func gestureAdapterDidBegin(_ adapter: GestureAdapter, gestureID: UUID, direction: TurnDirection) {
        guard engine.isIdle, engine.begin(gestureID: gestureID, direction: direction) else { return }
        if !reduceMotion { showFlip() }
    }

    func gestureAdapterDidUpdate(_ adapter: GestureAdapter, progress: Double) {
        guard engine.phase == .tracking else { return }
        engine.update(progress: progress)
        if !reduceMotion { flipView.track(CGFloat(progress)) }
    }

    func gestureAdapterDidEnd(_ adapter: GestureAdapter, gestureID: UUID, commit: Bool) {
        guard engine.end(gestureID: gestureID, commit: commit) != nil else { return }
        settleCurrent()
    }

    func gestureAdapterDidEnqueue(_ adapter: GestureAdapter, direction: TurnDirection) {
        turn(direction)
    }

    private var paperRect: CGRect {
        let sx = bounds.width / DesignMetrics.sceneWidth
        let sy = bounds.height / DesignMetrics.sceneHeight
        return CGRect(
            x: DesignMetrics.paperOriginX * sx,
            y: DesignMetrics.paperOriginY * sy,
            width: DesignMetrics.paperWidth * sx,
            height: DesignMetrics.paperHeight * sy
        )
    }

    private var almanacWeatherRect: CGRect {
        let paper = paperRect
        return CGRect(x: paper.minX + 18 * paper.width / DesignMetrics.paperWidth,
                      y: paper.minY + 294 * paper.height / DesignMetrics.paperHeight,
                      width: paper.width - 36 * paper.width / DesignMetrics.paperWidth,
                      height: 64 * paper.height / DesignMetrics.paperHeight)
    }

    private var cardRect: CGRect {
        let paper = paperRect
        return CGRect(x: paper.minX + 18 * paper.width / DesignMetrics.paperWidth,
                      y: paper.minY + 370 * paper.height / DesignMetrics.paperHeight,
                      width: paper.width - 36 * paper.width / DesignMetrics.paperWidth,
                      height: 86 * paper.height / DesignMetrics.paperHeight)
    }

    private func beginProgrammatic(_ direction: TurnDirection) {
        let id = UUID()
        _ = engine.begin(gestureID: id, direction: direction)
        if !reduceMotion { showFlip() }
        _ = engine.end(gestureID: id, commit: true)
        settleCurrent()
    }

    private func showFlip() {
        let look = currentLook
        let frontDay = engine.direction == .next ? engine.fromDay : engine.toDay
        let baseDay = engine.direction == .next ? engine.toDay : engine.fromDay
        let front = PaperPainter.pageTexture(day: frontDay, today: store.today, look: look, scale: scaleFactor, punchHoles: true)
        let bias = dragStart.map { max(-1, min(1, ($0.x - paperRect.midX) / (paperRect.width * 0.4))) } ?? 0.78
        let theme = PaperTheme.resolve(day: frontDay, dark: look.dark, festivalEnabled: look.festivalEnabled)
        guard flipView.prepare(front: front, kind: theme.kind, rings: PaperPainter.ringFront(scale: scaleFactor), bias: bias) else { return }
        sceneImage = PaperPainter.scene(day: baseDay, today: store.today, look: look,
                                       scale: scaleFactor, overlayRings: false)
        needsDisplay = true
        flipView.progress = CGFloat(engine.progress)
    }

    private func settleCurrent() {
        let target: CGFloat
        if engine.phase == .settlingCommit {
            target = engine.direction == .next ? 1 : 0
        } else {
            target = engine.direction == .next ? 0 : 1
        }
        if reduceMotion || flipView.isHidden {
            completeSettle()
            return
        }
        let distance = abs(target - flipView.progress)
        let duration = PageMotion.duration(distance: distance, cancelling: engine.phase == .settlingCancel,
                                           pending: engine.pending.count)
        guard let turnID = engine.activeGestureID else { return }
        flipView.settle(to: target, duration: duration) { [weak self] in
            guard let self, self.engine.activeGestureID == turnID else { return }
            self.completeSettle()
        }
        settleTimeout?.cancel()
        let timeout = DispatchWorkItem { [weak self] in
            guard let self, self.engine.activeGestureID == turnID, self.engine.phase == .settlingCommit || self.engine.phase == .settlingCancel else { return }
            self.completeSettle()
        }
        settleTimeout = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + duration + 0.35, execute: timeout)
    }

    private func completeSettle() {
        guard engine.phase == .settlingCommit || engine.phase == .settlingCancel else { return }
        settleTimeout?.cancel()
        settleTimeout = nil
        let committed = engine.phase == .settlingCommit
        engine.finishSettle()
        if committed {
            store.show(engine.viewingDay)
            onDayChange?(store.viewingDay)
        }
        flipView.hideFlip()
        if let next = engine.dequeue() {
            beginProgrammatic(next)
        } else {
            refreshStatic()
            schedulePrewarm()
            onTurnIdle?()
        }
    }

    private var prewarmGeneration = 0

    private func schedulePrewarm() {
        prewarmGeneration += 1
        let generation = prewarmGeneration
        for (index, offset) in [-1, 0, 1].enumerated() {
            DispatchQueue.main.asyncAfter(deadline: .now() + Double(index + 1) * 0.02) { [weak self] in
                guard let self, self.prewarmGeneration == generation, self.engine.isIdle else { return }
                self.prewarm(offsets: [offset])
            }
        }
    }

    private func prewarm(offsets: [Int] = [-1, 0, 1]) {
        let look = currentLook
        for offset in offsets {
            let day = store.viewingDay.adding(days: offset)
            _ = PaperPainter.scene(day: day, today: store.today, look: look, scale: scaleFactor, overlayRings: false)
            _ = PaperPainter.pageTexture(day: day, today: store.today, look: look, scale: scaleFactor, punchHoles: true)
        }
    }
}
