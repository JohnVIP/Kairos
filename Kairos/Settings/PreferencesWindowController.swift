import AppKit

@MainActor
final class PreferencesWindowController: NSWindowController, NSTextFieldDelegate, NSWindowDelegate {
    private var searchTask: Task<Void, Never>?
    private let searchButton = NSButton(title: "搜索城市", target: nil, action: nil)
    private let cityFeedback = NSTextField(wrappingLabelWithString: "")
    private let desktop: DesktopWindowController
    private let festivalToggle = NSSwitch()
    private let sizePopup = NSPopUpButton()
    private let bottomCardPopup = NSPopUpButton()
    private let statusBarPopup = NSPopUpButton()
    private let statusBarHintLabel = NSTextField(wrappingLabelWithString: "")
    private let weekPopup = NSPopUpButton()
    private let refreshPopup = NSPopUpButton()
    private let weatherModePopup = NSPopUpButton()
    private let temperaturePopup = NSPopUpButton()
    private let cityField = NSTextField(string: "")
    private let cityStatusLabel = NSTextField(wrappingLabelWithString: "")
    private let loginToggle = NSSwitch()
    private let measuredField = NSTextField(string: "")
    private let scaleLabel = NSTextField(wrappingLabelWithString: "")
    private let estimateLabel = NSTextField(wrappingLabelWithString: "")
    private let motionLabel = NSTextField(wrappingLabelWithString: "")
    private let calibrationFeedback = NSTextField(wrappingLabelWithString: "")
    private let loginFeedback = NSTextField(wrappingLabelWithString: "")
    private let autoUpdateToggle = NSSwitch()
    private let updateStatus = NSTextField(wrappingLabelWithString: "")
    private lazy var updateButton = NSButton(title: "检查更新", target: self, action: #selector(updateAction))
    private lazy var releaseButton = NSButton(title: "发行记录", target: self, action: #selector(openReleases))
    private let sourceLabel = NSTextField(wrappingLabelWithString: "")

    private var wrappingLabels: [NSTextField] {
        [statusBarHintLabel, scaleLabel, estimateLabel, motionLabel, calibrationFeedback, loginFeedback, updateStatus, sourceLabel, cityStatusLabel, cityFeedback]
    }

    init(desktop: DesktopWindowController) {
        self.desktop = desktop
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 708, height: 536),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "知时偏好设置"
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 650, height: 398)
        window.contentMaxSize = NSSize(width: 860, height: 720)
        super.init(window: window)
        window.delegate = self
        window.contentView = buildContent()
        reload()
        NotificationCenter.default.addObserver(self, selector: #selector(updateStatusChanged), name: .kairosUpdateDidChange, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(weatherUpdated), name: .kairosWeatherDidChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func weatherUpdated() {
        updateCityStatusLabel()
        fitContent()
    }

    func show(focusCity: Bool = false, focusUpdates: Bool = false) {
        loginFeedback.stringValue = ""
        loginFeedback.isHidden = true
        if let window, let screen = window.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            var frame = window.frame
            frame.size.height = min(frame.size.height, visible.height - 24)
            frame.size.width = min(max(frame.size.width, 650), visible.width - 24)
            window.setFrame(frame, display: true)
        }
        if window?.isVisible != true { window?.center() }
        select(focusUpdates ? .menu : (focusCity ? .weather : page))
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if focusCity {
            cityField.scrollToVisible(cityField.bounds.insetBy(dx: 0, dy: -100))
            window?.makeFirstResponder(cityField)
            cityField.selectText(nil)
        } else if focusUpdates {
            updateButton.scrollToVisible(updateButton.bounds.insetBy(dx: 0, dy: -18))
            window?.makeFirstResponder(updateButton)
        } else {
            window?.makeFirstResponder(nil)
        }
    }

    @objc private func updateStatusChanged() {
        if page == .menu { fitContent() }
    }

    @objc private func updateAction() { SoftwareUpdates.shared.performPrimaryAction() }

    @objc private func toggleAutoUpdates() {
        SoftwareUpdates.shared.automaticallyDownloads = autoUpdateToggle.state == .on
    }

    @objc private func openReleases() {
        if let url = URL(string: "https://github.com/JohnVIP/Kairos/releases/latest") {
            NSWorkspace.shared.open(url)
        }
    }

