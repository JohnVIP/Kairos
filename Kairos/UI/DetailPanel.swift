import AppKit

private final class FlippedContentView: NSView {
    override var isFlipped: Bool { true }
}

final class DetailPanel: NSView {
    private var showsWeather = false
    private var currentDay: CivilDate?
    private var currentToday: CivilDate?
    private var currentLook: PaperLook?
    private var cooldownTimer: Timer?
    private let closeButton = NSButton()
    var onOpenPrints: (() -> Void)?
    private let prints = NSButton(title: "岁时印谱 →", target: nil, action: nil)
    var onClose: (() -> Void)?
    private let dateLabel = NSTextField(wrappingLabelWithString: "")
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let sourceLabel = NSTextField(wrappingLabelWithString: "")
    private let badge = NSTextField(wrappingLabelWithString: "")
    private let linkButton = NSButton(title: "打开原始来源", target: nil, action: nil)
    private let secondaryButton = NSButton(title: "更改城市…", target: nil, action: nil)
    private let card = FlippedContentView()
    private let scroll = NSScrollView()
    private let content = FlippedContentView()
    private var sourceURL: URL?
    private var primaryAction: (() -> Void)?
    private var secondaryAction: (() -> Void)?

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        isHidden = true

        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(hex: 0xf8f7f2).cgColor
        card.layer?.cornerRadius = 18
        card.layer?.borderWidth = 0.75
        addSubview(card)
        card.layer?.masksToBounds = true
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = content
        card.addSubview(scroll)
        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "关闭详情")
        closeButton.isBordered = false
        closeButton.toolTip = "关闭详情（Esc）"
        closeButton.keyEquivalent = "\u{1b}"
        closeButton.target = self
        closeButton.action = #selector(dismiss)
        card.addSubview(closeButton)

        [dateLabel, titleLabel, bodyLabel, sourceLabel, badge].forEach {
            $0.isBezeled = false
            $0.drawsBackground = false
            $0.isEditable = false
            $0.maximumNumberOfLines = 0
            $0.lineBreakMode = .byWordWrapping
            ($0 === dateLabel ? card : content).addSubview($0)
        }
        prints.bezelStyle = .inline
        prints.target = self
        prints.action = #selector(openPrints)
        prints.toolTip = "每季六印，集齐可保存壁纸（⌥P）"
        content.addSubview(prints)
        linkButton.bezelStyle = .inline
        linkButton.target = self
        linkButton.action = #selector(runPrimaryAction)
        card.addSubview(linkButton)

        secondaryButton.bezelStyle = .inline
        secondaryButton.target = self
        secondaryButton.action = #selector(runSecondaryAction)
        secondaryButton.isHidden = true
        card.addSubview(secondaryButton)

        dateLabel.font = .systemFont(ofSize: 12, weight: .semibold)
        dateLabel.textColor = NSColor(hex: 0x527460)
        titleLabel.font = .systemFont(ofSize: 18, weight: .semibold)
        titleLabel.textColor = NSColor(hex: 0x26362c)
        bodyLabel.font = .systemFont(ofSize: 13)
        bodyLabel.textColor = NSColor(hex: 0x5d655d)
        sourceLabel.font = .systemFont(ofSize: 12)
        sourceLabel.textColor = NSColor(hex: 0x6c756a)
        badge.font = .systemFont(ofSize: 11, weight: .medium)
        badge.textColor = NSColor(hex: 0x65705f)

    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { cooldownTimer?.invalidate() }

    func show(day: CivilDate, today: CivilDate, look: PaperLook = PaperLook.current(systemDark: false)) {
        showsWeather = false
        currentDay = day
        currentToday = today
        currentLook = look
        cancelCooldownTimer()
        apply(look: look, day: day, primaryTitle: "查看发行说明 ↗", secondaryTitle: nil)
        let copy = NewsRepository.shared.card(for: day, today: today)
        let newsState = NewsRepository.shared.state(for: day, today: today)
        dateLabel.stringValue = "\(day)  ·  \(copy.tag)"
        titleLabel.stringValue = copy.title
        sourceURL = nil
        primaryAction = nil
        secondaryAction = nil
        linkButton.isHidden = true
        secondaryButton.isHidden = true
        var showStatusFooter = (day == today)
        switch newsState {
        case .event(let event, _, let status):
            bodyLabel.stringValue = event.summary
            sourceLabel.stringValue = status == event.source.publisher ? event.source.publisher : "\(event.source.publisher) · \(status)"
            badge.stringValue = "官方发行记录"
            sourceURL = event.source.url
            primaryAction = { [weak self] in
                guard let url = self?.sourceURL else { return }
                NSWorkspace.shared.open(url)
            }
            linkButton.isHidden = false
            if status.contains("离线") || status.contains("缓存") {
                showStatusFooter = true
            }
        default:
            bodyLabel.stringValue = ""
            sourceLabel.stringValue = copy.status
            badge.stringValue = ""
            if day == today {
                let busy = NewsRepository.shared.isRefreshing
                let retryAt = NewsRepository.shared.nextRetryDate
                let primaryTitle = busy ? "正在核对…" : (retryAt != nil ? "等待可刷新" : "重新核对")
                apply(look: look, day: day, primaryTitle: primaryTitle, secondaryTitle: nil)
                linkButton.isEnabled = !busy && retryAt == nil
                if let retryAt, !busy { scheduleCooldownRefresh(at: retryAt) }
                primaryAction = { [weak self] in
                    guard !NewsRepository.shared.isRefreshing, NewsRepository.shared.nextRetryDate == nil else { return }
                    (NSApp.delegate as? AppDelegate)?.refreshNews()
                    self?.show(day: day, today: today, look: look)
                }
                linkButton.isHidden = false
            }
            if case .offlineEmpty = newsState { showStatusFooter = true }
            if case .partiallyChecked = newsState { showStatusFooter = true }
        }
        if showStatusFooter {
            appendUpdateStatus(NewsRepository.shared.updateStatus)
            if let partialRetry = NewsRepository.shared.partialRetryDate, cooldownTimer == nil {
                scheduleCooldownRefresh(at: partialRetry)
            }
        }
        presentPanel()
    }

    func showAlmanacAndWeather(day: CivilDate, today: CivilDate, look: PaperLook = PaperLook.current(systemDark: false)) {
        showsWeather = true
        currentDay = day
        currentToday = today
        currentLook = look
        cancelCooldownTimer()
        let lunar = LunarCalendar.lunarDate(for: day)
        let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
        let weekday = "星期\(weekdays[day.weekday() - 1])"
        let unit = look.temperatureUnit
        let state = WeatherRepository.shared.state(for: day, today: today)
        let busy = WeatherRepository.shared.isRefreshing
        let retryAt = WeatherRepository.shared.nextRetryDate
        let primaryTitle = busy ? "刷新中…" : (retryAt != nil ? "等待可刷新" : "刷新天气")
        apply(look: look, day: day, primaryTitle: primaryTitle, secondaryTitle: "更改城市…")

        dateLabel.stringValue = "公历 \(day.year)年\(day.month)月\(day.day)日  ·  \(weekday)"
        badge.stringValue = lunar.fullDescription
        sourceURL = nil

        switch state {
        case .available(let weather, let location, let isLiveToday, let offline):
            let primaryTemp = unit.formatted(isLiveToday ? (weather.currentTempC ?? weather.tempMaxC) : weather.tempMaxC, includeUnitLetter: true)
            titleLabel.stringValue = "\(location.displayName)\n\(isLiveToday ? "" : "最高 ")\(primaryTemp) \(weather.condition.label)"
            var details: [String] = [
                "气温范围：\(unit.formatted(weather.tempMinC, includeUnitLetter: true)) ~ \(unit.formatted(weather.tempMaxC, includeUnitLetter: true))"
            ]
            if isLiveToday, let apparent = weather.apparentTempC {
                details.append("体感温度：\(unit.formatted(apparent, includeUnitLetter: true))")
            }
            if isLiveToday, let humidity = weather.humidity {
                details.append("相对湿度：\(humidity)%")
            }
            if isLiveToday, let wind = weather.windSpeedKmh {
                details.append(String(format: "风速：%.0f km/h", wind))
            }
            if let precip = weather.precipitationProbability {
                details.append("降水概率：\(precip)%")
            }
            bodyLabel.stringValue = details.joined(separator: "\n")
            let formatter = DateFormatter()
            formatter.dateFormat = "M月d日 HH:mm"
            let timeText = formatter.string(from: weather.updatedAt)
            let modeText = offline ? "缓存" : (isLiveToday ? "实况" : (day < today ? "历史天气" : "预报"))
            sourceLabel.stringValue = "\(location.fullLabel)\n\(modeText) · \(timeText)\nOpen‑Meteo"
        case .needsSetup:
            titleLabel.stringValue = "选择天气城市"
            bodyLabel.stringValue = "可在偏好设置手动选城或开启自动定位。"
            sourceLabel.stringValue = ""
        case .hidden:
            titleLabel.stringValue = "天气已隐藏"
            bodyLabel.stringValue = "可在偏好设置恢复显示。"
            sourceLabel.stringValue = ""
        case .loading:
            titleLabel.stringValue = busy ? "正在获取天气" : "尚未获取天气"
            bodyLabel.stringValue = busy ? "正在查询当地实况与近期预报。" : "点击刷新天气，查询当地实况与近期预报。"
            sourceLabel.stringValue = "数据来源：Open-Meteo"
        case .outOfRange:
            titleLabel.stringValue = "该日期暂无天气数据"
            bodyLabel.stringValue = "台历天气支持过去 31 天至未来 15 天的实况与预报记录。"
            sourceLabel.stringValue = "农历与节气可离线查看"
        case .unavailable:
            titleLabel.stringValue = "天气暂不可用"
            bodyLabel.stringValue = "无法连接天气服务或自动定位失败。你可以重试刷新，或在偏好设置中手动指定城市。"
            sourceLabel.stringValue = "数据来源：Open-Meteo"
        }

        primaryAction = { [weak self] in
            guard !WeatherRepository.shared.isRefreshing, WeatherRepository.shared.nextRetryDate == nil else { return }
            (NSApp.delegate as? AppDelegate)?.refreshWeather()
            self?.showAlmanacAndWeather(day: day, today: today, look: look)
        }
        secondaryAction = { [weak self] in
            self?.dismiss()
            (NSApp.delegate as? AppDelegate)?.openCityPreferences()
        }
        let needsSettings = state == .hidden || state == .needsSetup
        if needsSettings {
            apply(look: look, day: day, primaryTitle: "天气设置…", secondaryTitle: nil)
            primaryAction = secondaryAction
        } else if state != .outOfRange {
            appendUpdateStatus(WeatherRepository.shared.updateStatus)
            if let retryAt, !busy { scheduleCooldownRefresh(at: retryAt) }
        }
        linkButton.isHidden = state == .outOfRange
        linkButton.isEnabled = needsSettings || (!busy && retryAt == nil)
        secondaryButton.isHidden = needsSettings || linkButton.isHidden
        presentPanel()
    }

    func updateIfVisible(day: CivilDate, today: CivilDate, look: PaperLook) {
        guard !isHidden else { return }
        if showsWeather { showAlmanacAndWeather(day: day, today: today, look: look) }
        else { show(day: day, today: today, look: look) }
    }

    private func appendUpdateStatus(_ status: String?) {
        guard let status else { return }
        sourceLabel.stringValue += sourceLabel.stringValue.isEmpty ? status : "\n" + status
    }

    private func scheduleCooldownRefresh(at date: Date) {
        cancelCooldownTimer()
        let delay = max(0.5, date.timeIntervalSinceNow + 0.25)
        let timer = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            guard let self, !self.isHidden, let day = self.currentDay, let today = self.currentToday, let look = self.currentLook else { return }
            self.updateIfVisible(day: day, today: today, look: look)
        }
        cooldownTimer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    private func cancelCooldownTimer() {
        cooldownTimer?.invalidate()
        cooldownTimer = nil
    }

    private func presentPanel() {
        let opening = isHidden
        isHidden = false
        updateCardMetrics()
        layoutSubtreeIfNeeded()
        updateKeyLoop()
        guard opening else { return }
        if let parent = superview { window?.invalidateCursorRects(for: parent) }
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
        window?.makeFirstResponder(self)
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
            .announcement: "\(dateLabel.stringValue)，\(titleLabel.stringValue)",
            .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
    }

    private func updateKeyLoop() {
        var controls: [NSView] = [closeButton]
        if showsWeather { controls.append(prints) }
        if !linkButton.isHidden, linkButton.isEnabled { controls.append(linkButton) }
        if !secondaryButton.isHidden, secondaryButton.isEnabled { controls.append(secondaryButton) }
        for index in controls.indices {
            controls[index].nextKeyView = controls[(index + 1) % controls.count]
        }
    }

    override var acceptsFirstResponder: Bool { true }

    @objc func dismiss() {
        guard !isHidden else { return }
        cancelCooldownTimer()
        isHidden = true
        onClose?()
    }

    func containsCard(_ point: CGPoint) -> Bool { !isHidden && card.frame.contains(point) }

    override func cancelOperation(_ sender: Any?) {
        dismiss()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 48 {
            let reverse = event.modifierFlags.contains(.shift)
            let controls: [NSView] = [closeButton, prints, linkButton, secondaryButton].filter { !$0.isHidden && $0.isEnabled }
            if let target = reverse ? controls.last : controls.first {
                window?.makeFirstResponder(target)
                return
            }
        }
        let height = scroll.contentView.bounds.height
        var y = scroll.contentView.bounds.minY
        switch event.keyCode {
        case 53: dismiss(); return
        case 115: y = 0
        case 119: y = content.bounds.height
        case 125: y += 24
        case 126: y -= 24
        case 121, 49: y += height * 0.85
        case 116: y -= height * 0.85
        default: super.keyDown(with: event); return
        }
        scroll.contentView.scroll(to: CGPoint(x: 0, y: max(0, min(y, content.bounds.height - height))))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    override func layout() {
        super.layout()
        if !isHidden { updateCardMetrics() }
    }

    // Keep the date, close control and actions outside the scrolling document.
    private func updateCardMetrics() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let width = max(200, (bounds.width * (DesignMetrics.paperWidth - 20) / DesignMetrics.sceneWidth).rounded())
        let maxHeight = max(180, (bounds.height * 0.72).rounded())
        let inset: CGFloat = width < 260 ? 14 : 20
        let oldY = scroll.contentView.bounds.minY

        func place(_ label: NSTextField, x: CGFloat, y: CGFloat, width: CGFloat) -> CGFloat {
            label.isHidden = label.stringValue.isEmpty
            guard !label.isHidden else { return y }
            let size = label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: width, height: 10000))
            label.frame = NSRect(x: x, y: y, width: width, height: ceil(size?.height ?? 20) + 2)
            return label.frame.maxY
        }

        closeButton.frame = NSRect(x: width - 38, y: 7, width: 28, height: 28)
        let header = place(dateLabel, x: inset, y: 14, width: width - inset - 48) + 8
        let gutter: CGFloat = scroll.scrollerStyle == .legacy ? 16 : 0
        let textWidth = width - inset * 2 - gutter
        var y: CGFloat = 0
        prints.isHidden = !showsWeather
        for label in [badge, titleLabel, bodyLabel, sourceLabel] {
            if !label.stringValue.isEmpty && y > 0 { y += 9 }
            y = place(label, x: 0, y: y, width: textWidth)
            if showsWeather && label === badge {
                prints.sizeToFit()
                prints.setFrameOrigin(NSPoint(x: 0, y: y + 4))
                y = prints.frame.maxY
            }
        }

        linkButton.sizeToFit()
        secondaryButton.sizeToFit()
        let stacked = !secondaryButton.isHidden && linkButton.frame.width + secondaryButton.frame.width + 10 > width - inset * 2
        let footer: CGFloat = linkButton.isHidden ? 16 : (stacked ? 68 : 42)
        let height = min(maxHeight, header + y + footer)
        card.frame = NSRect(x: floor(bounds.midX - width / 2), y: floor(bounds.midY - height / 2),
                            width: width, height: height)
        scroll.frame = NSRect(x: inset, y: header, width: width - inset, height: max(1, height - header - footer))
        content.frame = NSRect(x: 0, y: 0, width: textWidth, height: y)
        linkButton.setFrameOrigin(NSPoint(x: inset, y: height - footer + 8))
        secondaryButton.setFrameOrigin(NSPoint(x: stacked ? inset : linkButton.frame.maxX + 10,
                                               y: linkButton.frame.minY + (stacked ? 26 : 0)))
        scroll.contentView.scroll(to: NSPoint(x: 0, y: max(0, min(oldY, y - scroll.contentView.bounds.height))))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    private func apply(look: PaperLook, day: CivilDate, primaryTitle: String, secondaryTitle: String?) {
        let theme = PaperTheme.resolve(day: day, dark: look.dark, festivalEnabled: look.festivalEnabled)
        let appearanceName: NSAppearance.Name = theme.kind == .ivory ? .aqua : .darkAqua
        if card.appearance?.name != appearanceName { card.appearance = NSAppearance(named: appearanceName) }
        card.layer?.backgroundColor = theme.paper.cgColor
        card.layer?.borderColor = theme.accent.withAlphaComponent(0.28).cgColor
        dateLabel.textColor = theme.accent
        titleLabel.textColor = theme.ink
        bodyLabel.textColor = theme.ink
        sourceLabel.textColor = theme.muted
        badge.textColor = theme.muted
        linkButton.isEnabled = true
        closeButton.contentTintColor = theme.muted
        linkButton.contentTintColor = theme.accent
        linkButton.attributedTitle = NSAttributedString(
            string: primaryTitle,
            attributes: [
                .foregroundColor: theme.accent,
                .font: NSFont.systemFont(ofSize: 13, weight: .semibold)
            ]
        )
        if let secondaryTitle {
            secondaryButton.contentTintColor = theme.muted
            secondaryButton.attributedTitle = NSAttributedString(
                string: secondaryTitle,
                attributes: [
                    .foregroundColor: theme.muted,
                    .font: NSFont.systemFont(ofSize: 13, weight: .medium)
                ]
            )
        }
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        let sx = bounds.width / DesignMetrics.sceneWidth
        let sy = bounds.height / DesignMetrics.sceneHeight
        let paper = CGRect(
            x: DesignMetrics.paperOriginX * sx,
            y: DesignMetrics.paperOriginY * sy,
            width: DesignMetrics.paperWidth * sx,
            height: DesignMetrics.paperHeight * sy
        )
        NSColor(calibratedWhite: 0.08, alpha: 0.34).setFill()
        NSBezierPath(roundedRect: paper, xRadius: DesignMetrics.paperCorner * sx, yRadius: DesignMetrics.paperCorner * sy).fill()
    }

    @objc private func openPrints() { onOpenPrints?() }

    @objc private func runPrimaryAction() {
        primaryAction?()
    }

    @objc private func runSecondaryAction() {
        secondaryAction?()
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if !containsCard(point) { dismiss() }
    }
}
