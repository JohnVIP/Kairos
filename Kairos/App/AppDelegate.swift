import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var desktop: DesktopWindowController?
    private var statusItem: NSStatusItem?
    private var dayTimer: Timer?
    private var newsTimer: Timer?
    private var scheduledRefreshInterval: TimeInterval?
    private var reconcileAfterTurn = false
    private var preferences: PreferencesWindowController?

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
        installStatusItem()
        installMainMenu()
        observeCalendar()
        observeNews()
        observeWeather()
        NotificationCenter.default.addObserver(self, selector: #selector(settingsChanged), name: .kairosSettingsDidChange, object: nil)
        NSApp.activate(ignoringOtherApps: false)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showCalendar()
        return true
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func makeContextMenu() -> NSMenu {
        let menu = NSMenu()
        menu.addItem(withTitle: "回到今天", action: #selector(goToday), keyEquivalent: "")
        menu.addItem(withTitle: "前往日期…", action: #selector(goToDate), keyEquivalent: "")
        menu.addItem(withTitle: "刷新每日 AI 事件", action: #selector(refreshNews), keyEquivalent: "")
        menu.addItem(withTitle: "刷新天气", action: #selector(refreshWeather), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: desktop?.mode == .desktop ? "切换到窗口模式" : "固定到桌面", action: #selector(toggleMode), keyEquivalent: "")
        menu.addItem(withTitle: desktop?.locked == true ? "解锁位置" : "锁定位置", action: #selector(toggleLock), keyEquivalent: "")
        menu.addItem(withTitle: "移动位置", action: #selector(enableMove), keyEquivalent: "")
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
        menu.addItem(withTitle: "偏好设置…", action: #selector(openPreferences), keyEquivalent: ",")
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

    private func installStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "知时"
        item.menu = makeContextMenu()
        statusItem = item
    }

    private func installMainMenu() {
        let main = NSMenu()
        let appItem = NSMenuItem()
        appItem.submenu = makeContextMenu()
        main.addItem(appItem)
        NSApp.mainMenu = main
    }

    private func observeCalendar() {
        NotificationCenter.default.addObserver(self, selector: #selector(dayChanged), name: .NSCalendarDayChanged, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(dayChanged), name: NSWorkspace.didWakeNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(refreshAfterWake), name: NSWorkspace.didWakeNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(dayChanged), name: .NSSystemClockDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(timeZoneChanged), name: .NSSystemTimeZoneDidChange, object: nil)
        desktop?.scene.onTurnIdle = { [weak self] in
            guard let self, self.reconcileAfterTurn else { return }
            self.reconcileAfterTurn = false
            self.dayChanged()
        }
        dayTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: true) { [weak self] _ in
            self?.dayChanged()
        }
    }

    @objc private func dayChanged() {
        guard let desktop else { return }
        let follow = desktop.store.mode == .follow
        let previousToday = desktop.store.today
        let previousViewing = desktop.store.viewingDay
        let changed = desktop.store.reconcileToday()
        if changed {
            NewsRepository.shared.refresh()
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
        statusItem?.menu = makeContextMenu()
    }

    private func observeNews() {
        NewsRepository.shared.onChange = { [weak self] in
            guard let scene = self?.desktop?.scene, scene.engine.isIdle else { return }
            scene.refreshStatic()
        }
        NewsRepository.shared.refresh()
        scheduleNewsTimer()
    }

    private func observeWeather() {
        WeatherRepository.shared.onChange = { [weak self] in
            guard let scene = self?.desktop?.scene, scene.engine.isIdle else { return }
            scene.refreshStatic()
        }
        WeatherRepository.shared.refresh()
    }

    private func scheduleNewsTimer() {
        let interval = SettingsStore.shared.refreshInterval.seconds
        guard interval != scheduledRefreshInterval else { return }
        scheduledRefreshInterval = interval
        newsTimer?.invalidate()
        newsTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { _ in
            NewsRepository.shared.refresh()
            WeatherRepository.shared.refresh()
        }
    }

    @objc private func settingsChanged() {
        scheduleNewsTimer()
        statusItem?.menu = makeContextMenu()
        installMainMenu()
    }

    @objc private func refreshNews() {
        NewsRepository.shared.refresh(force: true)
    }

    @objc private func refreshWeather() {
        WeatherRepository.shared.refresh(force: true)
    }

    @objc private func timeZoneChanged() {
        desktop?.scene.interruptTurn()
        PaperPainter.clearCache()
        dayChanged()
        desktop?.scene.refreshStatic()
        NewsRepository.shared.refresh()
        WeatherRepository.shared.refresh(force: true)
    }

    @objc private func refreshAfterWake() {
        NewsRepository.shared.refresh()
        WeatherRepository.shared.refresh()
    }

    @objc private func goToday() { desktop?.scene.goToday() }

    @objc private func goToDate() {
        let alert = NSAlert()
        alert.messageText = "前往日期"
        alert.informativeText = "选择要翻到的日期。跨越多日时直接过渡，不逐页补播。"
        let picker = NSDatePicker(frame: NSRect(x: 0, y: 0, width: 240, height: 28))
        picker.datePickerStyle = .textFieldAndStepper
        picker.datePickerElements = .yearMonthDay
        picker.dateValue = desktop?.store.viewingDay.noonDate() ?? Date()
        alert.accessoryView = picker
        alert.addButton(withTitle: "前往")
        alert.addButton(withTitle: "取消")
        if alert.runModal() == .alertFirstButtonReturn {
            let day = CivilDate.today(now: picker.dateValue)
            desktop?.scene.jump(to: day)
        }
    }

    @objc private func toggleMode() {
        desktop?.toggleMode()
        showCalendar()
    }

    @objc private func toggleLock() {
        desktop?.toggleLock()
        statusItem?.menu = makeContextMenu()
    }

    @objc private func enableMove() {
        if desktop?.locked == true {
            desktop?.toggleLock()
        }
        desktop?.scene.movingCalendar = true
        desktop?.window?.makeKeyAndOrderFront(nil)
        statusItem?.menu = makeContextMenu()
        let alert = NSAlert()
        alert.messageText = "移动台历"
        alert.informativeText = "直接拖动纸页或线圈来移动台历。平时可拖动线圈移动，锁定位置后仍可翻页。"
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }

    @objc private func changeSize(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let size = CalendarSize(rawValue: raw) else { return }
        desktop?.setSize(size)
        statusItem?.menu = makeContextMenu()
    }

    @objc private func changeAppearance(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String, let appearance = AppearancePreference(rawValue: raw) else { return }
        SettingsStore.shared.appearance = appearance
        statusItem?.menu = makeContextMenu()
    }

    @objc func openPreferences() {
        guard let desktop else { return }
        if preferences == nil {
            preferences = PreferencesWindowController(desktop: desktop)
        }
        preferences?.show()
    }

    @objc private func showHelp() {
        let alert = NSAlert()
        alert.messageText = "知时使用说明"
        alert.informativeText = """
        打开后只显示一本台历。在纸页下部向上或向左拖动、或双指滑动，翻到下一天；反向操作回到上一天。
        点击底部事件卡查看摘要和原始来源。双击大日期或按 Home 回到今天。方向键前后翻页。
        右键或菜单栏可以前往日期、切换纸色、校准尺寸和打开偏好设置。
        事件来源目前只用于个人验证。公开聚合未开启，UN News 的公开再分发尚未核清。
        """
        alert.addButton(withTitle: "知道了")
        alert.runModal()
    }

    @objc private func hideCalendar() {
        desktop?.hideCalendar()
        statusItem?.menu = makeContextMenu()
        installMainMenu()
    }

    @objc private func showCalendar() {
        dayChanged()
        desktop?.showCalendar()
        statusItem?.menu = makeContextMenu()
        installMainMenu()
    }
    @objc private func quit() { NSApp.terminate(nil) }
}