    private enum Page: Int, CaseIterable {
        case appearance, calendar, weather, menu, calibration
        var name: String { ["外观与纸面", "日历与内容", "天气", "菜单栏与启动", "尺寸校准"][rawValue] }
        var symbol: String { ["paintpalette", "calendar", "cloud.sun", "menubar.rectangle", "ruler"][rawValue] }
        var hint: String {
            ["选择台历的纸色和大小，更改会立即显示在桌面上。",
             "设置每周的第一天，以及纸页下方显示的内容。",
             "选择天气来源和温度单位，台历和菜单栏会同步更新。",
             "选择菜单栏中的知时样式和启动方式。",
             "每台显示器单独保存校准结果。测量时请勿计入两侧阴影。"][rawValue]
        }
    }

    private var page = Page.appearance
    private let sidebar = PreferenceCanvas()
    private let scroll = NSScrollView()
    private let settingsDocument = PreferenceCanvas()
    private var navigation = [PreferenceButton]()
    private var samples = [PreferenceButton]()
    private var labels = [String: NSTextField]()
    private let menuIcon = NSImageView()
    private let theatreToggle = NSSwitch()
    private lazy var calibrateButton = NSButton(title: "校准纸宽", target: self, action: #selector(calibrate))
    private lazy var clearButton = NSButton(title: "清除本屏校准", target: self, action: #selector(clearCalibration))
    private lazy var cacheButton = NSButton(title: "清理 AI 事件缓存…", target: self, action: #selector(clearNewsCache))

    private func buildContent() -> NSView {
        let root = PreferenceCanvas(frame: CGRect(x: 0, y: 0, width: 708, height: 536))
        sidebar.sidebar = true
        sidebar.frame = CGRect(x: 0, y: 0, width: 178, height: root.bounds.height)
        sidebar.autoresizingMask = [.height]
        root.addSubview(sidebar)
        let logo = NSImageView(image: NSApp.applicationIconImage)
        logo.frame = CGRect(x: 16, y: 20, width: 48, height: 48)
        sidebar.addSubview(logo)
        let brand = NSTextField(labelWithString: "知时")
        brand.font = NSFont(name: "Songti SC Bold", size: 21) ?? .boldSystemFont(ofSize: 20)
        brand.frame = CGRect(x: 70, y: 21, width: 90, height: 27)
        sidebar.addSubview(brand)
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let detail = NSTextField(labelWithString: "Kairos  \(version)")
        detail.font = .systemFont(ofSize: 11, weight: .medium)
        detail.textColor = .secondaryLabelColor
        detail.frame = CGRect(x: 70, y: 48, width: 102, height: 17)
        sidebar.addSubview(detail)
        for item in Page.allCases {
            let button = PreferenceButton(title: item.name, target: self, action: #selector(navigate(_:)))
            button.isBordered = false
            button.image = NSImage(systemSymbolName: item.symbol, accessibilityDescription: nil)
            button.tag = item.rawValue
            button.setAccessibilityLabel(item.name)
            button.frame = CGRect(x: 12, y: 94 + item.rawValue*43, width: 154, height: 38)
            sidebar.addSubview(button)
            navigation.append(button)
        }
        scroll.frame = CGRect(x: 178, y: 0, width: 530, height: root.bounds.height)
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        root.addSubview(scroll)
        scroll.documentView = settingsDocument

        for (index, mode) in AppearancePreference.allCases.enumerated() {
            let button = PreferenceButton(title: mode.title, target: self, action: #selector(selectPaper(_:)))
            button.paper = true
            button.tag = index
            button.isBordered = false
            button.setAccessibilityLabel("纸色，\(mode.title)")
            samples.append(button)
        }
        autoUpdateToggle.target = self
        autoUpdateToggle.action = #selector(toggleAutoUpdates)
        theatreToggle.target = self
        theatreToggle.action = #selector(toggleTheatre)
        theatreToggle.setAccessibilityLabel("翻页小剧场")
        festivalToggle.setAccessibilityLabel("节日使用特别纸色")
        loginToggle.setAccessibilityLabel("登录时打开知时")

        sizePopup.addItems(withTitles: CalendarSize.allCases.map(\.title))
        bottomCardPopup.addItems(withTitles: ["每日待办与日签", "每日 AI 事件"])
        statusBarPopup.addItems(withTitles: StatusBarDisplayStyle.allCases.map(\.title))
        statusBarPopup.setAccessibilityLabel("状态栏显示")
        weekPopup.addItems(withTitles: WeekStart.allCases.map(\.title))
        refreshPopup.addItems(withTitles: RefreshInterval.allCases.map(\.title))
        temperaturePopup.addItems(withTitles: TemperatureUnit.allCases.map(\.title))
        [sizePopup, bottomCardPopup, statusBarPopup, weekPopup, refreshPopup, temperaturePopup].forEach {
            $0.target = self
            $0.action = #selector(changed)
        }
        festivalToggle.target = self
        festivalToggle.action = #selector(changed)
        loginToggle.target = self
        loginToggle.action = #selector(toggleLogin)

        cityField.placeholderString = "如 杭州、上海、Tokyo"
        cityField.delegate = self
        cityField.setAccessibilityLabel("天气城市")
        searchButton.target = self
        searchButton.action = #selector(searchCity)
        weatherModePopup.addItems(withTitles: WeatherMode.allCases.map(\.title))
        weatherModePopup.target = self
        weatherModePopup.action = #selector(changeWeatherMode)
        measuredField.placeholderString = "例如 105"
        measuredField.delegate = self
        measuredField.setAccessibilityLabel("实测纸宽（毫米）")
        for label in wrappingLabels {
            label.font = .systemFont(ofSize: 12)
            label.textColor = .secondaryLabelColor
            label.maximumNumberOfLines = 0
        }
        [statusBarHintLabel, cityFeedback, calibrationFeedback, loginFeedback].forEach { $0.isHidden = true }
        return root
    }

    @objc private func navigate(_ sender: NSButton) {
        guard let next = Page(rawValue: sender.tag) else { return }
        select(next)
    }

    private func select(_ next: Page) {
        if page != next {
            window?.makeFirstResponder(nil)
            if page == .weather { cancelSearch() }
            page = next
        }
        reload()
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
        window?.recalculateKeyViewLoop()
    }

    @objc private func selectPaper(_ sender: NSButton) {
        SettingsStore.shared.appearance = AppearancePreference.allCases[sender.tag]
        reload()
    }

    @objc private func toggleTheatre() {
        SettingsStore.shared.theatreEnabled = theatreToggle.state == .on
    }

    private func fitContent() {
        let doc = settingsDocument
        let width = max(430, scroll.contentSize.width)
        let inner = width - 60
        var y: CGFloat = 25
        var start: CGFloat = 0
        var visible = Set<ObjectIdentifier>()
        doc.groups = []
        doc.rules = []
        for button in navigation { button.selected = button.tag == page.rawValue }

        func place(_ view: NSView, _ x: CGFloat, _ top: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            if view.superview == nil { doc.addSubview(view) }
            visible.insert(ObjectIdentifier(view))
            view.frame = CGRect(x: x, y: top, width: w, height: h).integral
        }
        func label(_ text: String, key: String? = nil, size: CGFloat = 13, bold: Bool = false) -> NSTextField {
            let id = key ?? text
            let field = labels[id] ?? NSTextField(labelWithString: "")
            labels[id] = field
            field.stringValue = text
            field.font = .systemFont(ofSize: size, weight: bold ? .semibold : .regular)
            field.textColor = size < 13 ? .secondaryLabelColor : .labelColor
            return field
        }
        func begin(_ title: String) {
            place(label(title, bold: true), 31, y, inner, 20)
            y += 27
            start = y
        }
        func finish() {
            doc.groups.append(CGRect(x: 30, y: start, width: inner, height: y-start))
            y += 21
        }
        func line() {
            if y > start { doc.rules.append(CGRect(x: 46, y: y, width: inner-32, height: 0.6)) }
        }
        func row(_ name: String, _ control: NSControl) {
            line()
            let w: CGFloat = control is NSSwitch ? 46 : min(inner-165, max(122, control.fittingSize.width + 10))
            let h: CGFloat = control is NSSwitch ? 24 : 28
            place(label(name), 46, y+14, inner-w-42, 20)
            place(control, width-46-w, y+(46-h)/2, w, h)
            control.setAccessibilityLabel(name)
            y += 46
        }
        func note(_ field: NSTextField, inline: Bool = true) {
            guard !field.stringValue.isEmpty else { return }
            let w = inner - 32
            field.preferredMaxLayoutWidth = w
            let h = ceil(field.cell?.cellSize(forBounds: CGRect(x: 0,y: 0,width: w,height: 2000)).height ?? 18)
            if !inline { y += 14 }
            place(field, 46, y, w, h+2)
            y += h+15
        }
        place(label(page.name, key: "heading", size: 23, bold: true), 30, y, inner, 33)
        place(label(page.hint, key: "hint", size: 12), 31, y+38, inner, 21)
        y += 79
        switch page {
        case .appearance:
            let w = floor((inner-20)/3)
            for button in samples {
                button.selected = button.tag == AppearancePreference.allCases.firstIndex(of: SettingsStore.shared.appearance)
                place(button, 30 + CGFloat(button.tag)*(w+10), y, w, 121)
            }
            y += 140
            begin("台历")
            row("纸张大小", sizePopup)
            row("节日使用特别纸色", festivalToggle)
            row("翻页小剧场", theatreToggle)
            finish()
            note(motionLabel)
        case .calendar:
            begin("日期与卡片")
            row("每周开始于", weekPopup)
            row("底部卡片", bottomCardPopup)
            if refreshPopup.isEnabled { row("AI 事件刷新", refreshPopup) }
            finish()
            begin("每日 AI 事件")
            note(sourceLabel, inline: false)
            for project in AIReleaseProject.allCases {
                line()
                place(label(project.projectName, bold: true), 46, y+10, 110, 19)
                place(label(project.description, size: 12), 152, y+11, width-190, 19)
                y += 38
            }
            line()
            place(cacheButton, 42, y+9, 160, 30)
            y += 48
            finish()
        case .weather:
            begin("天气显示")
            row("显示方式", weatherModePopup)
            row("温度单位", temperaturePopup)
            finish()
            begin("天气城市")
            note(cityStatusLabel, inline: false)
            place(cityField, 46, y, inner-136, 25)
            place(searchButton, width-140, y-2, 96, 29)
            y += 41
            note(cityFeedback)
            finish()
        case .menu:
            begin("菜单栏")
            let settings = SettingsStore.shared
            let today = CivilDate.today()
            let preview = StatusBarPresenter.content(style: settings.statusBarStyle, today: today,
                weatherState: WeatherRepository.shared.state(for: today, today: today),
                temperatureUnit: settings.temperatureUnit, festivalEnabled: settings.festivalEnabled)
            place(label("当前预览"), 46, y+15, 100, 20)
            let value = label(preview.title, key: "menuValue", bold: true)
            let textWidth = preview.title.isEmpty ? 0 : ceil(value.fittingSize.width)
            if textWidth > 0 { place(value, width-48-textWidth, y+15, textWidth, 20) }
            if let icon = preview.image {
                menuIcon.image = icon
                menuIcon.contentTintColor = .labelColor
                menuIcon.setAccessibilityLabel(preview.accessibilityLabel)
                place(menuIcon, width-52-textWidth-icon.size.width, y+12, icon.size.width, 22)
            }
            y += 46
            row("显示样式", statusBarPopup)
            note(statusBarHintLabel)
            finish()
            begin("启动")
            row("登录时打开知时", loginToggle)
            note(loginFeedback)
            finish()
            begin("软件更新")
            let updates = SoftwareUpdates.shared
            autoUpdateToggle.state = updates.automaticallyDownloads ? .on : .off
            row("自动下载新版安装包", autoUpdateToggle)
            updateStatus.stringValue = updates.statusText
            note(updateStatus)
            updateButton.isEnabled = true
            switch updates.state {
            case .checking, .downloading, .installing:
                updateButton.isEnabled = false
                updateButton.title = "处理中…"
            case .installReady:
                updateButton.title = "安装并重启"
            case .ready:
                updateButton.title = "在 Finder 中显示"
            case .available, .failed(.some, _):
                updateButton.title = "下载安装包"
            default:
                updateButton.title = "检查更新"
            }
            line()
            place(updateButton, 42, y+9, 148, 30)
            place(releaseButton, 196, y+9, 88, 30)
            y += 48
            finish()
        case .calibration:
            begin("当前显示器")
            note(scaleLabel, inline: false)
            note(estimateLabel)
            finish()
            begin("纸宽校准")
            place(label("实测纸宽（毫米）"), 46, y+18, 136, 21)
            place(measuredField, width-260, y+15, 111, 25)
            place(calibrateButton, width-140, y+12, 96, 30)
            y += 55
            note(calibrationFeedback)
            line()
            place(clearButton, 42, y+9, 130, 30)
            y += 48
            finish()
        }
        for view in doc.subviews {
            let hidden = !visible.contains(ObjectIdentifier(view))
            if view.isHidden != hidden { view.isHidden = hidden }
        }
        doc.setFrameSize(NSSize(width: width, height: max(scroll.contentSize.height, y+12)))
        doc.needsDisplay = true
    }


    private func reload() {
        let settings = SettingsStore.shared
        theatreToggle.state = settings.theatreEnabled ? .on : .off
        sizePopup.selectItem(at: CalendarSize.allCases.firstIndex(of: settings.size) ?? 1)
        bottomCardPopup.selectItem(at: BottomCardMode.allCases.firstIndex(of: settings.bottomCardMode) ?? 0)
        statusBarPopup.selectItem(at: StatusBarDisplayStyle.allCases.firstIndex(of: settings.statusBarStyle) ?? 0)
        updateStatusBarHint()
        weekPopup.selectItem(at: WeekStart.allCases.firstIndex(of: settings.weekStart) ?? 0)
        refreshPopup.selectItem(at: RefreshInterval.allCases.firstIndex(of: settings.refreshInterval) ?? 1)
        refreshPopup.isEnabled = settings.bottomCardMode == .aiEvents
        temperaturePopup.selectItem(at: TemperatureUnit.allCases.firstIndex(of: settings.temperatureUnit) ?? 0)
        updateCityStatusLabel()
        festivalToggle.state = settings.festivalEnabled ? .on : .off
        loginToggle.state = LaunchAtLogin.isEnabled ? .on : .off
        scaleLabel.stringValue = desktop.scaleSummary()
        if let calibration = SettingsStore.shared.calibration(for: desktop.currentDisplayID) {
            let estimated = desktop.currentPaperWidthPoints / calibration.pointsPerMillimeter
            estimateLabel.stringValue = String(format: "按本屏校准，当前纸宽约 %.1f mm。", estimated)
        } else if let screen = desktop.window?.screen ?? NSScreen.main,
                  let ppm = CalendarLayout.estimatedPointsPerMillimeter(screen: screen) {
            let estimated = desktop.currentPaperWidthPoints / ppm
            estimateLabel.stringValue = String(format: "系统估算纸宽约 %.1f mm，请以实测为准。", estimated)
        } else {
            estimateLabel.stringValue = "当前屏幕没有可用的物理尺寸，请用尺子测量纸宽后再校准。"
        }
        motionLabel.stringValue = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? "系统已开启减少动态效果：翻页改为即时切换。"
            : "翻页动画跟随系统的「减少动态效果」设置。"
        sourceLabel.stringValue = SourceCatalog.summary
        calibrationFeedback.stringValue = ""
        calibrationFeedback.isHidden = true
        fitContent()
    }

    func windowDidResize(_ notification: Notification) {
        fitContent()
    }

    private func updateCityStatusLabel() {
        let settings = SettingsStore.shared
        let mode = settings.weatherMode ?? .hidden
        weatherModePopup.selectItem(at: WeatherMode.allCases.firstIndex(of: mode) ?? 0)
        temperaturePopup.isEnabled = mode != .hidden
        if mode == .hidden {
            cityStatusLabel.stringValue = "天气已隐藏。搜索并确认城市可恢复显示。"
        } else if let custom = settings.weatherLocation {
            cityStatusLabel.stringValue = "当前天气城市：\(custom.fullLabel)（已手动指定）"
        } else if let auto = WeatherRepository.shared.activeLocation {
            cityStatusLabel.stringValue = "当前天气城市：\(auto.fullLabel)（自动定位）"
        } else {
            cityStatusLabel.stringValue = mode == .manual ? "请搜索并选择一个城市。" : "正在确定天气城市。"
        }
        updateStatusBarHint()
    }

    private func updateStatusBarHint() {
        let settings = SettingsStore.shared
        let style = settings.statusBarStyle
        guard style.usesWeather else {
            statusBarHintLabel.stringValue = ""
            return
        }
        let today = CivilDate.today()
        let weatherUnready: Bool
        if case .available = WeatherRepository.shared.state(for: today, today: today) {
            weatherUnready = false
        } else {
            weatherUnready = true
        }
        if weatherUnready {
            statusBarHintLabel.stringValue = "天气暂不可用，菜单栏先显示动态日历图标。"
            statusBarHintLabel.isHidden = false
        } else {
            statusBarHintLabel.stringValue = ""
            statusBarHintLabel.isHidden = true
        }
    }

    @objc private func changed(_ sender: NSControl) {
        let settings = SettingsStore.shared
        if sender === festivalToggle {
            settings.festivalEnabled = festivalToggle.state == .on
        } else if let menu = sender as? NSPopUpButton, menu.indexOfSelectedItem >= 0 {
            let i = menu.indexOfSelectedItem
            switch menu {
            case sizePopup: settings.size = CalendarSize.allCases[i]
            case bottomCardPopup: settings.bottomCardMode = BottomCardMode.allCases[i]
            case statusBarPopup: settings.statusBarStyle = StatusBarDisplayStyle.allCases[i]
            case weekPopup: settings.weekStart = WeekStart.allCases[i]
            case refreshPopup: settings.refreshInterval = RefreshInterval.allCases[i]
            case temperaturePopup: settings.temperatureUnit = TemperatureUnit.allCases[i]
            default: return
            }
        }
        reload()
    }

    func windowWillClose(_ notification: Notification) { cancelSearch() }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard commandSelector == #selector(NSResponder.insertNewline(_:)), !textView.hasMarkedText() else { return false }
        if control === cityField {
            if searchButton.isEnabled { searchCity() }
            return true
        }
        if control === measuredField {
            calibrate()
            return true
        }
        return false
    }

    func controlTextDidChange(_ notification: Notification) {
        guard let field = notification.object as? NSTextField else { return }
        if field === cityField {
            cancelSearch()
        } else if field === measuredField, !calibrationFeedback.stringValue.isEmpty {
            showFeedback("", in: calibrationFeedback)
        }
    }

    private func cancelSearch() {
        searchTask?.cancel()
        searchTask = nil
        searchButton.isEnabled = true
        if !cityFeedback.stringValue.isEmpty { cityMessage("") }
    }

    private func cityMessage(_ message: String) {
        showFeedback(message, in: cityFeedback)
    }

    private func showFeedback(_ message: String, in label: NSTextField) {
        label.stringValue = message
        label.isHidden = message.isEmpty
        fitContent()
        if !message.isEmpty {
            label.scrollToVisible(label.bounds.insetBy(dx: 0, dy: -6))
        }
    }

    @objc private func searchCity() {
        cancelSearch()
        let query = cityField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            cityMessage("请输入城市名。")
            cityField.selectText(nil)
            return
        }
        searchButton.isEnabled = false
        cityMessage("正在查找城市…")
        searchTask = Task { @MainActor [weak self] in
            do {
                let matches = try await WeatherRepository.shared.searchCities(query: query)
                guard !Task.isCancelled, let self, let window = self.window, window.isVisible else { return }
                self.searchButton.isEnabled = true
                guard !matches.isEmpty else {
                    self.cityMessage("没有找到城市，请换用更完整的地名或英文名。")
                    return
                }
                let picker = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 290, height: 28))
                for match in matches {
                    picker.menu?.addItem(withTitle: match.fullLabel, action: nil, keyEquivalent: "")
                }
                picker.selectItem(at: 0)
                let alert = NSAlert()
                alert.messageText = "选择天气城市"
                alert.informativeText = "找到 \(matches.count) 个结果，请核对地区。"
                alert.accessoryView = picker
                alert.addButton(withTitle: "使用这个城市")
                alert.addButton(withTitle: "取消")
                self.cityMessage("")
                alert.beginSheetModal(for: window) { [weak self] response in
                    guard let self, response == .alertFirstButtonReturn,
                          matches.indices.contains(picker.indexOfSelectedItem) else { return }
                    let city = matches[picker.indexOfSelectedItem]
                    WeatherRepository.shared.setLocation(city)
                    self.cityField.stringValue = ""
                    self.updateCityStatusLabel()
                    self.cityMessage("已选择\(city.displayName)。")
                }
            } catch {
                guard !Task.isCancelled, let self else { return }
                self.searchButton.isEnabled = true
                self.cityMessage("城市查询失败，请检查网络后重试。")
            }
        }
    }

    @objc private func changeWeatherMode() {
        guard WeatherMode.allCases.indices.contains(weatherModePopup.indexOfSelectedItem) else { return }
        let mode = WeatherMode.allCases[weatherModePopup.indexOfSelectedItem]
        guard mode != SettingsStore.shared.weatherMode else { return }
        cancelSearch()
        WeatherRepository.shared.configure(mode)
        updateCityStatusLabel()
        fitContent()
        if mode == .manual { cityField.selectText(nil) }
    }

    @objc private func toggleLogin() {
        let requested = loginToggle.state == .on
        let error = LaunchAtLogin.setEnabled(requested)
        let enabled = LaunchAtLogin.isEnabled
        loginToggle.state = enabled ? .on : .off
        if let error {
            showFeedback("无法更新登录项：\(error)", in: loginFeedback)
        } else if requested != enabled {
            showFeedback("登录项尚未生效，请在「系统设置」的「登录项」中确认。", in: loginFeedback)
        } else {
            showFeedback(enabled ? "已开启登录时打开。" : "已关闭登录时打开。", in: loginFeedback)
        }
    }

    @objc private func calibrate() {
        let input = measuredField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            .applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? ""
        let decimal = input.replacingOccurrences(of: Locale.current.decimalSeparator ?? ".", with: ".")
        guard decimal.allSatisfy({ $0.isNumber || $0 == "." }),
              let measured = Double(decimal), measured.isFinite, measured > 20, measured <= 1000 else {
            showFeedback("请输入大于 20 且不超过 1000 的毫米数，例如 105.5。", in: calibrationFeedback)
            measuredField.selectText(nil)
            return
        }
        guard desktop.calibrateCurrentDisplay(measuredWidthMM: CGFloat(measured)) else {
            showFeedback("无法读取当前纸宽，请显示桌面日历后重试。", in: calibrationFeedback)
            return
        }
        measuredField.stringValue = ""
        reload()
        showFeedback("已按测量宽度保存本屏校准。", in: calibrationFeedback)
    }

    @objc private func clearCalibration() {
        desktop.clearCurrentCalibration()
        measuredField.stringValue = ""
        reload()
        showFeedback("已清除本屏校准。", in: calibrationFeedback)
    }

    @objc private func clearNewsCache() {
        guard let window else { return }
        let alert = NSAlert()
        alert.messageText = "清理 AI 事件缓存？"
        alert.informativeText = "将重新获取近期发行记录。较早的历史记录可能无法恢复。"
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "清理并重新获取")
        alert.beginSheetModal(for: window) { response in
            guard response == .alertSecondButtonReturn else { return }
            NewsRepository.shared.clearCache()
            (NSApp.delegate as? AppDelegate)?.refreshNews()
        }
    }
}

