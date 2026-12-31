import AppKit

final class CalendarSceneView: NSView, GestureAdapterDelegate {
    enum FocusTarget: Equatable {
        case monthButton
        case playButton
        case todayButton
        case almanacWeather
        case aiCard
    }

    enum HoverTarget: Equatable {
        case monthButton
        case playButton
        case todayButton
        case almanacWeather
        case aiCard
        case replayButton
        case binding
    }

    let store: CalendarStore
    let engine: PageTurnEngine
    private let gestures = GestureAdapter()
    private var lastLook: PaperLook?
    private var replayTimer: Timer?
    private var replayFrames = [PaperTheatre]()
    private var replayLink: CADisplayLink?
    private var replayStart: CFTimeInterval = 0
    private var timeline: StoryTimeline?
    var isReplaying: Bool { timeline != nil }
    private var settleTimeout: DispatchWorkItem?
    private var sceneImage: NSImage?
    private let flipView = PaperFlipView()
    private let festivalCelebration = FestivalCelebrationView()
    private let detail = DetailPanel()
    private let monthPicker = MonthPickerPanel()
    private let todoPanel = TodoPanel()
    private let prints = SeasonPrintPanel()
    private var hoverTrackingArea: NSTrackingArea?
    private(set) var focusTarget: FocusTarget? {
        didSet {
            if focusTarget != oldValue { needsDisplay = true }
        }
    }
    private(set) var hoverTarget: HoverTarget? {
        didSet {
            if hoverTarget != oldValue {
                updateHoverToolTip()
                needsDisplay = true
            }
        }
    }
    private var overlayReturnFocus: FocusTarget?
    private var accessiblePlay: CalendarActionElement?
    private var accessibleMonthButton: CalendarActionElement?
    private var accessibleTodayButton: CalendarActionElement?
    private var accessibleWeather: CalendarActionElement?
    private var accessibleAICard: CalendarActionElement?
    private var dragStart: CGPoint?
    private var windowDragOffset: CGPoint?
    private var dragging = false
    private var dragMoved = false
    var scaleFactor: CGFloat = 2
    var onTurnIdle: (() -> Void)?
    var onDayChange: ((CivilDate) -> Void)?
    var lockedPosition = false {
        didSet { window?.invalidateCursorRects(for: self) }
    }
    var movingCalendar = false {
        didSet {
            if movingCalendar { hoverTarget = nil }
            window?.invalidateCursorRects(for: self)
        }
    }
    var onMoveWindow: ((NSPoint, NSPoint) -> Void)?

    var flipFrameMetrics: FlipFrameMetrics { flipView.frameMetrics }
    var isFlipViewHidden: Bool { flipView.isHidden }
    var isFestivalAnimationPlaying: Bool { festivalCelebration.isPlaying }
    var activeFestivalAnimation: FestivalAnimationKind? { festivalCelebration.activeKind }
    var isDetailOpen: Bool { !detail.isHidden }
    var isMonthPickerOpen: Bool { !monthPicker.isHidden }
    var isTodoPanelOpen: Bool { !todoPanel.isHidden }
    var isPrintsOpen: Bool { !prints.isHidden }
    var isOverlayOpen: Bool { isPrintsOpen || !detail.isHidden || !monthPicker.isHidden || !todoPanel.isHidden }

    override func resetCursorRects() {
        super.resetCursorRects()
        guard !isOverlayOpen else { return }
        if movingCalendar {
            addCursorRect(paperRect, cursor: .openHand)
            return
        }
        if currentLook.theatreEnabled {
            addCursorRect(paperFrame(for: PaperRegions.replayButton), cursor: .pointingHand)
        }
        addCursorRect(paperFrame(for: PaperRegions.playButton), cursor: .pointingHand)
        addCursorRect(paperFrame(for: PaperRegions.monthButton), cursor: .pointingHand)
        if store.viewingDay != store.today {
            addCursorRect(paperFrame(for: PaperRegions.todayButton), cursor: .pointingHand)
        }
        addCursorRect(almanacWeatherRect, cursor: .pointingHand)
        addCursorRect(cardRect, cursor: .pointingHand)
        if !lockedPosition {
            for rect in bindingRingRects {
                addCursorRect(rect, cursor: .openHand)
            }
        }
    }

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

        festivalCelebration.frame = bounds
        festivalCelebration.autoresizingMask = [.width, .height]
        addSubview(festivalCelebration)

        detail.frame = bounds
        detail.autoresizingMask = [.width, .height]
        detail.translatesAutoresizingMaskIntoConstraints = true
        detail.onClose = { [weak self] in
            self?.restoreFocusAfterOverlayClose()
        }
        addSubview(detail)

        monthPicker.frame = bounds
        monthPicker.autoresizingMask = [.width, .height]
        monthPicker.translatesAutoresizingMaskIntoConstraints = true
        monthPicker.onSelectDay = { [weak self] day in
            guard let self else { return }
            let restore = self.focusTarget
            if day != self.store.viewingDay {
                self.jump(to: day)
            }
            if let restore {
                self.focusTarget = restore
                if let element = self.accessibilityElement(for: restore) {
                    NSAccessibility.post(element: element, notification: .focusedUIElementChanged)
                }
            }
        }
        monthPicker.onOpenGoToDate = {
            (NSApp.delegate as? AppDelegate)?.goToDate()
        }
        monthPicker.onClose = { [weak self] in
            self?.restoreFocusAfterOverlayClose()
        }
        addSubview(monthPicker)

