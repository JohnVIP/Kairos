import AppKit

final class PreferencesWindowController: NSWindowController, NSTextFieldDelegate, NSWindowDelegate {
    private var searchTask: Task<Void, Never>?
    private let searchButton = NSButton(title: "搜索城市", target: nil, action: nil)
    private let cityFeedback = NSTextField(wrappingLabelWithString: "")
    private let settingsDocument = NSView()
    private let stack = NSStackView()
    private let desktop: DesktopWindowController
    private let appearancePopup = NSPopUpButton()
    private let festivalToggle = NSButton(checkboxWithTitle: "节日使用特别纸色", target: nil, action: nil)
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
    private let loginToggle = NSButton(checkboxWithTitle: "登录时打开知时", target: nil, action: nil)
    private let measuredField = NSTextField(string: "")
    private let scaleLabel = NSTextField(wrappingLabelWithString: "")
    private let estimateLabel = NSTextField(wrappingLabelWithString: "")
    private let motionLabel = NSTextField(wrappingLabelWithString: "")
    private let calibrationFeedback = NSTextField(wrappingLabelWithString: "")
    private let loginFeedback = NSTextField(wrappingLabelWithString: "")
    private let sourceLabel = NSTextField(wrappingLabelWithString: "")

    private var wrappingLabels: [NSTextField] {
        [statusBarHintLabel, scaleLabel, estimateLabel, motionLabel, calibrationFeedback, loginFeedback, sourceLabel, cityStatusLabel, cityFeedback]
    }

