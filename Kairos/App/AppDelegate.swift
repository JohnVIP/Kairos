import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var desktop: DesktopWindowController?
    private var statusItem: NSStatusItem?
    private var dayTimer: Timer?
    private var newsTimer: Timer?
    private var weatherTimer: Timer?
    private var manualNews = false
    private var manualWeather = false
    private var feedbackReset: DispatchWorkItem?
    private var scheduledRefreshInterval: TimeInterval?
    private var reconcileAfterTurn = false
    private(set) var postOffice: PostOffice?
    private var preferences: PreferencesWindowController?

    init(desktop: DesktopWindowController? = nil) {
        self.desktop = desktop
        super.init()
    }

    deinit {
        dayTimer?.invalidate()
        newsTimer?.invalidate()
        weatherTimer?.invalidate()
    }

    func applicationWillFinishLaunching(_ notification: Notification) {
        if SingleInstance.handOffIfNeeded() {
            NSApp.terminate(nil)
        }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if SingleInstance.existingInstance() != nil, !SingleInstance.isRunningTests {
            return
        }
        guard !SingleInstance.isRunningTests else { return }
        NSApp.setActivationPolicy(.accessory)
        let desktop = DesktopWindowController()
        self.desktop = desktop
        desktop.showWindow(nil)
        desktop.showCalendar()
        LetterBox.shared.onChange = { [weak desktop] in desktop?.scene.refreshStatic() }
        installStatusItem()
        installMainMenu()
        observeCalendar()
        observeNews()
        observeWeather()
        SoftwareUpdates.shared.start()
        NotificationCenter.default.addObserver(self, selector: #selector(updateMenus), name: .kairosUpdateDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .kairosSettingsDidChange, object: nil)
        NSApp.activate(ignoringOtherApps: false)
        if SettingsStore.shared.weatherMode == nil {
            DispatchQueue.main.async { [weak self] in self?.chooseWeatherMode() }
        }
    }

    private func chooseWeatherMode() {
        guard SettingsStore.shared.weatherMode == nil else { return }
        let alert = NSAlert()
        alert.messageText = "台历上的天气"
        alert.informativeText = "自动定位会用大致位置向 Open-Meteo 查询天气，定位不可用时会尝试通过 IP 估算城市。你也可以手动选城，之后也可在偏好设置开启。"
        alert.addButton(withTitle: "手动选城")
        alert.addButton(withTitle: "自动定位")
        let skip = alert.addButton(withTitle: "暂不显示")
        skip.keyEquivalent = "\u{1b}"
        NSApp.activate(ignoringOtherApps: true)
        switch alert.runModal() {
        case .alertFirstButtonReturn:
            WeatherRepository.shared.configure(.manual)
            openCityPreferences()
        case .alertSecondButtonReturn:
            WeatherRepository.shared.configure(.automatic)
        default:
            WeatherRepository.shared.configure(.hidden)
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showCalendar()
        return true
    }

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        let updates = SoftwareUpdates.shared
        guard updates.mayInstallOnTermination, postOffice?.hasUnsealedDraft == true else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = "还有一封未封存的信"
        alert.informativeText = "退出后草稿会丢失。你可以先返回邮局处理这封信。"
        alert.addButton(withTitle: "返回邮局")
        alert.addButton(withTitle: "丢弃草稿并继续")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertSecondButtonReturn { return .terminateNow }
        updates.installationWasCanceled()
        openMail()
        return .terminateCancel
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func playMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "岁时印谱…", action: #selector(openPrints), keyEquivalent: "")
        let theatre = menu.addItem(withTitle: "翻页小剧场", action: #selector(toggleTheatre), keyEquivalent: "")
        theatre.state = SettingsStore.shared.theatreEnabled ? .on : .off
        if SettingsStore.shared.theatreEnabled {
            menu.addItem(withTitle: "连看本周七幕", action: #selector(replayWeek), keyEquivalent: "")
        }
        let arrivals = LetterBox.shared.arrivals(on: .today())
        menu.addItem(withTitle: arrivals > 0 ? "知时邮局 · \(arrivals) 封待拆" : "知时邮局…",
                     action: #selector(openMail), keyEquivalent: "")
        menu.items.forEach { $0.target = self }
        return menu
    }

    @objc func toggleTheatre() {
        SettingsStore.shared.theatreEnabled.toggle()
    }

    @objc func replayWeek() {
        showCalendar()
        desktop?.scene.replayWeek()
    }

    @objc func openMail() {
        let office = postOffice ?? PostOffice()
        postOffice = office
        office.present(day: desktop?.store.viewingDay ?? .today())
    }

    func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        menu.addItem(withTitle: "回到今天", action: #selector(goToday), keyEquivalent: "")
        menu.addItem(withTitle: "整月日历…", action: #selector(openMonthCalendar), keyEquivalent: "")
        let activities = playMenu()
        for item in activities.items {
            activities.removeItem(item)
            menu.addItem(item)
        }
        menu.addItem(withTitle: "前往日期…", action: #selector(goToDate), keyEquivalent: "")
        menu.addItem(.separator())
        if SettingsStore.shared.bottomCardMode == .dailyTodo {
            menu.addItem(withTitle: "今日待办…", action: #selector(openTodos), keyEquivalent: "")
        } else {
            menu.addItem(withTitle: "刷新每日 AI 事件", action: #selector(refreshNews), keyEquivalent: "")
        }
        menu.addItem(withTitle: "刷新天气", action: #selector(refreshWeather), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: desktop?.mode == .desktop ? "切换到窗口模式" : "固定到桌面", action: #selector(toggleMode), keyEquivalent: "")
        menu.addItem(withTitle: desktop?.locked == true ? "解锁位置" : "锁定位置", action: #selector(toggleLock), keyEquivalent: "")
        let move = menu.addItem(withTitle: "移动位置", action: #selector(enableMove), keyEquivalent: "")
        updateMoveItem(move)
        menu.addItem(.separator())
        let sizeItem = NSMenuItem(title: "尺寸", action: nil, keyEquivalent: "")
        let sizeMenu = NSMenu()
        for size in CalendarSize.allCases {
            let item = NSMenuItem(title: size.title, action: #selector(changeSize(_:)), keyEquivalent: "")
            item.representedObject = size.rawValue
            item.state = desktop?.size == size ? .on : .off
            item.target = self
            sizeMenu.addItem(item)
        }
        sizeItem.submenu = sizeMenu
        menu.addItem(sizeItem)
        let appearanceItem = NSMenuItem(title: "外观", action: nil, keyEquivalent: "")
        let appearanceMenu = NSMenu()
        for appearance in AppearancePreference.allCases {
            let item = NSMenuItem(title: appearance.title, action: #selector(changeAppearance(_:)), keyEquivalent: "")
            item.representedObject = appearance.rawValue
            item.state = SettingsStore.shared.appearance == appearance ? .on : .off
            item.target = self
            appearanceMenu.addItem(item)
        }
        appearanceItem.submenu = appearanceMenu
        menu.addItem(appearanceItem)
        let statusBarItem = NSMenuItem(title: "状态栏显示", action: nil, keyEquivalent: "")
        let statusBarMenu = NSMenu()
        for style in StatusBarDisplayStyle.allCases {
            let item = NSMenuItem(title: style.title, action: #selector(changeStatusBarStyle(_:)), keyEquivalent: "")
            item.representedObject = style.rawValue
            item.state = SettingsStore.shared.statusBarStyle == style ? .on : .off
            item.target = self
            statusBarMenu.addItem(item)
        }
        statusBarItem.submenu = statusBarMenu
        menu.addItem(statusBarItem)
        menu.addItem(.separator())
        menu.addItem(withTitle: "偏好设置…", action: #selector(openPreferences), keyEquivalent: ",")
        let updateTitle: String
        switch SoftwareUpdates.shared.state {
        case .ready, .installReady:
            updateTitle = "新版已下载…"
        default:
            updateTitle = "检查更新…"
        }
        menu.addItem(withTitle: updateTitle, action: #selector(openUpdatePreferences), keyEquivalent: "")
        menu.addItem(withTitle: "使用说明…", action: #selector(showHelp), keyEquivalent: "")
        if desktop?.window?.isVisible == true {
            menu.addItem(withTitle: "隐藏台历", action: #selector(hideCalendar), keyEquivalent: "")
        } else {
            menu.addItem(withTitle: "显示台历", action: #selector(showCalendar), keyEquivalent: "")
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出知时", action: #selector(quit), keyEquivalent: "q")
        menu.items.forEach { $0.target = self }
        return menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        for item in menu.items {
            switch item.action {
            case #selector(openMail):
                let count = LetterBox.shared.arrivals(on: .today())
                item.title = count > 0 ? "知时邮局 · \(count) 封待拆" : "知时邮局…"
            case #selector(enableMove): updateMoveItem(item)
            case #selector(refreshNews):
                let retry = NewsRepository.shared.nextRetryDate
                let busy = NewsRepository.shared.isRefreshing
                item.isEnabled = !busy && retry == nil
                if busy {
                    item.title = "正在核对 AI 事件…"
                } else if let retry {
                    item.title = "刷新每日 AI 事件（\(FeedBackoff.shortRetryText(retry)) 后可用）"
                } else {
                    item.title = "刷新每日 AI 事件"
                }
            case #selector(refreshWeather):
                let settings = SettingsStore.shared
                let busy = WeatherRepository.shared.isRefreshing
                let retry = WeatherRepository.shared.nextRetryDate
                let configured = settings.weatherMode == .automatic || (settings.weatherMode == .manual && settings.weatherLocation != nil)
                item.isEnabled = !busy && configured && retry == nil
                if busy {
                    item.title = "正在刷新天气…"
                } else if configured, let retry {
                    item.title = "刷新天气（\(FeedBackoff.shortRetryText(retry)) 后可用）"
                } else {
                    item.title = "刷新天气"
                }
            default: break
            }
        }
    }

    private func updateMoveItem(_ item: NSMenuItem) {
        item.isEnabled = desktop?.locked != true
        item.title = item.isEnabled ? (desktop?.scene.movingCalendar == true ? "取消移动" : "移动位置") : "移动位置（已锁定）"
    }

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.menu = makeContextMenu()
        statusItem = item
        updateStatusItem()
    }

    private func updateStatusItem() {
        guard let button = statusItem?.button else { return }
        let today = CivilDate.today()
        let settings = SettingsStore.shared
        let content = StatusBarPresenter.content(
            style: settings.statusBarStyle,
            today: today,
            weatherState: WeatherRepository.shared.state(for: today, today: today),
            temperatureUnit: settings.temperatureUnit,
            festivalEnabled: settings.festivalEnabled
        )
        applyStatusBarContent(content, to: button)
    }

    private func applyStatusBarContent(_ content: StatusBarContent, to button: NSStatusBarButton) {
        button.image = content.image
        button.imagePosition = content.image == nil ? .noImage : (content.title.isEmpty ? .imageOnly : .imageLeft)
        button.imageHugsTitle = true
        if content.title.isEmpty {
            button.title = ""
            button.attributedTitle = NSAttributedString(string: "")
        } else {
            let font = NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            let display = content.image == nil ? content.title : " " + content.title
            button.attributedTitle = NSAttributedString(string: display, attributes: [.font: font])
        }
        button.toolTip = content.toolTip
        button.setAccessibilityLabel(content.accessibilityLabel)
    }

    @objc private func updateMenus() {
        statusItem?.menu = makeContextMenu()
        NSApp.mainMenu?.items.first?.submenu = makeContextMenu()
    }

    private func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = makeContextMenu()
        main.addItem(appItem)
        let edit = NSMenu(title: "编辑")
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        main.addItem(withTitle: edit.title, action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = main
    }

    func observeCalendar() {
        NotificationCenter.default.addObserver(self, selector: #selector(dayChanged), name: .NSCalendarDayChanged, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(dayChanged), name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refreshAfterWake), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(dayChanged), name: .NSSystemClockDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(timeZoneChanged), name: .NSSystemTimeZoneDidChange, object: nil)
        desktop?.scene.onTurnIdle = { [weak self] in
            guard let self, self.reconcileAfterTurn else { return }
            self.reconcileAfterTurn = false
            self.reconcileCalendarDay()
        }
        dayTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.dayChanged()
        }
    }

    // Calendar and clock notifications can be posted on a system worker thread.
    @objc nonisolated private func dayChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.reconcileCalendarDay()
        }
    }

    @MainActor private func reconcileCalendarDay() {
        guard let desktop else { return }
        let follow = desktop.store.mode == .follow
        let previousToday = desktop.store.today
        let previousViewing = desktop.store.viewingDay
        let changed = desktop.store.reconcileToday()
        if changed {
            postOffice?.updateDay()
            updateStatusItem()
            if SettingsStore.shared.bottomCardMode == .aiEvents {
                NewsRepository.shared.refresh()
            }
            WeatherRepository.shared.refresh()
        }
        guard desktop.scene.engine.isIdle else {
            reconcileAfterTurn = reconcileAfterTurn || changed
            return
        }
        if follow, desktop.store.viewingDay != desktop.store.today {
            let crossedOneDay = previousViewing.adding(days: 1) == desktop.store.today && previousToday != desktop.store.today
            if crossedOneDay, desktop.window?.isVisible == true {
                desktop.scene.turn(.next)
            } else {
                desktop.scene.goToday()
            }
        } else if changed {
            desktop.scene.refreshStatic()
        }
    }

    private func observeNews() {
        NewsRepository.shared.onChange = { [weak self] in
            if let self, self.manualNews, !NewsRepository.shared.isRefreshing {
                self.manualNews = false
                self.feedback(NewsRepository.shared.refreshSummary)
            }
            guard let scene = self?.desktop?.scene, scene.engine.isIdle else { return }
            scene.refreshStatic()
        }
        if SettingsStore.shared.bottomCardMode == .aiEvents {
            NewsRepository.shared.refresh()
        }
        scheduleNewsTimer()
    }

    private func observeWeather() {
        WeatherRepository.shared.onChange = { [weak self] in
            if let self, self.manualWeather, !WeatherRepository.shared.isRefreshing {
                self.manualWeather = false
                let today = CivilDate.today()
                if case .available(_, _, _, false) = WeatherRepository.shared.state(for: today, today: today) {
                    self.feedback("天气已更新")
                } else {
                    self.feedback("天气未更新")
                }
            } else if let self, self.feedbackReset == nil {
                self.updateStatusItem()
            }
            guard let scene = self?.desktop?.scene, scene.engine.isIdle else { return }
            scene.refreshStatic()
        }
        WeatherRepository.shared.refresh()
        // Check freshness separately so a daily AI schedule cannot delay weather updates.
        weatherTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { _ in
            WeatherRepository.shared.refresh()
        }
        weatherTimer?.tolerance = 30
    }

    private func scheduleNewsTimer() {
        guard SettingsStore.shared.bottomCardMode == .aiEvents else {
            newsTimer?.invalidate()
            newsTimer = nil
            scheduledRefreshInterval = nil
            return
        }
        let interval = SettingsStore.shared.refreshInterval.seconds
        guard interval != scheduledRefreshInterval else { return }
        scheduledRefreshInterval = interval
        newsTimer?.invalidate()
        newsTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in
            NewsRepository.shared.refresh()
        }
    }

    @objc private func settingsChanged() {
        let wasTrackingNews = newsTimer != nil
        scheduleNewsTimer()
        if !wasTrackingNews, SettingsStore.shared.bottomCardMode == .aiEvents {
            NewsRepository.shared.refresh()
        }
        if feedbackReset == nil {
            updateStatusItem()
        }
        updateMenus()
    }

    private func feedback(_ message: String) {
        guard let button = statusItem?.button else { return }
        feedbackReset?.cancel()
        button.image = StatusBarIconRenderer.appIcon()
        button.imagePosition = .imageLeft
        button.imageHugsTitle = true
        button.attributedTitle = NSAttributedString(
            string: " " + message,
            attributes: [.font: NSFont.systemFont(ofSize: 13, weight: .regular)]
        )
        NSAccessibility.post(element: button, notification: .announcementRequested, userInfo: [
            .announcement: message, .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
        let reset = DispatchWorkItem { [weak self] in
            self?.feedbackReset = nil
            self?.updateStatusItem()
        }
        feedbackReset = reset
        DispatchQueue.main.asyncAfter(deadline: .now() + 3, execute: reset)
    }

    @objc func refreshNews() {
        let repository = NewsRepository.shared
        repository.refresh(force: true)
        manualNews = repository.isRefreshing
        if manualNews {
            feedback("正在核对 AI 事件…")
        } else if let retry = repository.nextRetryDate {
            feedback("请于 \(FeedBackoff.shortRetryText(retry)) 后再刷新 AI")
        } else {
            feedback("请稍后再刷新 AI 事件")
        }
    }

    @objc func refreshWeather() {
        let repository = WeatherRepository.shared
        repository.refresh(force: true)
        manualWeather = repository.isRefreshing
        if manualWeather {
            feedback("正在刷新天气…")
        } else if let retry = repository.nextRetryDate {
            feedback("请于 \(FeedBackoff.shortRetryText(retry)) 后再刷新天气")
        } else {
            feedback("请稍后再刷新天气")
        }
    }

    @objc nonisolated private func timeZoneChanged() {
        DispatchQueue.main.async { [weak self] in
            self?.applyTimeZoneChange()
        }
    }

    @MainActor private func applyTimeZoneChange() {
        desktop?.scene.interruptTurn()
        PaperPainter.clearCache()
        reconcileCalendarDay()
        updateStatusItem()
        desktop?.scene.refreshStatic()
        if SettingsStore.shared.bottomCardMode == .aiEvents {
            NewsRepository.shared.refresh()
        }
        WeatherRepository.shared.refresh(force: true)
    }

    @objc nonisolated private func refreshAfterWake() {
        DispatchQueue.main.async { [weak self] in
            self?.refreshFeedsAfterWake()
        }
    }

    @MainActor private func refreshFeedsAfterWake() {
        if SettingsStore.shared.bottomCardMode == .aiEvents {
            NewsRepository.shared.refresh()
        }
        WeatherRepository.shared.refresh()
    }

    @objc private func goToday() {
        desktop?.scene.goToday()
        showCalendar()
    }

    @objc func openMonthCalendar() {
        showCalendar()
        desktop?.window?.makeKeyAndOrderFront(nil)
        desktop?.scene.openMonthPicker(returnFocus: .monthButton)
    }

    @objc func openPrints() {
        showCalendar()
        desktop?.window?.makeKeyAndOrderFront(nil)
        desktop?.scene.openPrints()
    }

    @objc func openTodos() {
        showCalendar()
        desktop?.window?.makeKeyAndOrderFront(nil)
        desktop?.scene.openTodoPanel(returnFocus: .aiCard)
    }

    @objc func goToDate() {
        let alert = NSAlert()
        alert.messageText = "前往日期"
        alert.informativeText = "输入年、月、日，按回车前往。"
        let picker = NSDatePicker(frame: NSRect(x: 0, y: 0, width: 240, height: 28))
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .yearMonthDay
        picker.calendar = .kairos
        picker.setAccessibilityLabel("前往日期")
        picker.dateValue = desktop?.store.viewingDay.noonDate() ?? Date()
        alert.accessoryView = picker
        alert.window.initialFirstResponder = picker
        alert.addButton(withTitle: "前往")
        alert.addButton(withTitle: "取消")
        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            let day = CivilDate.today(now: picker.dateValue)
            desktop?.scene.jump(to: day)
            showCalendar()
        }
    }

    @objc private func toggleMode() {
        desktop?.toggleMode()
        showCalendar()
    }

    @objc private func toggleLock() {
        desktop?.toggleLock()
    }

    @objc private func enableMove() {
        guard let desktop, !desktop.locked else { return }
        let start = !desktop.scene.movingCalendar
        if start {
            showCalendar()
            desktop.scene.interruptTurn()
            desktop.scene.refreshStatic()
            desktop.window?.makeKeyAndOrderFront(nil)
            desktop.window?.makeFirstResponder(desktop.scene)
        }
        desktop.scene.movingCalendar = start
        feedback(start ? "拖动台历，Esc 取消" : "已取消移动")
    }

    @objc private func changeSize(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let size = CalendarSize(rawValue: raw) else { return }
        desktop?.setSize(size)
    }

    @objc private func changeAppearance(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let appearance = AppearancePreference(rawValue: raw) else { return }
        SettingsStore.shared.appearance = appearance
    }

    @objc private func changeStatusBarStyle(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let style = StatusBarDisplayStyle(rawValue: raw) else { return }
        SettingsStore.shared.statusBarStyle = style
    }

    @objc func openPreferences() { showPreferences(focusCity: false) }

    func openCityPreferences() { showPreferences(focusCity: true) }

    @objc private func openUpdatePreferences() {
        showPreferences(focusCity: false, focusUpdates: true)
        switch SoftwareUpdates.shared.state {
        case .idle, .current, .failed(nil, _):
            SoftwareUpdates.shared.check()
        default:
            break
        }
    }

    private func showPreferences(focusCity: Bool, focusUpdates: Bool = false) {
        guard let desktop else { return }
        if preferences == nil {
            preferences = PreferencesWindowController(desktop: desktop)
        }
        preferences?.show(focusCity: focusCity, focusUpdates: focusUpdates)
    }

    @objc private func showHelp() {
        let alert = NSAlert()
        alert.messageText = "知时使用说明"
        alert.informativeText = """
        向上或向左滑动纸页，或按 → / ↑ 前往下一天。反向滑动或按 ← / ↓ 回到上一天。

        点左上角月份或按 ⌥M 展开整月日历，方向键移动、回车跳转、Esc 关闭。双击大数字或按 Home 回到今天。

        点农历或天气查看详情、切换城市。点底部卡片管理当天待办（无待办时展示离线节气物候与日签）；也可直接点纸面上的复选框勾选完成。键盘可按 Tab 切换区域，或按 ⌥M 打开月历、⌥D 跳转日期、⌥W 查看天气、⌥T 管理待办。

        点顶部「玩法」可以开关每周七幕的翻页小剧场，或打开知时邮局，给未来的自己写信。信件仅存本机，收信日到达后顶部显示「有信」。

        点农历详情中的「岁时印谱」或按 ⌥P，每季按顺序盖六印，成画后可保存壁纸。每卷从立春至次年大寒，错过的节气可补印。

        拖动金属线圈移动台历。锁定位置后仍可翻页。隐藏后，点菜单栏「知时」可重新显示。
        """
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }

    @objc private func hideCalendar() {
        desktop?.hideCalendar()
        updateMenus()
    }

    @objc private func showCalendar() {
        dayChanged()
        desktop?.showCalendar()
        updateMenus()
    }
    @objc private func quit() { NSApp.terminate(nil) }
}

// MARK: - Status Bar Presenter & Monochrome Template Icons

struct StatusBarContent {
    let image: NSImage?
    let title: String
    let toolTip: String
    let accessibilityLabel: String
    let isFallback: Bool
}

enum StatusBarPresenter {
    private static let weekdays = ["日", "一", "二", "三", "四", "五", "六"]

    static func content(
        style: StatusBarDisplayStyle,
        today: CivilDate,
        weatherState: WeatherDisplayState,
        temperatureUnit: TemperatureUnit,
        festivalEnabled: Bool = true
    ) -> StatusBarContent {
        let weekday = "周\(weekdays[today.weekday() - 1])"
        let fullWeekday = "星期\(weekdays[today.weekday() - 1])"
        let lunar = LunarCalendar.lunarDate(for: today)
        let theme = PaperTheme.resolve(day: today, dark: false, festivalEnabled: festivalEnabled)

        var tooltipParts = [
            "\(today.year)年\(today.month)月\(today.day)日 \(fullWeekday)",
            lunar.fullDescription
        ]
        var weatherBrief: (symbol: String, temp: String, full: String)?
        if case .available(let weather, let location, let isLiveToday, let offline) = weatherState {
            let tempVal = isLiveToday ? (weather.currentTempC ?? weather.tempMaxC) : weather.tempMaxC
            let formatted = temperatureUnit.formatted(tempVal, includeUnitLetter: true)
            let briefTemp = isLiveToday ? formatted : "高 \(formatted)"
            let full = "\(location.displayName) \(formatted) \(weather.condition.label)" + (offline ? "（缓存）" : "")
            weatherBrief = (weather.condition.symbolName, briefTemp, full)
            tooltipParts.append(full)
        }

        var fallbackNote: String?
        let image: NSImage?
        let title: String
        var isFallback = false

        switch style {
        case .dynamicCalendarIcon:
            image = StatusBarIconRenderer.dynamicCalendarIcon(day: today.day)
            title = ""
        case .appIcon:
            image = StatusBarIconRenderer.appIcon()
            title = ""
        case .appName:
            image = nil
            title = "知时"
        case .dayNumber:
            image = nil
            title = "\(today.day)"
        case .fullDate:
            image = nil
            title = "\(today.month)月\(today.day)日 \(weekday)"
        case .lunar:
            image = nil
            title = lunar.highlightBadge ?? theme.festivalLabel ?? lunar.shortDate
        case .weather:
            if let weatherBrief {
                image = StatusBarIconRenderer.weatherSymbol(named: weatherBrief.symbol)
                title = weatherBrief.temp
            } else {
                image = StatusBarIconRenderer.dynamicCalendarIcon(day: today.day)
                title = ""
                isFallback = true
                fallbackNote = weatherFallbackHint(for: weatherState)
            }
        case .iconAndWeather:
            if let weatherBrief {
                image = StatusBarIconRenderer.iconAndWeatherImage(day: today.day, symbolName: weatherBrief.symbol)
                title = weatherBrief.temp
            } else {
                image = StatusBarIconRenderer.dynamicCalendarIcon(day: today.day)
                title = ""
                isFallback = true
                fallbackNote = weatherFallbackHint(for: weatherState)
            }
        }

        if let fallbackNote {
            tooltipParts.append(fallbackNote)
        }
        let toolTip = tooltipParts.joined(separator: " · ")
        let accessibilityLabel = "知时，\(toolTip)"
        return StatusBarContent(
            image: image,
            title: title,
            toolTip: toolTip,
            accessibilityLabel: accessibilityLabel,
            isFallback: isFallback
        )
    }

    private static func weatherFallbackHint(for state: WeatherDisplayState) -> String {
        switch state {
        case .hidden: return "天气已隐藏（可在偏好设置开启）"
        case .needsSetup: return "未设置天气城市"
        case .loading: return "正在获取天气…"
        case .unavailable, .outOfRange: return "天气暂不可用"
        case .available: return ""
        }
    }
}

enum StatusBarIconRenderer {
    static let iconSize = NSSize(width: 18, height: 18)

    static func dynamicCalendarIcon(day: Int) -> NSImage {
        let clamped = max(1, min(31, day))
        let image = NSImage(size: iconSize, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            drawCalendarFrame(in: ctx)

            let text = "\(clamped)"
            let fontSize: CGFloat = clamped >= 10 ? 9.2 : 9.8
            let font = NSFont.monospacedDigitSystemFont(ofSize: fontSize, weight: .bold)
            var attrs: [NSAttributedString.Key: Any] = [
                .font: font,
                .foregroundColor: NSColor.black
            ]
            if clamped >= 10 {
                attrs[.kern] = -0.35
            }
            let attributed = NSAttributedString(string: text, attributes: attrs)
            let size = attributed.size()
            let origin = NSPoint(
                x: (iconSize.width - size.width) / 2,
                y: 3.6 + (12.8 - size.height) / 2 + 0.35
            )
            attributed.draw(at: origin)
            return true
        }
        image.isTemplate = true
        return image
    }

    /// Monochrome template distillation of Kairos's AppIcon: 3-ring mini desk calendar + Sun & Crescent emblem.
    static func appIcon() -> NSImage {
        let image = NSImage(size: iconSize, flipped: true) { _ in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
            drawCalendarFrame(in: ctx)

            let cx: CGFloat = 9.0
            let cy: CGFloat = 10.35
            ctx.saveGState()
            // Outer crescent silhouette embracing the bottom-right of the sun disc.
            ctx.setFillColor(NSColor.black.cgColor)
            let outerR: CGFloat = 3.55
            ctx.fillEllipse(in: CGRect(x: cx + 0.55 - outerR, y: cy + 0.25 - outerR, width: outerR * 2, height: outerR * 2))

            // Punch luminous gap between crescent and sun disc.
            ctx.setBlendMode(.clear)
            let cutR: CGFloat = 3.15
            ctx.fillEllipse(in: CGRect(x: cx - 0.85 - cutR, y: cy - 0.55 - cutR, width: cutR * 2, height: cutR * 2))

            // Solid sun disc in the center-left.
            ctx.setBlendMode(.normal)
            let sunR: CGFloat = 2.25
            ctx.fillEllipse(in: CGRect(x: cx - 0.9 - sunR, y: cy - 0.55 - sunR, width: sunR * 2, height: sunR * 2))
            ctx.restoreGState()
            return true
        }
        image.isTemplate = true
        return image
    }

    static func weatherSymbol(named symbolName: String) -> NSImage? {
        guard let base = NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) else { return nil }
        let config = NSImage.SymbolConfiguration(pointSize: 13.5, weight: .medium)
        let configured = base.withSymbolConfiguration(config) ?? base
        configured.isTemplate = true
        return configured
    }

    static func iconAndWeatherImage(day: Int, symbolName: String) -> NSImage {
        let calendar = dynamicCalendarIcon(day: day)
        let weather = weatherSymbol(named: symbolName)
        let width: CGFloat = weather == nil ? 18 : 37
        let image = NSImage(size: NSSize(width: width, height: 18), flipped: true) { _ in
            calendar.draw(in: NSRect(x: 0, y: 0, width: 18, height: 18), from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            if let weather {
                let s = weather.size
                let maxW: CGFloat = 16
                let maxH: CGFloat = 15
                let scale = min(maxW / max(1, s.width), maxH / max(1, s.height))
                let drawW = s.width * scale
                let drawH = s.height * scale
                let rect = NSRect(
                    x: 21 + (maxW - drawW) / 2,
                    y: (18 - drawH) / 2,
                    width: drawW,
                    height: drawH
                )
                weather.draw(in: rect, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
            }
            return true
        }
        image.isTemplate = true
        return image
    }

    private static func drawCalendarFrame(in ctx: CGContext) {
        let body = CGRect(x: 1.6, y: 3.5, width: 14.8, height: 13.0)
        let ringXs: [CGFloat] = [5.1, 9.0, 12.9]

        ctx.saveGState()
        ctx.setStrokeColor(NSColor.black.cgColor)
        ctx.setLineWidth(1.25)
        let path = CGPath(roundedRect: body, cornerWidth: 2.6, cornerHeight: 2.6, transform: nil)
        ctx.addPath(path)
        ctx.strokePath()

        // Punch clean notches along the top edge so the 3 rings thread crisply through the paper.
        ctx.setBlendMode(.clear)
        for rx in ringXs {
            ctx.fill(CGRect(x: rx - 1.25, y: 2.6, width: 2.5, height: 1.9))
        }

        // Draw 3 top binding rings.
        ctx.setBlendMode(.normal)
        ctx.setStrokeColor(NSColor.black.cgColor)
        ctx.setLineWidth(1.3)
        ctx.setLineCap(.round)
        for rx in ringXs {
            ctx.move(to: CGPoint(x: rx, y: 1.35))
            ctx.addLine(to: CGPoint(x: rx, y: 4.55))
        }
        ctx.strokePath()
        ctx.restoreGState()
    }
}