        todoPanel.frame = bounds
        todoPanel.autoresizingMask = [.width, .height]
        todoPanel.translatesAutoresizingMaskIntoConstraints = true
        todoPanel.onClose = { [weak self] in
            self?.restoreFocusAfterOverlayClose()
        }
        addSubview(todoPanel)

        prints.frame = bounds
        prints.onClose = { [weak self] in self?.restoreFocusAfterOverlayClose() }
        detail.onOpenPrints = { [weak self] in self?.openPrints() }
        detail.onSelectDay = { [weak self] day in
            guard let self, day != self.store.viewingDay else { return }
            self.store.show(day)
            self.engine.jump(to: day)
            self.refreshStatic()
            self.onDayChange?(day)
        }
        addSubview(prints)

        refreshStatic()
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .kairosSettingsDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(todosChanged), name: .kairosTodosDidChange, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(settingsChanged), name: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    private func restoreFocusAfterOverlayClose() {
        window?.makeFirstResponder(self)
        window?.invalidateCursorRects(for: self)
        let restore = overlayReturnFocus
        overlayReturnFocus = nil
        focusTarget = restore
        if let restore, let element = accessibilityElement(for: restore) {
            NSAccessibility.post(element: element, notification: .focusedUIElementChanged)
        } else {
            NSAccessibility.post(element: self, notification: .focusedUIElementChanged)
        }
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let hoverTrackingArea {
            removeTrackingArea(hoverTrackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        hoverTrackingArea = area
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        let local = convert(point, from: superview)
        if isOverlayOpen { return super.hitTest(point) }
        return containsInteractivePoint(local) ? self : nil
    }

    var isHandlingPointerDrag: Bool { dragging }

    func containsInteractivePoint(_ point: CGPoint) -> Bool {
        let paper = paperRect
        if isOverlayOpen {
            return paper.contains(point) || detail.containsCard(point) || monthPicker.containsCard(point) || todoPanel.containsCard(point)
        }
        let scale = paper.width / DesignMetrics.paperWidth
        let shape = CGPath(roundedRect: paper, cornerWidth: DesignMetrics.paperCorner * scale,
                           cornerHeight: DesignMetrics.paperCorner * scale, transform: nil)
        if shape.contains(point) { return true }
        return bindingRingRects.contains { $0.contains(point) }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if window == nil {
            stopReplay()
            festivalCelebration.stop()
        }
        window?.makeFirstResponder(self)
        scaleFactor = window?.backingScaleFactor ?? 2
        fitToWindow()
        refreshStatic()
        if window != nil { schedulePrewarm() }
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
        stopReplay()
        if reduceMotion || !currentLook.festivalEnabled {
            festivalCelebration.stop()
        }
        if reduceMotion, engine.phase == .settlingCommit || engine.phase == .settlingCancel { completeSettle() }
        if isPrintsOpen {
            prints.updateIfVisible(day: store.viewingDay, today: store.today, look: currentLook)
        }
        guard currentLook != lastLook else { return }
        if currentLook.bottomCardMode == .aiEvents {
            todoPanel.dismiss()
        }
        refreshStatic()
        schedulePrewarm()
    }

    @objc private func todosChanged() {
        refreshStatic()
        schedulePrewarm()
    }

    private var systemDark: Bool {
        effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private var currentLook: PaperLook {
        PaperLook.current(systemDark: systemDark)
    }

    var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    override func layout() {
        super.layout()
        flipView.frame = bounds
        festivalCelebration.frame = bounds
        detail.frame = bounds
        monthPicker.frame = bounds
        todoPanel.frame = bounds
        updateAccessibleFrames()
    }

    override func draw(_ dirtyRect: NSRect) {
        sceneImage?.draw(in: bounds, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        guard !isOverlayOpen, engine.isIdle else { return }
        let look = lastLook ?? currentLook
        let theme = PaperTheme.resolve(day: store.viewingDay, dark: look.dark, festivalEnabled: look.festivalEnabled)

        if let timeline, let ctx = NSGraphicsContext.current?.cgContext {
            ctx.saveGState()
            ctx.translateBy(x: paperRect.minX, y: paperRect.minY)
            ctx.scaleBy(x: paperRect.width / DesignMetrics.paperWidth, y: paperRect.height / DesignMetrics.paperHeight)
            PaperPainter.drawStory(replayFrames[timeline.frame], in: ctx, theme: theme, replay: timeline)
            ctx.restoreGState()
        }
        if let hoverTarget, !movingCalendar {
            drawHoverHighlight(for: hoverTarget, theme: theme)
        }
        if let focusTarget, window?.isKeyWindow == true, window?.firstResponder === self {
            drawFocusRing(for: focusTarget, theme: theme)
        }
    }

    private func drawHoverHighlight(for target: HoverTarget, theme: PaperTheme) {
        let rect: CGRect
        let radius: CGFloat
        switch target {
        case .replayButton:
            rect = paperFrame(for: PaperRegions.replayButton).insetBy(dx: 0, dy: 2)
            radius = 6
        case .playButton:
            rect = paperFrame(for: PaperRegions.playButton)
            radius = 7
        case .monthButton:
            rect = paperFrame(for: PaperRegions.monthButton).insetBy(dx: 0, dy: 1)
            radius = 7
        case .todayButton:
            rect = paperFrame(for: PaperRegions.todayButton).insetBy(dx: -2, dy: -1)
            radius = 5
        case .almanacWeather:
            rect = almanacWeatherRect.insetBy(dx: 1, dy: 2)
            radius = 8
        case .aiCard:
            rect = cardRect.insetBy(dx: 0.5, dy: 0.5)
            radius = 13 * (paperRect.width / DesignMetrics.paperWidth)
        case .binding:
            return
        }
        let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        theme.accent.withAlphaComponent(theme.kind == .ivory ? 0.08 : 0.14).setFill()
        path.fill()
        theme.accent.withAlphaComponent(0.28).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    private func drawFocusRing(for target: FocusTarget, theme: PaperTheme) {
        let rect: CGRect
        let radius: CGFloat
        switch target {
        case .playButton:
            rect = paperFrame(for: PaperRegions.playButton)
            radius = 7
        case .monthButton:
            rect = paperFrame(for: PaperRegions.monthButton).insetBy(dx: 0, dy: 1)
            radius = 7
        case .todayButton:
            rect = paperFrame(for: PaperRegions.todayButton).insetBy(dx: -2, dy: -1)
            radius = 5
        case .almanacWeather:
            rect = almanacWeatherRect.insetBy(dx: 1, dy: 2)
            radius = 8
        case .aiCard:
            rect = cardRect.insetBy(dx: 0.5, dy: 0.5)
            radius = 13 * (paperRect.width / DesignMetrics.paperWidth)
        }
        theme.accent.setStroke()
        let outline = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
        outline.lineWidth = 2
        outline.stroke()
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
        if focusTarget == .todayButton, store.viewingDay == store.today {
            focusTarget = nil
        }
        if hoverTarget == .todayButton, store.viewingDay == store.today {
            hoverTarget = nil
        }
        let look = currentLook
        if !look.theatreEnabled, hoverTarget == .replayButton { hoverTarget = nil }
        lastLook = look
        window?.invalidateCursorRects(for: self)
        detail.updateIfVisible(day: store.viewingDay, today: store.today, look: look)
        monthPicker.updateIfVisible(day: store.viewingDay, today: store.today, look: look)
        prints.updateIfVisible(day: store.viewingDay, today: store.today, look: look)
        todoPanel.updateIfVisible(day: store.viewingDay, today: store.today, look: look)
        sceneImage = PaperPainter.scene(day: store.viewingDay, today: store.today, look: look, scale: scaleFactor)
        needsDisplay = true
        updateAccessibility()
    }

    override func resignFirstResponder() -> Bool {
        if !isOverlayOpen {
            focusTarget = nil
        }
        return super.resignFirstResponder()
    }

    override func accessibilityChildren() -> [Any]? {
        guard !isOverlayOpen else { return super.accessibilityChildren() }
        var children: [Any] = []
        if let month = accessibleMonthButton { children.append(month) }
        if let play = accessiblePlay { children.append(play) }
        if store.viewingDay != store.today, let todayButton = accessibleTodayButton {
            children.append(todayButton)
        }
        if let weather = accessibleWeather { children.append(weather) }
        if let aiCard = accessibleAICard { children.append(aiCard) }
        return children
    }

    private func accessibilityElement(for target: FocusTarget) -> NSAccessibilityElement? {
        switch target {
        case .playButton: return accessiblePlay
        case .monthButton:
            return accessibleMonthButton
        case .todayButton:
            return store.viewingDay == store.today ? nil : accessibleTodayButton
        case .almanacWeather:
            return accessibleWeather
        case .aiCard:
            return accessibleAICard
        }
    }

    private func updateAccessibleFrames() {
        guard window != nil else { return }
        accessiblePlay?.setAccessibilityFrame(NSAccessibility.screenRect(fromView: self, rect: paperFrame(for: PaperRegions.playButton)))
        accessibleMonthButton?.setAccessibilityFrame(NSAccessibility.screenRect(
            fromView: self, rect: paperFrame(for: PaperRegions.monthButton)
        ))
        accessibleTodayButton?.setAccessibilityFrame(NSAccessibility.screenRect(
            fromView: self, rect: paperFrame(for: PaperRegions.todayButton)
        ))
        accessibleWeather?.setAccessibilityFrame(NSAccessibility.screenRect(fromView: self, rect: almanacWeatherRect))
        accessibleAICard?.setAccessibilityFrame(NSAccessibility.screenRect(fromView: self, rect: cardRect))
    }

    // Replay only the illustration. Never move the real calendar, query feeds or change tasks.
    func replayWeek() {
        guard window != nil, currentLook.theatreEnabled, engine.isIdle, !isOverlayOpen else { return }
        stopReplay()
        let monday = currentLook.weekStartsOnMonday
        let start = store.viewingDay.startOfWeek(monday: monday)
        replayFrames = (0..<7).map { PaperTheatre(day: start.adding(days: $0), monday: monday) }
        replayStart = CACurrentMediaTime()
        timeline = StoryTimeline(elapsed: 0, reduceMotion: reduceMotion)
        if reduceMotion {
            let timer = Timer(timeInterval: 1, repeats: true) { [weak self] timer in
                guard let self else { timer.invalidate(); return }
                self.tickReplay()
            }
            timer.fireDate = Date().addingTimeInterval(1)
            replayTimer = timer
            RunLoop.main.add(timer, forMode: .common)
        } else {
            let link = displayLink(target: self, selector: #selector(tickReplay))
            replayLink = link
            link.add(to: .main, forMode: .common)
        }
        setNeedsDisplay(paperFrame(for: PaperRegions.story))
        updateHoverToolTip()
    }

    @objc private func tickReplay() {
        let elapsed = (replayLink?.targetTimestamp ?? CACurrentMediaTime()) - replayStart
        guard window != nil, !isOverlayOpen, engine.isIdle,
              let moment = StoryTimeline(elapsed: elapsed, reduceMotion: replayTimer != nil)
        else { stopReplay(); return }
        timeline = moment
        setNeedsDisplay(paperFrame(for: PaperRegions.story))
    }

    private func toggleReplay() {
        if isReplaying { stopReplay() } else { replayWeek() }
    }

    private func stopReplay() {
        guard isReplaying else { return }
        replayLink?.invalidate()
        replayLink = nil
        replayTimer?.invalidate()
        replayTimer = nil
        timeline = nil
        replayFrames.removeAll()
        setNeedsDisplay(paperFrame(for: PaperRegions.story))
        updateHoverToolTip()
    }

    private func showPlayMenu() {
        guard let menu = (NSApp.delegate as? AppDelegate)?.playMenu() else { return }
        let rect = paperFrame(for: PaperRegions.playButton)
        hoverTarget = nil
        menu.popUp(positioning: nil, at: CGPoint(x: rect.minX, y: rect.maxY), in: self)
    }

    private func ensureActionElements() {
        if accessiblePlay == nil {
            accessiblePlay = CalendarActionElement(scene: self, target: .playButton) { [weak self] in
                self?.showPlayMenu()
                return self != nil
            }
        }
        if accessibleMonthButton == nil {
            accessibleMonthButton = CalendarActionElement(scene: self, target: .monthButton) { [weak self] in
                guard let self else { return false }
                self.openMonthPicker(returnFocus: .monthButton)
                return true
            }
        }
        if accessibleTodayButton == nil {
            accessibleTodayButton = CalendarActionElement(scene: self, target: .todayButton) { [weak self] in
                self?.goToday()
                return true
            }
        }
        if accessibleWeather == nil {
            accessibleWeather = CalendarActionElement(scene: self, target: .almanacWeather) { [weak self] in
                guard let self else { return false }
                self.openWeatherDetail(returnFocus: .almanacWeather)
                return true
            }
        }
        if accessibleAICard == nil {
            accessibleAICard = CalendarActionElement(scene: self, target: .aiCard) { [weak self] in
                guard let self else { return false }
                self.openBottomCard(returnFocus: .aiCard)
                return true
            }
        }
    }

    func dateLabel(_ day: CivilDate) -> String {
        MonthPickerPanel.dateLabel(day, today: store.today)
    }

    func openMonthPicker(returnFocus: FocusTarget? = nil) {
        stopReplay()
        festivalCelebration.stop()
        prints.dismiss()
        hoverTarget = nil
        detail.dismiss()
        todoPanel.dismiss()
        overlayReturnFocus = returnFocus ?? focusTarget
        monthPicker.show(day: store.viewingDay, today: store.today, look: currentLook)
    }

    func dismissMonthPicker() {
        monthPicker.dismiss()
    }

    var monthPickerDisplayedMonth: CivilDate { monthPicker.displayedMonth }
    var monthPickerFocusedDay: CivilDate { monthPicker.focusedDay }
    func monthPickerShiftMonth(by delta: Int) { monthPicker.shiftMonth(by: delta) }
    func monthPickerMoveFocus(byDays delta: Int) { monthPicker.moveFocus(byDays: delta) }
    func monthPickerCommitFocusedDay() { monthPicker.commit(monthPicker.focusedDay) }
    func monthPickerAccessibleDates() -> [NSAccessibilityElement] { monthPicker.accessibleDateElements() }

    func openPrints() {
        stopReplay()
        festivalCelebration.stop()
        if !engine.isIdle || dragging || movingCalendar {
            interruptTurn()
            refreshStatic()
        }
        hoverTarget = nil
        detail.dismiss()
        monthPicker.dismiss()
        todoPanel.dismiss()
        overlayReturnFocus = focusTarget ?? .almanacWeather
        store.reconcileToday()
        prints.show(day: store.viewingDay, today: store.today, look: currentLook)
    }

    func openWeatherDetail(returnFocus: FocusTarget? = nil) {
        stopReplay()
        festivalCelebration.stop()
        prints.dismiss()
        hoverTarget = nil
        monthPicker.dismiss()
        todoPanel.dismiss()
        overlayReturnFocus = returnFocus ?? focusTarget
        detail.showAlmanacAndWeather(day: store.viewingDay, today: store.today, look: currentLook)
    }

    func openBottomCard(returnFocus: FocusTarget? = nil) {
        if currentLook.bottomCardMode == .dailyTodo {
            openTodoPanel(returnFocus: returnFocus)
        } else {
            openAIDetail(returnFocus: returnFocus)
        }
    }

    func openTodoPanel(returnFocus: FocusTarget? = nil) {
        stopReplay()
        festivalCelebration.stop()
        prints.dismiss()
        hoverTarget = nil
        monthPicker.dismiss()
        detail.dismiss()
        overlayReturnFocus = returnFocus ?? focusTarget
        todoPanel.show(day: store.viewingDay, today: store.today, look: currentLook)
    }

    func dismissTodoPanel() {
        todoPanel.dismiss()
    }

    var todoPanelDisplayedItems: [TodoItem] { todoPanel.displayedItems }
    @discardableResult func todoPanelSubmit(_ text: String) -> TodoItem? { todoPanel.submitDraft(text) }
    @discardableResult func todoPanelToggle(id: UUID) -> TodoItem? { todoPanel.toggleItem(id: id) }
    @discardableResult func todoPanelDelete(id: UUID) -> Bool { todoPanel.deleteItem(id: id) }
    @discardableResult func todoPanelCarryOver() -> Int { todoPanel.carryOverPending() }
    @discardableResult func todoPanelClearCompleted() -> Int { todoPanel.clearCompletedItems() }

    func openAIDetail(returnFocus: FocusTarget? = nil) {
        stopReplay()
        festivalCelebration.stop()
        prints.dismiss()
        hoverTarget = nil
        monthPicker.dismiss()
        todoPanel.dismiss()
        overlayReturnFocus = returnFocus ?? focusTarget
        detail.show(day: store.viewingDay, today: store.today, look: currentLook)
    }

    func dismissDetail() {
        detail.dismiss()
    }

    @discardableResult
    func togglePaperTodoCheckbox(at point: CGPoint) -> TodoItem? {
        guard currentLook.bottomCardMode == .dailyTodo else { return nil }
        let summary = TodoStore.shared.summary(for: store.viewingDay)
        guard !summary.visibleItems.isEmpty else { return nil }
        for (index, item) in summary.visibleItems.enumerated() {
            if paperFrame(for: PaperRegions.todoCheckboxHitRect(at: index)).contains(point) {
                if let updated = TodoStore.shared.toggle(id: item.id, for: store.viewingDay) {
                    NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
                        .announcement: (updated.isCompleted ? "已完成：" : "已取消完成：") + updated.title,
                        .priority: NSAccessibilityPriorityLevel.medium.rawValue
                    ])
                    return updated
                }
            }
        }
        return nil
    }

    private func updateAccessibility() {
        ensureActionElements()
        let weekday = ["日", "一", "二", "三", "四", "五", "六"][store.viewingDay.weekday() - 1]
        let lunar = LunarCalendar.lunarDate(for: store.viewingDay)
        let holidaySummary = ChinaHolidayCalendar.entry(for: store.viewingDay).map { "，\($0.detailLabel)" } ?? ""
        var weatherSummary = ""
        if case .available(let weather, let location, let isLive, let cached) = WeatherRepository.shared.state(for: store.viewingDay, today: store.today) {
            let unit = currentLook.temperatureUnit
            let temp = unit.formatted(isLive ? (weather.currentTempC ?? weather.tempMaxC) : weather.tempMaxC, includeUnitLetter: true)
            weatherSummary = "。\(location.displayName)\(cached ? "缓存" : "")天气 \(weather.condition.label)，\(isLive ? "当前" : "最高")\(temp)"
        }
        let bottomSummary: String
        let bottomActionTitle: String
        if currentLook.bottomCardMode == .dailyTodo {
            let todoSummary = TodoStore.shared.summary(for: store.viewingDay)
            if !todoSummary.isEmpty {
                let titles = todoSummary.visibleItems.map(\.title).joined(separator: "、")
                bottomSummary = "每日待办：已完成 \(todoSummary.completed) / \(todoSummary.total) 项，\(titles)"
            } else {
                let note = DailyNoteCatalog.note(for: store.viewingDay)
                bottomSummary = "\(note.tag)：\(note.text)，点击添加待办"
            }
            bottomActionTitle = "管理每日待办"
        } else {
            let copy = NewsRepository.shared.card(for: store.viewingDay, today: store.today)
            bottomSummary = "每日 AI 事件：\(copy.title)，\(copy.status)"
            bottomActionTitle = "查看事件"
        }
        var playLabel = currentLook.hasMail ? "玩法，有信待拆" : "玩法，岁时印谱、翻页小剧场、知时邮局"
        if currentLook.theatreEnabled {
            let story = PaperTheatre(day: store.viewingDay, monday: currentLook.weekStartsOnMonday)
            playLabel += "。\(story.title)，第\(story.frame + 1)幕，\(story.caption)"
        }
        accessiblePlay?.setAccessibilityLabel(playLabel)
        accessibleMonthButton?.setAccessibilityLabel("打开整月日历，当前 \(store.viewingDay.year)年\(store.viewingDay.month)月")
        accessibleTodayButton?.setAccessibilityLabel("回到今天，\(dateLabel(store.today))")
        accessibleWeather?.setAccessibilityLabel("农历与天气：\(lunar.fullDescription)\(weatherSummary)")
        accessibleAICard?.setAccessibilityLabel(bottomSummary)
        updateAccessibleFrames()
        setAccessibilityLabel("\(store.viewingDay.year)年\(store.viewingDay.month)月\(store.viewingDay.day)日 星期\(weekday)\(holidaySummary)，\(lunar.fullDescription)\(weatherSummary)。\(bottomSummary)")
        setAccessibilityHelp("按 Tab 在月历、农历天气和底部卡片间切换，按回车打开，按 Esc 退出。在纸页可用方向键翻页。")
        var actions = [
            NSAccessibilityCustomAction(name: "打开岁时印谱", handler: { [weak self] in
                guard let self else { return false }
                self.openPrints()
                return true
            }),
            NSAccessibilityCustomAction(name: "查看整月日历", handler: { [weak self] in
                guard let self else { return false }
                self.openMonthPicker(returnFocus: .monthButton)
                return true
            }),
            NSAccessibilityCustomAction(name: "前往日期", handler: {
                guard let delegate = NSApp.delegate as? AppDelegate else { return false }
                delegate.goToDate()
                return true
            }),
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
                self.openWeatherDetail(returnFocus: .almanacWeather)
                return true
            }),
            NSAccessibilityCustomAction(name: bottomActionTitle, handler: { [weak self] in
                guard let self else { return false }
                self.openBottomCard(returnFocus: .aiCard)
                return true
            })
        ]
        if currentLook.theatreEnabled {
            actions.append(NSAccessibilityCustomAction(name: "播放或停止本周七幕", handler: { [weak self] in
                guard let self, !self.isOverlayOpen, self.engine.isIdle else { return false }
                self.toggleReplay()
                return true
            }))
        }
        setAccessibilityCustomActions(actions)
    }

    func goToday() {
        store.reconcileToday()
        jump(to: store.today)
    }

    func interruptTurn() {
        stopReplay()
        festivalCelebration.stop()
        focusTarget = nil
        hoverTarget = nil
        gestures.reset()
        dragging = false
        dragStart = nil
        windowDragOffset = nil
        movingCalendar = false
        settleTimeout?.cancel()
        settleTimeout = nil
        engine.interrupt()
        flipView.hideFlip()
        prints.dismiss()
        detail.dismiss()
        monthPicker.dismiss()
        todoPanel.dismiss()
    }

    func jump(to day: CivilDate) {
        let previousDay = store.viewingDay
        interruptTurn()
        store.show(day)
        engine.jump(to: day)
        refreshStatic()
        onDayChange?(day)
        if day != previousDay {
            triggerFestivalCelebration(for: day)
        }
    }

    func turn(_ direction: TurnDirection) {
        festivalCelebration.stop()
        prints.dismiss()
        focusTarget = nil
        hoverTarget = nil
        detail.dismiss()
        monthPicker.dismiss()
        todoPanel.dismiss()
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

    override func mouseMoved(with event: NSEvent) {
        guard !isOverlayOpen, engine.isIdle, !dragging, !movingCalendar else {
            hoverTarget = nil
            return
        }
        let point = convert(event.locationInWindow, from: nil)
        hoverTarget = hitHoverTarget(at: point)
    }

    override func mouseExited(with event: NSEvent) {
        hoverTarget = nil
    }

    func hitHoverTarget(at point: CGPoint) -> HoverTarget? {
        guard !isOverlayOpen, !movingCalendar else { return nil }
        if !lockedPosition, isOverBinding(point) { return .binding }
        let paper = paperRect
        guard paper.contains(point) else { return nil }
        let local = CGPoint(x: (point.x - paper.minX) * DesignMetrics.paperWidth / paper.width,
                            y: (point.y - paper.minY) * DesignMetrics.paperHeight / paper.height)
        if PaperRegions.replayButton.contains(local), currentLook.theatreEnabled { return .replayButton }
        if PaperRegions.playButton.contains(local) { return .playButton }
        if PaperRegions.monthButton.contains(local) {
            return .monthButton
        }
        if store.viewingDay != store.today, PaperRegions.todayButton.contains(local) {
            return .todayButton
        }
        if almanacWeatherRect.contains(point) {
            return .almanacWeather
        }
        if cardRect.contains(point) {
            return .aiCard
        }
        return nil
    }

    private func updateHoverToolTip() {
        guard let hoverTarget, !isOverlayOpen, engine.isIdle else {
            toolTip = nil
            return
        }
        switch hoverTarget {
        case .replayButton: toolTip = isReplaying ? "停止回放（Esc）" : "连看本周七幕（⌥R）"
        case .playButton: toolTip = "岁时印谱 · 翻页小剧场 · 知时邮局"
        case .monthButton:
            toolTip = "打开整月日历（⌥M）"
        case .todayButton:
            toolTip = "回到今天（Home）"
        case .almanacWeather:
            toolTip = "农历与天气（⌥W） · 岁时印谱（⌥P）"
        case .aiCard:
            if currentLook.bottomCardMode == .dailyTodo {
                let hasTodos = TodoStore.shared.hasItems(for: store.viewingDay)
                toolTip = hasTodos ? "点击复选框直接打勾，点击卡片管理待办（⌥T）" : "点此添加这一天的待办（⌥T）"
            } else {
                toolTip = "查看每日 AI 事件详情（⌥A）"
            }
        case .binding:
            toolTip = "拖动线圈移动台历"
        }
    }

    override func scrollWheel(with event: NSEvent) {
        guard !isOverlayOpen, !dragging, !movingCalendar else { return }
        hoverTarget = nil
        gestures.engineIdle = engine.isIdle
        gestures.travel = 250 * (paperRect.width / DesignMetrics.paperWidth)
        gestures.handleScroll(event)
    }

    override func mouseDown(with event: NSEvent) {
        guard !isOverlayOpen else { return }
        focusTarget = nil
        hoverTarget = nil
        gestures.cancelActive()
        let point = convert(event.locationInWindow, from: nil)
        let onReplay = hitHoverTarget(at: point) == .replayButton
        if !onReplay { stopReplay() }
        dragStart = point
        if movingCalendar || isOverBinding(point) || !paperRect.contains(point) {
            windowDragOffset = event.locationInWindow
        } else {
            windowDragOffset = nil
        }
        dragging = true
        dragMoved = false
        if !onReplay, !movingCalendar, event.clickCount == 2, paperRect.contains(point), (0.20...0.58).contains((point.y - paperRect.minY) / paperRect.height) {
            goToday()
        }
    }

    override func mouseDragged(with event: NSEvent) {
        guard dragging, let start = dragStart, !isOverlayOpen else { return }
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
        guard dragging, !isOverlayOpen else { return }
        let point = convert(event.locationInWindow, from: nil)
        if !movingCalendar, !dragMoved, let dragStart, engine.isIdle {
            if hitHoverTarget(at: dragStart) == .replayButton, hitHoverTarget(at: point) == .replayButton {
                gestures.cancelActive()
                if event.clickCount < 2 { toggleReplay() }
                return
            }
            let play = paperFrame(for: PaperRegions.playButton)
            if play.contains(dragStart), play.contains(point) {
                gestures.cancelActive()
                showPlayMenu()
                return
            }
            if isInMonthButton(dragStart), isInMonthButton(point) {
                openMonthPicker(returnFocus: nil)
                return
            }
            if store.viewingDay != store.today, isInTodayButton(dragStart), isInTodayButton(point) {
                goToday()
                return
            }
            if cardRect.contains(dragStart), cardRect.contains(point) {
                if togglePaperTodoCheckbox(at: point) != nil {
                    return
                }
                openBottomCard(returnFocus: nil)
                return
            }
            if almanacWeatherRect.contains(dragStart), almanacWeatherRect.contains(point) {
                openWeatherDetail(returnFocus: nil)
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
        if !isOverlayOpen, currentLook.theatreEnabled,
           event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock) == .option,
           event.charactersIgnoringModifiers?.lowercased() == "r" {
            if !event.isARepeat { toggleReplay() }
            return
        }
        stopReplay()
        if event.keyCode == 53 {
            if isPrintsOpen {
                prints.dismiss()
            } else if focusTarget != nil {
                focusTarget = nil
            } else if !monthPicker.isHidden {
                monthPicker.dismiss()
            } else if !todoPanel.isHidden {
                todoPanel.dismiss()
            } else if !detail.isHidden {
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
        guard !isOverlayOpen else { return }
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask).subtracting(.capsLock) == .option {
            switch event.charactersIgnoringModifiers?.lowercased() {
            case "p": openPrints(); return
            case "m": openMonthPicker(returnFocus: .monthButton); return
            case "d": (NSApp.delegate as? AppDelegate)?.goToDate(); return
            case "w": openWeatherDetail(returnFocus: .almanacWeather); return
            case "t", "a": openBottomCard(returnFocus: .aiCard); return
            default: break
            }
        }
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        if event.keyCode == 48, modifiers.isEmpty || modifiers == .shift, engine.isIdle {
            advanceFocus(backward: modifiers == .shift)
            return
        }
        if let target = focusTarget, modifiers.isEmpty, event.keyCode == 36 || event.keyCode == 76 || event.keyCode == 49 {
            switch target {
            case .playButton: showPlayMenu()
            case .monthButton:
                openMonthPicker(returnFocus: .monthButton)
            case .todayButton:
                goToday()
            case .almanacWeather:
                openWeatherDetail(returnFocus: .almanacWeather)
            case .aiCard:
                openBottomCard(returnFocus: .aiCard)
            }
            return
        }
        switch event.keyCode {
        case 123, 125: turn(.previous)
        case 124, 126: turn(.next)
        case 115: goToday()
        default: super.keyDown(with: event)
        }
    }

    func advanceFocus(backward: Bool) {
        var order: [FocusTarget] = [.monthButton, .playButton]
        if store.viewingDay != store.today {
            order.append(.todayButton)
        }
        order.append(.almanacWeather)
        order.append(.aiCard)

        guard let current = focusTarget else {
            focusTarget = backward ? order.last : order.first
            announceFocusTarget()
            return
        }
        guard let idx = order.firstIndex(of: current) else {
            focusTarget = order.first
            announceFocusTarget()
            return
        }
        let next = backward ? idx - 1 : idx + 1
        if order.indices.contains(next) {
            focusTarget = order[next]
            announceFocusTarget()
        } else {
            focusTarget = nil
        }
    }

    private func announceFocusTarget() {
        guard let focusTarget else { return }
        if let element = accessibilityElement(for: focusTarget) {
            NSAccessibility.post(element: element, notification: .focusedUIElementChanged)
        }
        let announcement: String
        switch focusTarget {
        case .playButton: announcement = accessiblePlay?.accessibilityLabel() ?? "玩法"
        case .monthButton:
            announcement = accessibleMonthButton?.accessibilityLabel() ?? "打开整月日历，按回车查看"
        case .todayButton:
            announcement = "回到今天，按回车返回今天"
        case .almanacWeather:
            announcement = accessibleWeather?.accessibilityLabel() ?? "农历与天气，按回车查看详情"
        case .aiCard:
            announcement = accessibleAICard?.accessibilityLabel() ?? "每日 AI 事件，按回车查看详情"
        }
        NSAccessibility.post(element: self, notification: .announcementRequested,
                             userInfo: [.announcement: announcement, .priority: NSAccessibilityPriorityLevel.medium.rawValue])
    }

    override func menu(for event: NSEvent) -> NSMenu? {
        (NSApp.delegate as? AppDelegate)?.makeContextMenu()
    }

    func gestureAdapterDidBegin(_ adapter: GestureAdapter, gestureID: UUID, direction: TurnDirection) {
        guard engine.isIdle, engine.begin(gestureID: gestureID, direction: direction) else { return }
        festivalCelebration.stop()
        focusTarget = nil
        hoverTarget = nil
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

    private var bindingRingRects: [CGRect] {
        let paper = paperRect
        let scale = paper.width / DesignMetrics.paperWidth
        return DesignMetrics.ringCenters.map { center in
            CGRect(x: paper.minX + (center - 11) * scale, y: paper.minY - 29 * scale,
                   width: 22 * scale, height: 47 * scale)
        }
    }

    private func isOverBinding(_ point: CGPoint) -> Bool {
        bindingRingRects.contains { $0.contains(point) }
    }

    private func paperFrame(for rect: CGRect) -> CGRect {
        let paper = paperRect
        return rect.applying(CGAffineTransform(scaleX: paper.width / DesignMetrics.paperWidth,
                                               y: paper.height / DesignMetrics.paperHeight))
            .offsetBy(dx: paper.minX, dy: paper.minY)
    }

    private func isInMonthButton(_ point: CGPoint) -> Bool {
        paperFrame(for: PaperRegions.monthButton).contains(point)
    }

    private func isInTodayButton(_ point: CGPoint) -> Bool {
        paperFrame(for: PaperRegions.todayButton).contains(point)
    }

    private var almanacWeatherRect: CGRect {
        paperFrame(for: PaperRegions.almanacWeather)
    }

    private var cardRect: CGRect {
        paperFrame(for: PaperRegions.aiCard)
    }

    private func beginProgrammatic(_ direction: TurnDirection) {
        let id = UUID()
        _ = engine.begin(gestureID: id, direction: direction)
        if !reduceMotion { showFlip() }
        _ = engine.end(gestureID: id, commit: true)
        settleCurrent()
    }

    private func showFlip() {
        stopReplay()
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
        if let next = engine.dequeue() {
            // Stay inside the active flip layer to avoid a 1-frame flash between consecutive turns.
            beginProgrammatic(next)
        } else {
            // Restore the static paper surface BEFORE hiding flipView so reverse cancels never flash the target day.
            CATransaction.begin()
            CATransaction.setDisableActions(true)
            refreshStatic()
            displayIfNeeded()
            flipView.hideFlip()
            CATransaction.commit()
            if committed {
                triggerFestivalCelebration(for: store.viewingDay)
            }
            schedulePrewarm()
            onTurnIdle?()
        }
    }

    private func triggerFestivalCelebration(for day: CivilDate) {
        guard !reduceMotion, currentLook.festivalEnabled, !isOverlayOpen, engine.isIdle else {
            festivalCelebration.stop()
            return
        }
        guard let kind = FestivalAnimationKind.resolve(for: day) else {
            festivalCelebration.stop()
            return
        }
        let theme = PaperTheme.resolve(day: day, dark: currentLook.dark, festivalEnabled: currentLook.festivalEnabled)
        festivalCelebration.play(kind: kind, theme: theme)
    }

    private var prewarmGeneration = 0

    func prewarmNow() {
        prewarm(offsets: [0, 1, -1])
    }

    private func schedulePrewarm() {
        prewarmGeneration += 1
        let generation = prewarmGeneration
        for (index, offset) in [0, 1, -1].enumerated() {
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
            let page = PaperPainter.pageTexture(day: day, today: store.today, look: look, scale: scaleFactor, punchHoles: true)
            let theme = PaperTheme.resolve(day: day, dark: look.dark, festivalEnabled: look.festivalEnabled)
            flipView.prewarm(front: page, kind: theme.kind, scale: scaleFactor)
        }
    }
}

private final class CalendarActionElement: NSAccessibilityElement {
    private weak var scene: CalendarSceneView?
    private let target: CalendarSceneView.FocusTarget
    private let onPress: () -> Bool

    init(scene: CalendarSceneView, target: CalendarSceneView.FocusTarget, onPress: @escaping () -> Bool) {
        self.scene = scene
        self.target = target
        self.onPress = onPress
        super.init()
        setAccessibilityParent(scene)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    override func isAccessibilityFocused() -> Bool {
        scene?.focusTarget == target
    }

    override func accessibilityPerformPress() -> Bool {
        onPress()
    }
}