    init(desktop: DesktopWindowController) {
        self.desktop = desktop
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 560),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        window.title = "知时偏好设置 · \(version)"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 420, height: 420)
        super.init(window: window)
        window.delegate = self
        window.contentView = buildContent()
        reload()
        NotificationCenter.default.addObserver(self, selector: #selector(weatherUpdated), name: .kairosWeatherDidChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func weatherUpdated() {
        updateCityStatusLabel()
        fitContent()
    }

    func show(focusCity: Bool = false) {
        loginFeedback.stringValue = ""
        loginFeedback.isHidden = true
        reload()
        if let window, let screen = window.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            var frame = window.frame
            frame.size.height = min(frame.size.height, visible.height - 24)
            frame.size.width = min(max(frame.size.width, 420), visible.width - 24)
            window.setFrame(frame, display: true)
        }
        window?.center()
        if let scroll = window?.contentView as? NSScrollView, let settingsDocument = scroll.documentView {
            let top = max(0, settingsDocument.frame.height - scroll.contentView.bounds.height)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: top))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        if focusCity {
            cityField.scrollToVisible(cityField.bounds.insetBy(dx: 0, dy: -100))
            window?.makeFirstResponder(cityField)
            cityField.selectText(nil)
        } else {
            window?.makeFirstResponder(nil)
        }
    }

    private func buildContent() -> NSView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 460, height: 560))
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        let root = settingsDocument
        root.frame = NSRect(x: 0, y: 0, width: 460, height: 860)
        root.autoresizingMask = [.width]
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)

        appearancePopup.addItems(withTitles: AppearancePreference.allCases.map(\.title))
        sizePopup.addItems(withTitles: CalendarSize.allCases.map(\.title))
        bottomCardPopup.addItems(withTitles: BottomCardMode.allCases.map(\.title))
        statusBarPopup.addItems(withTitles: StatusBarDisplayStyle.allCases.map(\.title))
        statusBarPopup.setAccessibilityLabel("状态栏显示")
        weekPopup.addItems(withTitles: WeekStart.allCases.map(\.title))
        refreshPopup.addItems(withTitles: RefreshInterval.allCases.map(\.title))
        temperaturePopup.addItems(withTitles: TemperatureUnit.allCases.map(\.title))
        [appearancePopup, sizePopup, bottomCardPopup, statusBarPopup, weekPopup, refreshPopup, temperaturePopup].forEach {
            $0.target = self
            $0.action = #selector(changed)
        }
        festivalToggle.target = self
        festivalToggle.action = #selector(changed)
        loginToggle.target = self
        loginToggle.action = #selector(toggleLogin)

        cityField.placeholderString = "如 杭州、上海、Tokyo"
        cityField.translatesAutoresizingMaskIntoConstraints = false
        cityField.widthAnchor.constraint(equalToConstant: 200).isActive = true
        cityField.delegate = self
        cityField.setAccessibilityLabel("天气城市")
        searchButton.target = self
        searchButton.action = #selector(searchCity)
        weatherModePopup.addItems(withTitles: WeatherMode.allCases.map(\.title))
        weatherModePopup.target = self
        weatherModePopup.action = #selector(changeWeatherMode)
        weatherModePopup.setAccessibilityLabel("天气显示方式")
        let cityButtons = NSStackView(views: [searchButton])
        cityButtons.orientation = .horizontal
        cityButtons.spacing = 8

        measuredField.placeholderString = "例如 105"
        measuredField.delegate = self
        measuredField.setAccessibilityLabel("实测纸宽（毫米）")
        measuredField.translatesAutoresizingMaskIntoConstraints = false
        measuredField.widthAnchor.constraint(equalToConstant: 140).isActive = true

        let calibrate = NSButton(title: "校准纸宽", target: self, action: #selector(calibrate))
        let clear = NSButton(title: "清除本屏校准", target: self, action: #selector(clearCalibration))
        let clearCache = NSButton(title: "清理 AI 事件缓存", target: self, action: #selector(clearNewsCache))

        stack.addArrangedSubview(section("外观"))
        stack.addArrangedSubview(row("纸色", appearancePopup))
        stack.addArrangedSubview(festivalToggle)
        stack.addArrangedSubview(row("尺寸", sizePopup))
        stack.addArrangedSubview(row("底部卡片", bottomCardPopup))
        stack.addArrangedSubview(row("状态栏显示", statusBarPopup))
        stack.addArrangedSubview(statusBarHintLabel)
        stack.addArrangedSubview(section("天气"))
        stack.addArrangedSubview(row("显示方式", weatherModePopup))
        stack.addArrangedSubview(row("温度单位", temperaturePopup))
        stack.addArrangedSubview(cityStatusLabel)
        stack.addArrangedSubview(row("城市", cityField))
        stack.addArrangedSubview(cityButtons)
        stack.addArrangedSubview(cityFeedback)
        stack.addArrangedSubview(section("尺寸与校准"))
        stack.addArrangedSubview(scaleLabel)
        stack.addArrangedSubview(estimateLabel)
        stack.addArrangedSubview(row("实测纸宽（毫米）", measuredField))
        stack.addArrangedSubview(NSStackView(views: [calibrate, clear]))
        stack.addArrangedSubview(calibrationFeedback)
        stack.addArrangedSubview(section("日历与同步"))
        stack.addArrangedSubview(row("周起始", weekPopup))
        stack.addArrangedSubview(row("AI 事件刷新", refreshPopup))
        stack.addArrangedSubview(loginToggle)
        stack.addArrangedSubview(loginFeedback)
        stack.addArrangedSubview(motionLabel)
        stack.addArrangedSubview(clearCache)
        stack.addArrangedSubview(section("AI 事件来源"))
        stack.addArrangedSubview(sourceLabel)

        [statusBarHintLabel, cityFeedback, calibrationFeedback, loginFeedback].forEach { $0.isHidden = true }
        wrappingLabels.forEach {
            $0.font = .systemFont(ofSize: 12)
            $0.textColor = .secondaryLabelColor
            $0.maximumNumberOfLines = 0
            $0.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
            $0.setContentCompressionResistancePriority(.required, for: .vertical)
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            stack.bottomAnchor.constraint(greaterThanOrEqualTo: root.bottomAnchor, constant: 20)
        ])
        root.layoutSubtreeIfNeeded()
        scroll.documentView = root
        return scroll
    }

    private func section(_ title: String) -> NSTextField {
        let label = NSTextField(labelWithString: title)
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        return label
    }

    private func row(_ title: String, _ control: NSView) -> NSStackView {
        let label = NSTextField(labelWithString: title)
        let row = NSStackView(views: [label, control])
        row.orientation = .horizontal
        row.spacing = 12
        return row
    }

    private func reload() {
        let settings = SettingsStore.shared
        appearancePopup.selectItem(at: AppearancePreference.allCases.firstIndex(of: settings.appearance) ?? 0)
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
        sourceLabel.stringValue = ([SourceCatalog.summary] + AIReleaseProject.allCases.map { "\($0.projectName) · \($0.description)" }).joined(separator: "\n")
        calibrationFeedback.stringValue = ""
        calibrationFeedback.isHidden = true
        fitContent()
    }

    func windowDidResize(_ notification: Notification) {
        fitContent()
    }

    private func fitContent() {
        let width = max(1, settingsDocument.bounds.width - 48)
        for label in wrappingLabels where label.preferredMaxLayoutWidth != width {
            label.preferredMaxLayoutWidth = width
        }
        let top = settingsDocument.frame.maxY
        settingsDocument.setFrameSize(NSSize(width: settingsDocument.frame.width, height: ceil(stack.fittingSize.height) + 40))
        settingsDocument.layoutSubtreeIfNeeded()
        if let clip = settingsDocument.superview as? NSClipView {
            clip.scroll(to: CGPoint(x: 0, y: max(0, clip.bounds.minY + settingsDocument.frame.maxY - top)))
        }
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
        let mode = settings.weatherMode ?? .hidden
        let weatherUnready = mode == .hidden || (mode == .manual && settings.weatherLocation == nil)
        if style.usesWeather && weatherUnready {
            statusBarHintLabel.stringValue = "当前未启用天气，状态栏将自动回退显示动态日历图标。"
            statusBarHintLabel.isHidden = false
        } else {
            statusBarHintLabel.stringValue = ""
            statusBarHintLabel.isHidden = true
        }
    }

    @objc private func changed() {
        let settings = SettingsStore.shared
        settings.updatePreferences {
            settings.appearance = AppearancePreference.allCases[appearancePopup.indexOfSelectedItem]
            settings.size = CalendarSize.allCases[sizePopup.indexOfSelectedItem]
            settings.bottomCardMode = BottomCardMode.allCases[bottomCardPopup.indexOfSelectedItem]
            settings.statusBarStyle = StatusBarDisplayStyle.allCases[statusBarPopup.indexOfSelectedItem]
            settings.weekStart = WeekStart.allCases[weekPopup.indexOfSelectedItem]
            settings.refreshInterval = RefreshInterval.allCases[refreshPopup.indexOfSelectedItem]
            settings.temperatureUnit = TemperatureUnit.allCases[temperaturePopup.indexOfSelectedItem]
            settings.festivalEnabled = festivalToggle.state == .on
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
        } else if field === measuredField, !calibrationFeedback.isHidden {
            showFeedback("", in: calibrationFeedback)
        }
    }

    private func cancelSearch() {
        searchTask?.cancel()
        searchTask = nil
        searchButton.isEnabled = true
        if !cityFeedback.isHidden { cityMessage("") }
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
