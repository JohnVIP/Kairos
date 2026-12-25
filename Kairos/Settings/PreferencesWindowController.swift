import AppKit

final class PreferencesWindowController: NSWindowController {
    private let desktop: DesktopWindowController
    private let appearancePopup = NSPopUpButton()
    private let festivalToggle = NSButton(checkboxWithTitle: "在明确节日使用低调节日纸色", target: nil, action: nil)
    private let sizePopup = NSPopUpButton()
    private let weekPopup = NSPopUpButton()
    private let refreshPopup = NSPopUpButton()
    private let temperaturePopup = NSPopUpButton()
    private let cityField = NSTextField(string: "")
    private let cityStatusLabel = NSTextField(wrappingLabelWithString: "")
    private let loginToggle = NSButton(checkboxWithTitle: "登录时打开知时", target: nil, action: nil)
    private let measuredField = NSTextField(string: "")
    private let scaleLabel = NSTextField(wrappingLabelWithString: "")
    private let estimateLabel = NSTextField(wrappingLabelWithString: "")
    private let motionLabel = NSTextField(wrappingLabelWithString: "")
    private let statusLabel = NSTextField(wrappingLabelWithString: "")
    private let sourceLabel = NSTextField(wrappingLabelWithString: "")

    init(desktop: DesktopWindowController) {
        self.desktop = desktop
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 460, height: 560),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        window.title = "知时偏好设置"
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 420, height: 420)
        super.init(window: window)
        window.contentView = buildContent()
        reload()
        NotificationCenter.default.addObserver(self, selector: #selector(weatherUpdated), name: .kairosWeatherDidChange, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    @objc private func weatherUpdated() {
        updateCityStatusLabel()
    }

    func show() {
        reload()
        if let window, let screen = window.screen ?? NSScreen.main {
            let visible = screen.visibleFrame
            var frame = window.frame
            frame.size.height = min(frame.size.height, visible.height - 24)
            frame.size.width = min(max(frame.size.width, 420), visible.width - 24)
            window.setFrame(frame, display: true)
        }
        window?.center()
        if let scroll = window?.contentView as? NSScrollView, let document = scroll.documentView {
            let top = max(0, document.frame.height - scroll.contentView.bounds.height)
            scroll.contentView.scroll(to: NSPoint(x: 0, y: top))
            scroll.reflectScrolledClipView(scroll.contentView)
        }
        window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    private func buildContent() -> NSView {
        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: 460, height: 560))
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.drawsBackground = false
        scroll.borderType = .noBorder

        let root = NSView(frame: NSRect(x: 0, y: 0, width: 460, height: 860))
        let stack = NSStackView()
        stack.orientation = .vertical
        stack.alignment = .leading
        stack.spacing = 12
        stack.translatesAutoresizingMaskIntoConstraints = false
        root.addSubview(stack)

        appearancePopup.addItems(withTitles: AppearancePreference.allCases.map(\.title))
        sizePopup.addItems(withTitles: CalendarSize.allCases.map(\.title))
        weekPopup.addItems(withTitles: WeekStart.allCases.map(\.title))
        refreshPopup.addItems(withTitles: RefreshInterval.allCases.map(\.title))
        temperaturePopup.addItems(withTitles: TemperatureUnit.allCases.map(\.title))
        [appearancePopup, sizePopup, weekPopup, refreshPopup, temperaturePopup].forEach {
            $0.target = self
            $0.action = #selector(changed)
        }
        festivalToggle.target = self
        festivalToggle.action = #selector(changed)
        loginToggle.target = self
        loginToggle.action = #selector(toggleLogin)

        cityField.placeholderString = "输入城市名（如 北京、上海、Tokyo）"
        cityField.translatesAutoresizingMaskIntoConstraints = false
        cityField.widthAnchor.constraint(equalToConstant: 200).isActive = true
        let setCityButton = NSButton(title: "搜索并设置", target: self, action: #selector(searchCity))
        let autoCityButton = NSButton(title: "恢复自动定位", target: self, action: #selector(resetCity))
        let cityButtons = NSStackView(views: [setCityButton, autoCityButton])
        cityButtons.orientation = .horizontal
        cityButtons.spacing = 8

        measuredField.placeholderString = "先量出现在的纸宽"
        measuredField.translatesAutoresizingMaskIntoConstraints = false
        measuredField.widthAnchor.constraint(equalToConstant: 140).isActive = true

        let calibrate = NSButton(title: "按测量宽度校准为 A6", target: self, action: #selector(calibrate))
        let clear = NSButton(title: "清除本屏校准", target: self, action: #selector(clearCalibration))
        let clearCache = NSButton(title: "清理 AI 事件缓存", target: self, action: #selector(clearNewsCache))

        stack.addArrangedSubview(section("外观"))
        stack.addArrangedSubview(row("纸色", appearancePopup))
        stack.addArrangedSubview(festivalToggle)
        stack.addArrangedSubview(section("尺寸与校准"))
        stack.addArrangedSubview(row("尺寸", sizePopup))
        stack.addArrangedSubview(scaleLabel)
        stack.addArrangedSubview(estimateLabel)
        let measureHelp = NSTextField(wrappingLabelWithString: "用尺子量出现在纸面的宽度。校准后，中号纸宽会按 105 mm 显示。")
        measureHelp.font = .systemFont(ofSize: 12)
        measureHelp.textColor = .secondaryLabelColor
        measureHelp.preferredMaxLayoutWidth = 400
        stack.addArrangedSubview(measureHelp)
        stack.addArrangedSubview(row("当前纸宽测量（毫米）", measuredField))
        stack.addArrangedSubview(calibrate)
        stack.addArrangedSubview(clear)
        stack.addArrangedSubview(section("日历与同步"))
        stack.addArrangedSubview(row("周起始", weekPopup))
        stack.addArrangedSubview(row("刷新间隔", refreshPopup))
        stack.addArrangedSubview(loginToggle)
        stack.addArrangedSubview(motionLabel)
        stack.addArrangedSubview(clearCache)
        stack.addArrangedSubview(section("天气"))
        stack.addArrangedSubview(row("温度单位", temperaturePopup))
        stack.addArrangedSubview(cityStatusLabel)
        stack.addArrangedSubview(row("城市", cityField))
        stack.addArrangedSubview(cityButtons)
        stack.addArrangedSubview(section("来源与发行"))
        stack.addArrangedSubview(sourceLabel)
        stack.addArrangedSubview(statusLabel)

        [scaleLabel, estimateLabel, motionLabel, statusLabel, sourceLabel, cityStatusLabel].forEach {
            $0.font = .systemFont(ofSize: 12)
            $0.textColor = .secondaryLabelColor
            $0.preferredMaxLayoutWidth = 400
        }

        NSLayoutConstraint.activate([
            stack.topAnchor.constraint(equalTo: root.topAnchor, constant: 20),
            stack.leadingAnchor.constraint(equalTo: root.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: root.trailingAnchor, constant: -24),
            stack.bottomAnchor.constraint(equalTo: root.bottomAnchor, constant: -20)
        ])
        root.layoutSubtreeIfNeeded()
        let height = max(860, stack.fittingSize.height + 40)
        root.frame = NSRect(x: 0, y: 0, width: 460, height: height)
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
        weekPopup.selectItem(at: WeekStart.allCases.firstIndex(of: settings.weekStart) ?? 0)
        refreshPopup.selectItem(at: RefreshInterval.allCases.firstIndex(of: settings.refreshInterval) ?? 1)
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
            estimateLabel.stringValue = String(format: "按系统报告的屏幕物理尺寸估算，当前纸宽约 %.1f mm。未用尺子核对前，不把该数字当作验收结果。", estimated)
        } else {
            estimateLabel.stringValue = "当前屏幕没有可用的物理尺寸，请用尺子测量纸宽后再校准。"
        }
        motionLabel.stringValue = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
            ? "系统已开启减少动态效果：翻页改为即时切换。"
            : "减少动态效果跟随系统设置。开启后翻页即时切换，日期规则不变。"
        sourceLabel.stringValue = ([SourceCatalog.summary] + AIReleaseProject.allCases.map { "\($0.projectName) · \($0.description)" }).joined(separator: "\n")
        statusLabel.stringValue = ""
    }

    private func updateCityStatusLabel() {
        let settings = SettingsStore.shared
        if let custom = settings.weatherLocation {
            cityStatusLabel.stringValue = "当前天气城市：\(custom.fullLabel)（已手动指定）"
        } else if let auto = WeatherRepository.shared.activeLocation {
            cityStatusLabel.stringValue = "当前天气城市：\(auto.fullLabel)（自动定位）"
        } else {
            cityStatusLabel.stringValue = "当前天气城市：自动定位（获取中，或请检查系统定位服务/网络）"
        }
    }

    @objc private func changed() {
        let settings = SettingsStore.shared
        settings.updatePreferences {
            settings.appearance = AppearancePreference.allCases[appearancePopup.indexOfSelectedItem]
            settings.size = CalendarSize.allCases[sizePopup.indexOfSelectedItem]
            settings.weekStart = WeekStart.allCases[weekPopup.indexOfSelectedItem]
            settings.refreshInterval = RefreshInterval.allCases[refreshPopup.indexOfSelectedItem]
            settings.temperatureUnit = TemperatureUnit.allCases[temperaturePopup.indexOfSelectedItem]
            settings.festivalEnabled = festivalToggle.state == .on
        }
        reload()
    }

    @objc private func searchCity() {
        let query = cityField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else {
            statusLabel.stringValue = "请输入要查询的城市名称。"
            return
        }
        statusLabel.stringValue = "正在查找「\(query)」…"
        Task {
            do {
                let matches = try await WeatherRepository.shared.searchCities(query: query)
                await MainActor.run {
                    if let first = matches.first {
                        WeatherRepository.shared.setLocation(first)
                        self.cityField.stringValue = ""
                        self.reload()
                        self.statusLabel.stringValue = "已切换天气城市为：\(first.fullLabel)。"
                    } else {
                        self.statusLabel.stringValue = "未找到匹配的城市，请尝试更具体的地名或英文名。"
                    }
                }
            } catch {
                await MainActor.run {
                    self.statusLabel.stringValue = "城市查询失败，请检查网络连接后重试。"
                }
            }
        }
    }

    @objc private func resetCity() {
        WeatherRepository.shared.setLocation(nil)
        reload()
        statusLabel.stringValue = "已恢复自动定位并重新获取天气。"
    }

    @objc private func toggleLogin() {
        if let error = LaunchAtLogin.setEnabled(loginToggle.state == .on) {
            statusLabel.stringValue = "无法更新登录项：\(error)"
            loginToggle.state = LaunchAtLogin.isEnabled ? .on : .off
        } else {
            statusLabel.stringValue = loginToggle.state == .on ? "已登记登录时打开。" : "已关闭登录时打开。"
        }
    }

    @objc private func calibrate() {
        let measured = CGFloat(Double(measuredField.stringValue) ?? 0)
        if desktop.calibrateCurrentDisplay(measuredWidthMM: measured) {
            reload()
            statusLabel.stringValue = "已按测量宽度保存本屏校准。"
        } else {
            statusLabel.stringValue = "请输入大于 20 的纸宽毫米数。"
        }
    }

    @objc private func clearCalibration() {
        desktop.clearCurrentCalibration()
        reload()
        statusLabel.stringValue = "已清除本屏校准。"
    }

    @objc private func clearNewsCache() {
        NewsRepository.shared.clearCache()
        statusLabel.stringValue = "AI 事件缓存已清理，日期和外观设置保持不变。"
    }
}