private extension NSView {
    var night: Bool { effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua }
    var jade: NSColor { night ? NSColor(hex: 0x9bd7be) : NSColor(hex: 0x246850) }
}

private final class PreferenceCanvas: NSView {
    override var isFlipped: Bool { true }
    var groups = [CGRect]()
    var rules = [CGRect]()
    var sidebar = false

    override func draw(_ dirtyRect: NSRect) {
        if sidebar {
            NSColor(hex: night ? 0x202c29 : 0xe6efea).setFill()
            bounds.fill()
            guard let ctx = NSGraphicsContext.current?.cgContext else { return }
            ctx.saveGState()
            let scale = bounds.width / 340
            ctx.translateBy(x: 0, y: bounds.height - 94 * scale)
            ctx.scaleBy(x: scale, y: scale)
            ctx.clip(to: CGRect(x: 0, y: 0, width: 340, height: 94))
            let art = TheatreLandscape(month: 3, dark: night, c: ctx)
            art.plate(foreground: false)
            art.oval(117, 24, 15, 15, 0xe88a58)
            art.plate(foreground: true)
            ctx.restoreGState()
            return
        }
        NSColor(hex: night ? 0x232625 : 0xf6f7f5).setFill()
        bounds.fill()
        for r in groups {
            let path = NSBezierPath(roundedRect: r, xRadius: 13, yRadius: 13)
            NSColor(hex: night ? 0x303332 : 0xffffff).setFill()
            path.fill()
            NSColor.labelColor.withAlphaComponent(0.09).setStroke()
            path.lineWidth = 0.8
            path.stroke()
        }
        NSColor.separatorColor.withAlphaComponent(0.22).setFill()
        rules.forEach { $0.fill() }
    }
}

private final class PreferenceButton: NSButton {
    var paper = false
    var selected = false {
        didSet { needsDisplay = true; setAccessibilityValue(selected ? 1 : 0) }
    }
    override var isFlipped: Bool { true }
    override func draw(_ dirtyRect: NSRect) {
        let r = bounds.insetBy(dx: 1, dy: 1)
        let path = NSBezierPath(roundedRect: r, xRadius: paper ? 12 : 8, yRadius: paper ? 12 : 8)
        if selected || isHighlighted || paper {
            let tint = selected || isHighlighted ? jade.withAlphaComponent(isHighlighted ? 0.25 : 0.14)
                : NSColor.labelColor.withAlphaComponent(0.045)
            tint.setFill()
            path.fill()
        }
        let color = selected ? jade : NSColor.labelColor
        let text = NSAttributedString(string: title, attributes: [
            .foregroundColor: color, .font: NSFont.systemFont(ofSize: paper ? 12 : 13, weight: selected ? .semibold : .medium)])
        if !paper {
            if let icon = image?.withSymbolConfiguration(.init(pointSize: 14, weight: .medium))?
                .withSymbolConfiguration(.init(paletteColors: [jade])) {
                let origin = CGPoint(x: 21 - icon.size.width/2, y: bounds.midY - icon.size.height/2)
                icon.draw(in: CGRect(origin: origin, size: icon.size), from: .zero, operation: .sourceOver,
                          fraction: 1, respectFlipped: true, hints: nil)
            }
            text.draw(at: CGPoint(x: 40, y: bounds.midY - text.size().height/2))
            return
        }
        if selected {
            jade.setStroke()
            path.lineWidth = 1.6
            path.stroke()
            let x = bounds.maxX - 24
            jade.setFill()
            NSBezierPath(ovalIn: CGRect(x: x, y: 9, width: 15, height: 15)).fill()
            let check = NSBezierPath()
            check.move(to: CGPoint(x: x+4, y: 16))
            check.line(to: CGPoint(x: x+7, y: 19))
            check.line(to: CGPoint(x: x+11, y: 14))
            check.lineWidth = 1.7
            check.lineCapStyle = .round
            check.lineJoinStyle = .round
            (night ? NSColor.black : NSColor.white).setStroke()
            check.stroke()
        }
        text.draw(at: CGPoint(x: bounds.midX - text.size().width/2, y: bounds.height - 28))
        let sheet = CGRect(x: bounds.midX - 30, y: 17, width: 60, height: 69)
        let outline = NSBezierPath(roundedRect: sheet, xRadius: 7, yRadius: 7)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 5
        shadow.shadowOffset = CGSize(width: 0, height: -2)
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.22)
        shadow.set()
        NSColor.white.setFill()
        outline.fill()
        NSGraphicsContext.restoreGraphicsState()
        for dark in [false, true] {
            if tag == 1 && dark || tag == 2 && !dark { continue }
            NSGraphicsContext.saveGraphicsState()
            outline.addClip()
            if tag == 0 {
                NSRect(x: dark ? sheet.midX : sheet.minX, y: sheet.minY, width: 30, height: 69).clip()
            }
            let ink = NSColor(hex: dark ? 0xf8f4e5 : 0x213731)
            NSColor(hex: dark ? 0x35423e : 0xfffcef).setFill()
            sheet.fill()
            let day = NSAttributedString(string: String(format: "%02d", CivilDate.today().day), attributes: [.foregroundColor: ink,
                .font: NSFont.monospacedDigitSystemFont(ofSize: 27, weight: .bold)])
            day.draw(at: CGPoint(x: sheet.midX - day.size().width / 2, y: 34))
            ink.withAlphaComponent(0.18).setFill()
            for y: CGFloat in [30, 70, 76] {
                NSRect(x: sheet.minX + 9, y: y, width: 42, height: 1.5).fill()
            }
            NSGraphicsContext.restoreGraphicsState()
        }
        for n in 0..<5 {
            let ring = NSRect(x: sheet.midX - 22 + CGFloat(n)*10, y: 13, width: 4, height: 9)
            NSGradient(colors: [.darkGray, .white, .gray])?.draw(in: NSBezierPath(roundedRect: ring, xRadius: 2, yRadius: 2), angle: 0)
        }
    }
}
