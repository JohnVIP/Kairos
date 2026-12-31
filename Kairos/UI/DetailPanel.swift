import AppKit

private final class FlippedContentView: NSView {
    override var isFlipped: Bool { true }
}

struct WeatherSheetSnapshot {
    let day: CivilDate
    let today: CivilDate
    let lunar: LunarDate
    let unit: TemperatureUnit
    let state: WeatherDisplayState
    let nearby: [(day: CivilDate, weather: DailyWeather)]
    let busy: Bool
    let theme: PaperTheme
}

final class DetailPanel: NSView {
    private var showsWeather = false
    private var currentDay: CivilDate?
    private var currentToday: CivilDate?
    private var currentLook: PaperLook?
    private var currentTheme = PaperTheme.resolve(day: .today(), dark: false)
    private var cooldownTimer: Timer?
    private let closeButton = NSButton()
    var onOpenPrints: (() -> Void)?
    var onSelectDay: ((CivilDate) -> Void)?
    private let prints = NSButton(title: "岁时印谱 →", target: nil, action: nil)
    var onClose: (() -> Void)?
    private let dateLabel = NSTextField(wrappingLabelWithString: "")
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let sourceLabel = NSTextField(wrappingLabelWithString: "")
    private let badge = NSTextField(wrappingLabelWithString: "")
    private let weatherCanvas = WeatherSheetCanvas()
    private let footerMetaLabel = NSTextField(labelWithString: "")
    private let footerDivider = NSView()
    private let linkButton = NSButton(title: "打开原始来源", target: nil, action: nil)
    private let secondaryButton = NSButton(title: "更改城市…", target: nil, action: nil)
    private let cardShell = FlippedContentView()
    private let card = FlippedContentView()
    private let scroll = NSScrollView()
    private let content = FlippedContentView()
    private var sourceURL: URL?
    private var primaryAction: (() -> Void)?
    private var secondaryAction: (() -> Void)?
    private var announceSummary = ""

    override var isFlipped: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        isHidden = true

        cardShell.wantsLayer = true
        cardShell.layer?.masksToBounds = false
        cardShell.shadow = {
            let s = NSShadow()
            s.shadowBlurRadius = 18
            s.shadowOffset = NSSize(width: 0, height: -5)
            s.shadowColor = NSColor(calibratedWhite: 0, alpha: 0.24)
            return s
        }()
        addSubview(cardShell)

        card.wantsLayer = true
        card.layer?.backgroundColor = NSColor(hex: 0xf8f7f2).cgColor
        card.layer?.cornerRadius = 20
        card.layer?.borderWidth = 0.75
        card.layer?.masksToBounds = true
        cardShell.addSubview(card)

        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = content
        card.addSubview(scroll)

        weatherCanvas.isHidden = true
        weatherCanvas.onSelectDay = { [weak self] day in
            self?.selectForecastDay(day)
        }
        content.addSubview(weatherCanvas)

        [dateLabel, titleLabel, bodyLabel, sourceLabel, badge].forEach {
            $0.isBezeled = false
            $0.drawsBackground = false
            $0.isEditable = false
            $0.maximumNumberOfLines = 0
            $0.lineBreakMode = .byWordWrapping
            ($0 === dateLabel ? card : content).addSubview($0)
        }

        prints.isBordered = false
        prints.wantsLayer = true
        prints.layer?.cornerRadius = 11
        prints.layer?.borderWidth = 0.75
        prints.target = self
        prints.action = #selector(openPrints)
        prints.toolTip = "每季六印，集齐可保存壁纸（⌥P）"
        content.addSubview(prints)

        footerDivider.wantsLayer = true
        footerDivider.isHidden = true
        card.addSubview(footerDivider)

        footerMetaLabel.isBezeled = false
        footerMetaLabel.drawsBackground = false
        footerMetaLabel.isEditable = false
        footerMetaLabel.lineBreakMode = .byTruncatingTail
        footerMetaLabel.font = .systemFont(ofSize: 10, weight: .regular)
        footerMetaLabel.isHidden = true
        card.addSubview(footerMetaLabel)

        configureActionPill(linkButton, action: #selector(runPrimaryAction))
        card.addSubview(linkButton)

        configureActionPill(secondaryButton, action: #selector(runSecondaryAction))
        secondaryButton.isHidden = true
        card.addSubview(secondaryButton)

        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "关闭详情")
        closeButton.isBordered = false
        closeButton.toolTip = "关闭详情（Esc）"
        closeButton.keyEquivalent = "\u{1b}"
        closeButton.target = self
        closeButton.action = #selector(dismiss)
        card.addSubview(closeButton)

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

    private func configureActionPill(_ button: NSButton, action: Selector) {
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.cornerRadius = 9
        button.layer?.borderWidth = 0.75
        button.imagePosition = .imageLeft
        button.imageHugsTitle = true
        button.target = self
        button.action = action
    }

    private func selectForecastDay(_ day: CivilDate) {
        guard day != currentDay else { return }
        onSelectDay?(day)
    }

    func show(day: CivilDate, today: CivilDate, look: PaperLook = PaperLook.current(systemDark: false)) {
        showsWeather = false
        currentDay = day
        currentToday = today
        currentLook = look
        cancelCooldownTimer()
        weatherCanvas.isHidden = true
        footerMetaLabel.isHidden = true
        footerDivider.isHidden = true

        apply(look: look, day: day, primaryTitle: "查看发行说明 ↗", primarySymbol: nil, secondaryTitle: nil, secondarySymbol: nil)
        let copy = NewsRepository.shared.card(for: day, today: today)
        let newsState = NewsRepository.shared.state(for: day, today: today)
        dateLabel.stringValue = "\(day)  ·  \(copy.tag)"
        titleLabel.stringValue = copy.title
        announceSummary = "\(dateLabel.stringValue)，\(titleLabel.stringValue)"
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
                apply(look: look, day: day, primaryTitle: primaryTitle, primarySymbol: nil, secondaryTitle: nil, secondarySymbol: nil)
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
        let nearby = WeatherRepository.shared.nearbyForecast(around: day, today: today, maxDays: 5)
        let busy = WeatherRepository.shared.isRefreshing
        let retryAt = WeatherRepository.shared.nextRetryDate
        let primaryTitle = busy ? "刷新中…" : (retryAt != nil ? "冷却中" : "刷新天气")
        let needsSettings = state == .hidden || state == .needsSetup

        apply(
            look: look,
            day: day,
            primaryTitle: needsSettings ? "天气设置…" : primaryTitle,
            primarySymbol: needsSettings ? "slider.horizontal.3" : "arrow.clockwise",
            secondaryTitle: needsSettings ? nil : "更改城市",
            secondarySymbol: needsSettings ? nil : "mappin.and.ellipse"
        )

        [dateLabel, badge, titleLabel, bodyLabel, sourceLabel].forEach { $0.isHidden = true }
        weatherCanvas.isHidden = false
        weatherCanvas.configure(WeatherSheetSnapshot(
            day: day,
            today: today,
            lunar: lunar,
            unit: unit,
            state: state,
            nearby: nearby,
            busy: busy,
            theme: currentTheme
        ))

        let metaParts = Self.footerMetaLine(state: state, day: day, today: today, retryAt: retryAt, busy: busy)
        footerMetaLabel.stringValue = metaParts
        footerMetaLabel.isHidden = metaParts.isEmpty
        footerDivider.isHidden = false

        switch state {
        case .available(let weather, let location, let isLiveToday, _):
            let primaryTemp = unit.formatted(isLiveToday ? (weather.currentTempC ?? weather.tempMaxC) : weather.tempMaxC, includeUnitLetter: true)
            announceSummary = "公历 \(day.year)年\(day.month)月\(day.day)日 \(weekday)，\(lunar.fullDescription)，\(location.displayName) \(primaryTemp) \(weather.condition.label)"
        case .needsSetup:
            announceSummary = "\(day.month)月\(day.day)日，尚未设置天气城市"
        case .hidden:
            announceSummary = "\(day.month)月\(day.day)日，天气已隐藏"
        case .loading:
            announceSummary = "\(day.month)月\(day.day)日，\(busy ? "正在获取天气" : "尚未获取天气")"
        case .outOfRange:
            announceSummary = "\(day.month)月\(day.day)日，该日期暂无天气数据"
        case .unavailable:
            announceSummary = "\(day.month)月\(day.day)日，天气暂不可用"
        }

        sourceURL = nil
        primaryAction = { [weak self] in
            guard !WeatherRepository.shared.isRefreshing, WeatherRepository.shared.nextRetryDate == nil else { return }
            (NSApp.delegate as? AppDelegate)?.refreshWeather()
            self?.showAlmanacAndWeather(day: day, today: today, look: look)
        }
        secondaryAction = { [weak self] in
            self?.dismiss()
            (NSApp.delegate as? AppDelegate)?.openCityPreferences()
        }
        if needsSettings {
            primaryAction = secondaryAction
        } else if state != .outOfRange, let retryAt, !busy {
            scheduleCooldownRefresh(at: retryAt)
        }

        linkButton.isHidden = state == .outOfRange
        linkButton.isEnabled = needsSettings || (!busy && retryAt == nil)
        secondaryButton.isHidden = needsSettings || linkButton.isHidden
        presentPanel()
    }

    private static func footerMetaLine(state: WeatherDisplayState, day: CivilDate, today: CivilDate, retryAt: Date?, busy: Bool) -> String {
        switch state {
        case .available(let weather, _, let isLiveToday, let offline):
            let formatter = DateFormatter()
            formatter.dateFormat = "M月d日 HH:mm"
            let timeText = formatter.string(from: weather.updatedAt)
            let modeText = offline ? "缓存" : (isLiveToday ? "实况" : (day < today ? "历史" : "预报"))
            if let retryAt, !busy {
                return "\(modeText) \(timeText) · \(FeedBackoff.shortRetryText(retryAt))后可刷新"
            }
            return "\(modeText)更新于 \(timeText) · Open‑Meteo"
        case .loading, .unavailable:
            if let retryAt, !busy {
                return "Open‑Meteo · \(FeedBackoff.shortRetryText(retryAt))后可重试"
            }
            return "数据来源 · Open‑Meteo"
        case .outOfRange:
            return "农历与二十四节气支持全年份离线查看"
        case .hidden, .needsSetup:
            return ""
        }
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
            .announcement: announceSummary,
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

    func containsCard(_ point: CGPoint) -> Bool { !isHidden && cardShell.frame.contains(point) }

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

    private func updateCardMetrics() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        if showsWeather {
            updateWeatherCardMetrics()
        } else {
            updateNewsCardMetrics()
        }
    }

    private func updateWeatherCardMetrics() {
        let sx = bounds.width / DesignMetrics.sceneWidth
        let sy = bounds.height / DesignMetrics.sceneHeight
        let paper = CGRect(
            x: DesignMetrics.paperOriginX * sx,
            y: DesignMetrics.paperOriginY * sy,
            width: DesignMetrics.paperWidth * sx,
            height: DesignMetrics.paperHeight * sy
        )
        let width = max(210, (paper.width - 18 * sx).rounded())
        let maxHeight = max(200, (paper.height - 22 * sy).rounded())
        let inset: CGFloat = width < 260 ? 13 : 16
        let oldY = scroll.contentView.bounds.minY

        let hasButtons = !linkButton.isHidden
        let hasMeta = !footerMetaLabel.isHidden
        let buttonHeight: CGFloat = 30
        let footerTopPad: CGFloat = 9
        let metaHeight: CGFloat = hasMeta ? 15 : 0
        let metaGap: CGFloat = (hasMeta && hasButtons) ? 7 : 0
        let footerBottomPad: CGFloat = 12
        let footerHeight = footerTopPad + metaHeight + metaGap + (hasButtons ? buttonHeight : 0) + footerBottomPad

        let gutter: CGFloat = scroll.scrollerStyle == .legacy ? 14 : 0
        let canvasWidth = max(180, width - gutter)
        let canvasHeight = weatherCanvas.preferredHeight(forWidth: canvasWidth, inset: inset)
        let height = min(maxHeight, canvasHeight + footerHeight)

        cardShell.frame = NSRect(
            x: floor(paper.midX - width / 2),
            y: floor(paper.midY - height / 2),
            width: width,
            height: height
        )
        card.frame = cardShell.bounds

        closeButton.frame = NSRect(x: width - 35, y: 10, width: 26, height: 26)
        scroll.frame = NSRect(x: 0, y: 0, width: width, height: max(1, height - footerHeight))
        content.frame = NSRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)
        weatherCanvas.frame = NSRect(x: 0, y: 0, width: canvasWidth, height: canvasHeight)
        weatherCanvas.contentInset = inset

        prints.isHidden = false
        let printsFrame = weatherCanvas.printsButtonFrame(forWidth: canvasWidth, inset: inset)
        prints.frame = printsFrame

        let footerY = height - footerHeight
        footerDivider.frame = NSRect(x: inset, y: footerY, width: width - inset * 2, height: 0.75)

        var curY = footerY + footerTopPad
        if hasMeta {
            footerMetaLabel.frame = NSRect(x: inset, y: curY, width: width - inset * 2, height: metaHeight)
            curY += metaHeight + metaGap
        }

        if hasButtons {
            let availWidth = width - inset * 2
            if secondaryButton.isHidden {
                linkButton.frame = NSRect(x: inset, y: curY, width: availWidth, height: buttonHeight)
            } else {
                let gap: CGFloat = 8
                let each = floor((availWidth - gap) / 2)
                linkButton.frame = NSRect(x: inset, y: curY, width: each, height: buttonHeight)
                secondaryButton.frame = NSRect(x: inset + each + gap, y: curY, width: availWidth - each - gap, height: buttonHeight)
            }
        }

        scroll.contentView.scroll(to: NSPoint(x: 0, y: max(0, min(oldY, canvasHeight - scroll.contentView.bounds.height))))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    // Keep the date, close control and actions outside the scrolling document for AI Events view.
    private func updateNewsCardMetrics() {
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
        prints.isHidden = true
        for label in [badge, titleLabel, bodyLabel, sourceLabel] {
            if !label.stringValue.isEmpty && y > 0 { y += 9 }
            y = place(label, x: 0, y: y, width: textWidth)
        }

        linkButton.sizeToFit()
        let footer: CGFloat = linkButton.isHidden ? 16 : 44
        let height = min(maxHeight, header + y + footer)
        cardShell.frame = NSRect(x: floor(bounds.midX - width / 2), y: floor(bounds.midY - height / 2),
                                 width: width, height: height)
        card.frame = cardShell.bounds
        scroll.frame = NSRect(x: inset, y: header, width: width - inset, height: max(1, height - header - footer))
        content.frame = NSRect(x: 0, y: 0, width: textWidth, height: y)
        linkButton.frame = NSRect(x: inset, y: height - footer + 8, width: max(116, linkButton.frame.width + 20), height: 28)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: max(0, min(oldY, y - scroll.contentView.bounds.height))))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    private func apply(
        look: PaperLook,
        day: CivilDate,
        primaryTitle: String,
        primarySymbol: String?,
        secondaryTitle: String?,
        secondarySymbol: String?
    ) {
        let theme = PaperTheme.resolve(day: day, dark: look.dark, festivalEnabled: look.festivalEnabled)
        currentTheme = theme
        let dark = theme.kind != .ivory
        let appearanceName: NSAppearance.Name = theme.kind == .ivory ? .aqua : .darkAqua
        if card.appearance?.name != appearanceName { card.appearance = NSAppearance(named: appearanceName) }
        card.layer?.backgroundColor = theme.paper.cgColor
        card.layer?.borderColor = theme.accent.withAlphaComponent(dark ? 0.34 : 0.25).cgColor

        dateLabel.textColor = theme.accent
        titleLabel.textColor = theme.ink
        bodyLabel.textColor = theme.ink
        sourceLabel.textColor = theme.muted
        badge.textColor = theme.muted
        footerMetaLabel.textColor = theme.muted.withAlphaComponent(0.9)
        footerDivider.layer?.backgroundColor = theme.muted.withAlphaComponent(dark ? 0.18 : 0.14).cgColor
        closeButton.contentTintColor = theme.muted.withAlphaComponent(0.85)

        let sealColor = theme.festive ? theme.accent : (dark ? NSColor(hex: 0xd98a73) : NSColor(hex: 0xa64633))
        prints.layer?.backgroundColor = sealColor.withAlphaComponent(dark ? 0.16 : 0.09).cgColor
        prints.layer?.borderColor = sealColor.withAlphaComponent(dark ? 0.36 : 0.26).cgColor
        prints.attributedTitle = NSAttributedString(
            string: "岁时印谱 →",
            attributes: [
                .foregroundColor: sealColor,
                .font: NSFont.systemFont(ofSize: 11, weight: .semibold)
            ]
        )

        linkButton.isEnabled = true
        linkButton.layer?.backgroundColor = theme.accent.withAlphaComponent(dark ? 0.20 : 0.12).cgColor
        linkButton.layer?.borderColor = theme.accent.withAlphaComponent(dark ? 0.42 : 0.28).cgColor
        linkButton.contentTintColor = theme.accent
        let symbolConfig = NSImage.SymbolConfiguration(pointSize: 11, weight: .semibold)
        linkButton.image = primarySymbol.flatMap {
            NSImage(systemSymbolName: $0, accessibilityDescription: nil)?.withSymbolConfiguration(symbolConfig)
        }
        linkButton.attributedTitle = NSAttributedString(
            string: primarySymbol == nil ? primaryTitle : " " + primaryTitle,
            attributes: [
                .foregroundColor: theme.accent,
                .font: NSFont.systemFont(ofSize: 12, weight: .semibold)
            ]
        )

        if let secondaryTitle {
            secondaryButton.layer?.backgroundColor = theme.cardFill.withAlphaComponent(dark ? 0.55 : 0.72).cgColor
            secondaryButton.layer?.borderColor = theme.muted.withAlphaComponent(dark ? 0.28 : 0.20).cgColor
            secondaryButton.contentTintColor = theme.ink.withAlphaComponent(0.84)
            let secConfig = NSImage.SymbolConfiguration(pointSize: 11, weight: .medium)
            secondaryButton.image = secondarySymbol.flatMap {
                NSImage(systemSymbolName: $0, accessibilityDescription: nil)?.withSymbolConfiguration(secConfig)
            }
            secondaryButton.attributedTitle = NSAttributedString(
                string: secondarySymbol == nil ? secondaryTitle : " " + secondaryTitle,
                attributes: [
                    .foregroundColor: theme.ink.withAlphaComponent(0.86),
                    .font: NSFont.systemFont(ofSize: 12, weight: .medium)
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

// MARK: - Editorial Weather & Almanac Canvas

private final class WeatherSheetCanvas: NSView {
    struct MetricTile {
        let symbol: String
        let label: String
        let value: String
        let cue: String?
        let fillFraction: CGFloat?
    }

    var onSelectDay: ((CivilDate) -> Void)?
    var contentInset: CGFloat = 16 {
        didSet { if contentInset != oldValue { needsDisplay = true } }
    }

    private var snapshot: WeatherSheetSnapshot?
    private var forecastRects: [(day: CivilDate, rect: CGRect)] = []
    private var hoveredForecastDay: CivilDate? {
        didSet { if hoveredForecastDay != oldValue { needsDisplay = true } }
    }
    private var trackingArea: NSTrackingArea?

    override var isFlipped: Bool { true }

    func configure(_ snapshot: WeatherSheetSnapshot) {
        self.snapshot = snapshot
        self.hoveredForecastDay = nil
        window?.invalidateCursorRects(for: self)
        needsDisplay = true
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea { removeTrackingArea(trackingArea) }
        let area = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(area)
        trackingArea = area
    }

    override func resetCursorRects() {
        super.resetCursorRects()
        guard let currentDay = snapshot?.day else { return }
        for item in forecastRects where item.day != currentDay {
            addCursorRect(item.rect, cursor: .pointingHand)
        }
    }

    override func mouseMoved(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        hoveredForecastDay = forecastRects.first(where: { $0.rect.contains(pt) })?.day
    }

    override func mouseExited(with event: NSEvent) {
        hoveredForecastDay = nil
    }

    override func mouseUp(with event: NSEvent) {
        let pt = convert(event.locationInWindow, from: nil)
        if let hit = forecastRects.first(where: { $0.rect.contains(pt) }), hit.day != snapshot?.day {
            onSelectDay?(hit.day)
        }
    }

    private func heroHeight(forWidth width: CGFloat) -> CGFloat {
        guard let snapshot else { return 120 }
        switch snapshot.state {
        case .available:
            return width < 245 ? 124 : 132
        default:
            return width < 245 ? 124 : 136
        }
    }

    private func almanacHeight() -> CGFloat { 50 }

    private func metricTiles(for snapshot: WeatherSheetSnapshot) -> [MetricTile] {
        guard case .available(let weather, _, let isLiveToday, _) = snapshot.state else { return [] }
        let unit = snapshot.unit
        var tiles: [MetricTile] = []
        if isLiveToday, let apparent = weather.apparentTempC {
            tiles.append(MetricTile(
                symbol: "thermometer.medium",
                label: "体感温度",
                value: unit.formatted(apparent, includeUnitLetter: true),
                cue: weather.apparentFeelLabel,
                fillFraction: nil
            ))
        }
        if isLiveToday, let humidity = weather.humidity {
            tiles.append(MetricTile(
                symbol: "humidity",
                label: "相对湿度",
                value: "\(humidity)%",
                cue: weather.humidityFeelLabel,
                fillFraction: CGFloat(max(0, min(100, humidity))) / 100.0
            ))
        }
        if isLiveToday, let wind = weather.windSpeedKmh {
            tiles.append(MetricTile(
                symbol: "wind",
                label: "风速",
                value: String(format: "%.0f km/h", wind),
                cue: weather.windLevelLabel,
                fillFraction: nil
            ))
        }
        if let precip = weather.precipitationProbability {
            tiles.append(MetricTile(
                symbol: "drop",
                label: "降水概率",
                value: "\(precip)%",
                cue: weather.precipitationFeelLabel,
                fillFraction: CGFloat(max(0, min(100, precip))) / 100.0
            ))
        }
        if !isLiveToday {
            let spread = max(0, (unit.convert(weather.tempMaxC) - unit.convert(weather.tempMinC)).rounded())
            let spreadUnit = unit == .celsius ? "°C" : "°F"
            let spreadCue = (weather.tempMaxC - weather.tempMinC) >= 10 ? "温差较大" : "温差平缓"
            tiles.insert(MetricTile(
                symbol: "arrow.up.and.down",
                label: "昼夜温差",
                value: "\(Int(spread))\(spreadUnit)",
                cue: spreadCue,
                fillFraction: nil
            ), at: 0)
        }
        return tiles
    }

    func printsButtonFrame(forWidth width: CGFloat, inset: CGFloat) -> CGRect {
        let top = heroHeight(forWidth: width)
        let btnW: CGFloat = 78
        let btnH: CGFloat = 23
        return CGRect(x: width - inset - btnW, y: top + floor((almanacHeight() - btnH) / 2), width: btnW, height: btnH)
    }

    func preferredHeight(forWidth width: CGFloat, inset: CGFloat) -> CGFloat {
        guard let snapshot else { return 200 }
        var y = heroHeight(forWidth: width) + almanacHeight()
        let tiles = metricTiles(for: snapshot)
        if !tiles.isEmpty {
            let rows = Int(ceil(Double(tiles.count) / 2.0))
            let tileH: CGFloat = width < 245 ? 48 : 52
            let gap: CGFloat = 8
            y += 6 + CGFloat(rows) * tileH + CGFloat(max(0, rows - 1)) * gap
        }
        if case .available = snapshot.state, snapshot.nearby.count >= 2 {
            y += 10 + (width < 245 ? 58 : 62)
        }
        return y + 10
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let snapshot, let ctx = NSGraphicsContext.current?.cgContext else { return }
        let w = bounds.width
        let inset = contentInset
        let theme = snapshot.theme
        let dark = theme.kind != .ivory
        let heroH = heroHeight(forWidth: w)

        drawHeroSection(in: ctx, width: w, height: heroH, inset: inset, snapshot: snapshot, dark: dark)
        let almanacTop = heroH
        let tiles = metricTiles(for: snapshot)
        drawAlmanacBand(in: ctx, top: almanacTop, width: w, height: almanacHeight(), inset: inset, snapshot: snapshot, dark: dark, showBottomHairline: !tiles.isEmpty)

        var y = almanacTop + almanacHeight()
        if !tiles.isEmpty {
            y += 6
            let tileH: CGFloat = w < 245 ? 48 : 52
            let gap: CGFloat = 8
            let colW = (w - inset * 2 - gap) / 2
            for (index, tile) in tiles.enumerated() {
                let row = index / 2
                let col = index % 2
                let isSoloLast = (index == tiles.count - 1) && (tiles.count % 2 == 1)
                let rect = CGRect(
                    x: inset + (isSoloLast ? 0 : CGFloat(col) * (colW + gap)),
                    y: y + CGFloat(row) * (tileH + gap),
                    width: isSoloLast ? (w - inset * 2) : colW,
                    height: tileH
                )
                drawMetricTile(in: ctx, rect: rect, tile: tile, theme: theme, dark: dark)
            }
            let rows = Int(ceil(Double(tiles.count) / 2.0))
            y += CGFloat(rows) * tileH + CGFloat(max(0, rows - 1)) * gap
        }

        forecastRects = []
        if case .available = snapshot.state, snapshot.nearby.count >= 2 {
            y += 10
            let stripH: CGFloat = w < 245 ? 58 : 62
            let stripRect = CGRect(x: inset, y: y, width: w - inset * 2, height: stripH)
            drawForecastStrip(in: ctx, rect: stripRect, snapshot: snapshot, dark: dark)
        }
    }

    // MARK: - Hero Banner

    private func drawHeroSection(in ctx: CGContext, width: CGFloat, height: CGFloat, inset: CGFloat, snapshot: WeatherSheetSnapshot, dark: Bool) {
        let theme = snapshot.theme
        let atmosphere: WeatherAtmosphere
        if case .available(let weather, _, _, _) = snapshot.state {
            atmosphere = weather.condition.atmosphere
        } else {
            atmosphere = .partlyCloudy
        }

        drawAtmosphereWash(in: ctx, rect: CGRect(x: 0, y: 0, width: width, height: height + 14), atmosphere: atmosphere, theme: theme, dark: dark)

        switch snapshot.state {
        case .available(let weather, let location, let isLiveToday, let offline):
            drawAtmosphereIllustration(in: ctx, rect: CGRect(x: 0, y: 0, width: width, height: height), atmosphere: atmosphere, theme: theme, dark: dark)

            // Row 1: Location + Clean Subtitle + Live/Mode Pill
            let pinSymbol = location.isAutomatic ? "location.fill" : "mappin"
            drawSymbol(pinSymbol, in: CGRect(x: inset, y: 15.5, width: 11, height: 11), pointSize: 9.5, palette: [theme.accent], ctx: ctx)
            let cityText = location.displayName
            let cityX = inset + 15
            drawText(cityText, at: CGPoint(x: cityX, y: 26), size: 14.5, color: theme.ink, weight: .semibold, align: .left)
            let cityW = measureText(cityText, size: 14.5, weight: .semibold).width

            var cursorX = cityX + cityW + 6
            let subtitle = location.cleanSubtitle
            let badgeText = offline ? "缓存" : (isLiveToday ? "实况" : (snapshot.day < snapshot.today ? "历史" : "预报"))
            let badgeW = measureText(badgeText, size: 9.5, weight: .semibold).width + 12
            let maxRight = width - 42

            if !subtitle.isEmpty, cursorX + badgeW + 24 < maxRight {
                let availSub = maxRight - cursorX - badgeW - 8
                let subDisplay = "· \(subtitle)"
                let subW = min(availSub, measureText(subDisplay, size: 11, weight: .regular).width)
                if subW > 18 {
                    drawSingleLine(subDisplay, in: CGRect(x: cursorX, y: 14.5, width: subW, height: 15), size: 11, color: theme.muted, weight: .regular)
                    cursorX += subW + 6
                }
            }

            if cursorX + badgeW <= maxRight {
                let pillRect = CGRect(x: cursorX, y: 13.5, width: badgeW, height: 16)
                let pillColor = offline ? (dark ? NSColor(hex: 0xd9a86c) : NSColor(hex: 0x9c6b30)) : theme.accent
                ctx.saveGState()
                ctx.setFillColor(pillColor.withAlphaComponent(dark ? 0.22 : 0.13).cgColor)
                ctx.addPath(CGPath(roundedRect: pillRect, cornerWidth: 8, cornerHeight: 8, transform: nil))
                ctx.fillPath()
                ctx.restoreGState()
                drawText(badgeText, at: CGPoint(x: pillRect.midX, y: pillRect.minY + 11.8), size: 9.5, color: pillColor, weight: .semibold, align: .center)
            }

            // Row 2: Monumental Temperature + Condition + Weather Emblem
            let primaryValue = isLiveToday ? (weather.currentTempC ?? weather.tempMaxC) : weather.tempMaxC
            let tempNumber = "\(Int(snapshot.unit.convert(primaryValue).rounded()))°"
            let unitLetter = snapshot.unit == .celsius ? "C" : "F"
            let compact = width < 245
            let bigSize: CGFloat = compact ? 38 : 44

            let tempY: CGFloat = compact ? 76 : 80
            drawText(tempNumber, at: CGPoint(x: inset - 1, y: tempY), size: bigSize, color: theme.number, weight: .light, align: .left, mono: true, kern: -1.5)
            let numW = measureText(tempNumber, size: bigSize, weight: .light, mono: true, kern: -1.5).width
            drawText(unitLetter, at: CGPoint(x: inset + numW - 2, y: tempY - bigSize * 0.44), size: 13.5, color: theme.muted, weight: .medium, align: .left)

            let condX = inset + numW + 19
            let emblemSize: CGFloat = compact ? 36 : 42
            let emblemRect = CGRect(x: width - inset - emblemSize - 4, y: 42, width: emblemSize, height: emblemSize)
            let condMaxW = max(36, emblemRect.minX - condX - 6)

            if !isLiveToday {
                drawSingleLine("当日最高", in: CGRect(x: condX, y: 44, width: condMaxW, height: 14), size: 10, color: theme.accent, weight: .semibold)
                drawSingleLine(weather.condition.label, in: CGRect(x: condX, y: 58, width: condMaxW, height: 21), size: 15, color: theme.ink, weight: .semibold)
            } else {
                drawSingleLine(weather.condition.label, in: CGRect(x: condX, y: 48, width: condMaxW, height: 21), size: 15.5, color: theme.ink, weight: .semibold)
                if let feel = weather.apparentFeelLabel {
                    drawSingleLine("体感\(feel)", in: CGRect(x: condX, y: 69, width: condMaxW, height: 15), size: 11, color: theme.muted, weight: .regular)
                }
            }

            drawSymbol(
                weather.condition.symbolName,
                in: emblemRect,
                pointSize: compact ? 30 : 35,
                palette: emblemPalette(for: atmosphere, theme: theme, dark: dark),
                ctx: ctx
            )

            // Row 3: Sleek Temperature Range Bar
            drawTemperatureRangeBar(
                in: ctx,
                rect: CGRect(x: inset, y: height - 26, width: width - inset * 2, height: 16),
                weather: weather,
                unit: snapshot.unit,
                isLiveToday: isLiveToday,
                theme: theme,
                dark: dark
            )

        default:
            drawEmptyWeatherHero(in: ctx, width: width, height: height, inset: inset, snapshot: snapshot, dark: dark)
        }
    }

    private func drawAtmosphereWash(in ctx: CGContext, rect: CGRect, atmosphere: WeatherAtmosphere, theme: PaperTheme, dark: Bool) {
        let topTint: NSColor
        switch atmosphere {
        case .clear:
            topTint = dark ? NSColor(hex: 0xc99c52, alpha: 0.24) : NSColor(hex: 0xf0c97a, alpha: 0.30)
        case .partlyCloudy:
            topTint = dark ? NSColor(hex: 0x7b9b8e, alpha: 0.22) : NSColor(hex: 0xc9d9cd, alpha: 0.34)
        case .overcast, .fog:
            topTint = dark ? NSColor(hex: 0x76858a, alpha: 0.22) : NSColor(hex: 0xc6cfd1, alpha: 0.34)
        case .rain, .storm:
            topTint = dark ? NSColor(hex: 0x4c7491, alpha: 0.28) : NSColor(hex: 0x9ab8cb, alpha: 0.32)
        case .snow:
            topTint = dark ? NSColor(hex: 0x7ea5bd, alpha: 0.24) : NSColor(hex: 0xbdd4e2, alpha: 0.34)
        }

        let colors = [topTint.cgColor, theme.paper.withAlphaComponent(0).cgColor] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
        ctx.saveGState()
        ctx.clip(to: rect)
        ctx.drawLinearGradient(gradient, start: CGPoint(x: rect.midX, y: rect.minY), end: CGPoint(x: rect.midX, y: rect.maxY), options: [])
        ctx.restoreGState()
    }

    private func drawAtmosphereIllustration(in ctx: CGContext, rect: CGRect, atmosphere: WeatherAtmosphere, theme: PaperTheme, dark: Bool) {
        ctx.saveGState()
        ctx.clip(to: rect)
        let center = CGPoint(x: rect.maxX - 42, y: 62)

        switch atmosphere {
        case .clear:
            let haloColor = dark ? NSColor(hex: 0xf4cf82) : NSColor(hex: 0xebb955)
            let colors = [haloColor.withAlphaComponent(dark ? 0.24 : 0.30).cgColor, haloColor.withAlphaComponent(0).cgColor] as CFArray
            if let radial = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) {
                ctx.drawRadialGradient(radial, startCenter: center, startRadius: 4, endCenter: center, endRadius: 72, options: [])
            }
            ctx.setStrokeColor(haloColor.withAlphaComponent(dark ? 0.14 : 0.20).cgColor)
            ctx.setLineWidth(0.75)
            ctx.strokeEllipse(in: CGRect(x: center.x - 32, y: center.y - 32, width: 64, height: 64))
            ctx.strokeEllipse(in: CGRect(x: center.x - 48, y: center.y - 48, width: 96, height: 96))

        case .partlyCloudy, .overcast:
            let cloudTint = dark ? NSColor(calibratedWhite: 0.92, alpha: 0.08) : NSColor(hex: 0x6f8479, alpha: 0.09)
            ctx.setFillColor(cloudTint.cgColor)
            ctx.fillEllipse(in: CGRect(x: center.x - 42, y: center.y - 26, width: 58, height: 34))
            ctx.fillEllipse(in: CGRect(x: center.x - 12, y: center.y - 32, width: 52, height: 36))
            ctx.fillEllipse(in: CGRect(x: center.x - 56, y: center.y - 12, width: 78, height: 26))

        case .rain, .storm:
            let rainTint = dark ? NSColor(hex: 0x9ac6e2, alpha: 0.20) : NSColor(hex: 0x4c7c9b, alpha: 0.16)
            ctx.setStrokeColor(rainTint.cgColor)
            ctx.setLineWidth(1.1)
            ctx.setLineCap(.round)
            for i in 0..<6 {
                let x = rect.maxX - 96 + CGFloat(i) * 16
                let y = 26 + CGFloat((i * 11) % 24)
                ctx.move(to: CGPoint(x: x, y: y))
                ctx.addLine(to: CGPoint(x: x - 6, y: y + 18))
            }
            ctx.strokePath()

        case .snow:
            let snowTint = dark ? NSColor(hex: 0xd6ebf7, alpha: 0.25) : NSColor(hex: 0x6994b0, alpha: 0.20)
            ctx.setFillColor(snowTint.cgColor)
            let dots: [(CGFloat, CGFloat, CGFloat)] = [
                (-66, -24, 2.4), (-38, -32, 3.0), (-14, -18, 2.0),
                (-54, 8, 2.8), (-20, 22, 2.4), (-78, 12, 2.0), (14, -10, 2.6)
            ]
            for (dx, dy, r) in dots {
                ctx.fillEllipse(in: CGRect(x: center.x + dx - r, y: center.y + dy - r, width: r * 2, height: r * 2))
            }

        case .fog:
            let mistTint = dark ? NSColor(calibratedWhite: 0.9, alpha: 0.12) : NSColor(hex: 0x6f807c, alpha: 0.12)
            ctx.setStrokeColor(mistTint.cgColor)
            ctx.setLineWidth(2.2)
            ctx.setLineCap(.round)
            for (i, offset) in [-18, -4, 10].enumerated() {
                let len: CGFloat = CGFloat(66 - i * 10)
                ctx.move(to: CGPoint(x: center.x - len * 0.7, y: center.y + CGFloat(offset)))
                ctx.addLine(to: CGPoint(x: center.x + len * 0.3, y: center.y + CGFloat(offset)))
            }
            ctx.strokePath()
        }
        ctx.restoreGState()
    }

    private func emblemPalette(for atmosphere: WeatherAtmosphere, theme: PaperTheme, dark: Bool) -> [NSColor] {
        switch atmosphere {
        case .clear:
            return [dark ? NSColor(hex: 0xf4c868) : NSColor(hex: 0xd9922b)]
        case .partlyCloudy:
            return [dark ? NSColor(hex: 0xd4dfd8) : NSColor(hex: 0x5c7268), dark ? NSColor(hex: 0xf2c36b) : NSColor(hex: 0xd9922b)]
        case .overcast, .fog:
            return [dark ? NSColor(hex: 0xb9c7c9) : NSColor(hex: 0x687b7d)]
        case .rain:
            return [dark ? NSColor(hex: 0xb8cdd9) : NSColor(hex: 0x52738a), dark ? NSColor(hex: 0x7ab9de) : NSColor(hex: 0x3b7aa3)]
        case .storm:
            return [dark ? NSColor(hex: 0xaabcc9) : NSColor(hex: 0x486275), dark ? NSColor(hex: 0xf2c464) : NSColor(hex: 0xd48e24)]
        case .snow:
            return [dark ? NSColor(hex: 0xd0e6f5) : NSColor(hex: 0x5b89a8), dark ? NSColor(hex: 0x99cae8) : NSColor(hex: 0x4b87ad)]
        }
    }

    private func drawTemperatureRangeBar(
        in ctx: CGContext,
        rect: CGRect,
        weather: DailyWeather,
        unit: TemperatureUnit,
        isLiveToday: Bool,
        theme: PaperTheme,
        dark: Bool
    ) {
        let minText = "低 \(unit.formatted(weather.tempMinC))"
        let maxText = "高 \(unit.formatted(weather.tempMaxC))"
        let minW = ceil(measureText(minText, size: 10.5, weight: .medium, mono: true).width)
        let maxW = ceil(measureText(maxText, size: 10.5, weight: .semibold, mono: true).width)

        drawText(minText, at: CGPoint(x: rect.minX, y: rect.minY + 11.5), size: 10.5, color: theme.muted, weight: .medium, align: .left, mono: true)
        drawText(maxText, at: CGPoint(x: rect.maxX, y: rect.minY + 11.5), size: 10.5, color: theme.ink, weight: .semibold, align: .right, mono: true)

        let trackX = rect.minX + minW + 10
        let trackW = max(36, rect.maxX - maxW - 10 - trackX)
        let trackH: CGFloat = 5
        let trackRect = CGRect(x: trackX, y: rect.midY - trackH / 2, width: trackW, height: trackH)
        let trackPath = CGPath(roundedRect: trackRect, cornerWidth: trackH / 2, cornerHeight: trackH / 2, transform: nil)

        ctx.saveGState()
        ctx.addPath(trackPath)
        ctx.clip()
        let cool = (dark ? NSColor(hex: 0x6ea6c9) : NSColor(hex: 0x5d93b5)).cgColor
        let mid = theme.accent.withAlphaComponent(0.85).cgColor
        let warm = (dark ? NSColor(hex: 0xe3a85c) : NSColor(hex: 0xd98a3b)).cgColor
        if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [cool, mid, warm] as CFArray, locations: [0, 0.5, 1]) {
            ctx.drawLinearGradient(grad, start: CGPoint(x: trackRect.minX, y: trackRect.midY), end: CGPoint(x: trackRect.maxX, y: trackRect.midY), options: [])
        }
        ctx.restoreGState()

        if isLiveToday, let current = weather.currentTempC {
            let span = max(0.5, weather.tempMaxC - weather.tempMinC)
            let t = CGFloat(max(0, min(1, (current - weather.tempMinC) / span)))
            let dotX = trackRect.minX + t * trackRect.width
            let dotR: CGFloat = 4.2
            let dotRect = CGRect(x: dotX - dotR, y: trackRect.midY - dotR, width: dotR * 2, height: dotR * 2)
            ctx.saveGState()
            ctx.setFillColor(theme.paper.cgColor)
            ctx.fillEllipse(in: dotRect.insetBy(dx: -1.5, dy: -1.5))
            ctx.setFillColor(theme.ink.cgColor)
            ctx.fillEllipse(in: dotRect)
            ctx.restoreGState()
        }
    }

    private func drawEmptyWeatherHero(in ctx: CGContext, width: CGFloat, height: CGFloat, inset: CGFloat, snapshot: WeatherSheetSnapshot, dark: Bool) {
        let theme = snapshot.theme
        let symbol: String
        let title: String
        let detail: String
        switch snapshot.state {
        case .needsSetup:
            symbol = "location.magnifyingglass"
            title = "选择天气城市"
            detail = "可在偏好设置手动选城，或开启自动定位获取实况。"
        case .hidden:
            symbol = "eye.slash"
            title = "天气已隐藏"
            detail = "可在偏好设置中随时恢复台历天气显示。"
        case .loading:
            symbol = "cloud.sun"
            title = snapshot.busy ? "正在获取天气" : "尚未获取天气"
            detail = snapshot.busy ? "正在查询当地实况与未来数日预报…" : "点击下方刷新天气，查询实况与近期预报。"
        case .outOfRange:
            symbol = "sun.horizon"
            title = "该日期暂无天气"
            detail = "天气记录覆盖过去 31 天至未来 15 天。"
        case .unavailable:
            symbol = "cloud.slash"
            title = "天气暂不可用"
            detail = "网络连接或定位未就绪，可重试刷新或手动选城。"
        case .available:
            return
        }

        let badgeSize: CGFloat = 42
        let badgeRect = CGRect(x: (width - badgeSize) / 2, y: 22, width: badgeSize, height: badgeSize)
        ctx.saveGState()
        ctx.setFillColor(theme.accent.withAlphaComponent(dark ? 0.16 : 0.10).cgColor)
        ctx.fillEllipse(in: badgeRect)
        ctx.restoreGState()
        drawSymbol(symbol, in: badgeRect.insetBy(dx: 9, dy: 9), pointSize: 20, palette: [theme.accent], ctx: ctx)

        drawText(title, at: CGPoint(x: width / 2, y: 84), size: 15.5, color: theme.ink, weight: .semibold, align: .center)
        drawWrappedCentered(detail, in: CGRect(x: inset + 8, y: 92, width: width - (inset + 8) * 2, height: 34), size: 11.5, color: theme.muted)
    }

    // MARK: - Almanac & 岁时印谱 Band

    private func drawAlmanacBand(in ctx: CGContext, top: CGFloat, width: CGFloat, height: CGFloat, inset: CGFloat, snapshot: WeatherSheetSnapshot, dark: Bool, showBottomHairline: Bool) {
        let theme = snapshot.theme
        let hairline = theme.muted.withAlphaComponent(dark ? 0.18 : 0.13).cgColor
        drawHairline(in: ctx, from: CGPoint(x: inset, y: top), to: CGPoint(x: width - inset, y: top), color: hairline)
        if showBottomHairline {
            drawHairline(in: ctx, from: CGPoint(x: inset, y: top + height), to: CGPoint(x: width - inset, y: top + height), color: hairline)
        }

        let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
        let weekday = "星期\(weekdays[snapshot.day.weekday() - 1])"
        let solarLine = "\(snapshot.day.year)年\(snapshot.day.month)月\(snapshot.day.day)日 · \(weekday)"
        let maxTextW = max(80, width - inset * 2 - 86)

        drawSingleLine(solarLine, in: CGRect(x: inset, y: top + 8, width: maxTextW, height: 14), size: 10.5, color: theme.muted, weight: .medium)
        if let holiday = ChinaHolidayCalendar.entry(for: snapshot.day) {
            let solarW = measureText(solarLine, size: 10.5, weight: .medium).width
            let tagText = holiday.shortTag
            let tagW: CGFloat = 15
            let tagX = inset + solarW + 5
            if tagX + tagW <= inset + maxTextW {
                let tagRect = CGRect(x: tagX, y: top + 7.5, width: tagW, height: 14.5)
                let tagColor = holiday.isRestDay
                    ? (dark ? NSColor(hex: 0xf0bd82) : NSColor(hex: 0xa64633))
                    : theme.muted
                ctx.saveGState()
                ctx.setFillColor(tagColor.withAlphaComponent(dark ? 0.22 : 0.13).cgColor)
                ctx.addPath(CGPath(roundedRect: tagRect, cornerWidth: 3.5, cornerHeight: 3.5, transform: nil))
                ctx.fillPath()
                ctx.restoreGState()
                drawText(tagText, at: CGPoint(x: tagRect.midX, y: tagRect.minY + 10.6), size: 8.8, color: tagColor, weight: .semibold, align: .center)
            }
        }

        let lunarLine = "\(snapshot.lunar.yearCaption) · \(snapshot.lunar.shortDate)"
        drawSingleLine(lunarLine, in: CGRect(x: inset, y: top + 24, width: maxTextW, height: 18), size: 13, color: theme.ink, weight: .semibold)

        if let badge = snapshot.lunar.highlightBadge {
            let lunarW = measureText(lunarLine, size: 13, weight: .semibold).width
            let badgeW = measureText(badge, size: 9.5, weight: .semibold).width + 10
            let badgeX = inset + lunarW + 6
            if badgeX + badgeW <= inset + maxTextW {
                let pillRect = CGRect(x: badgeX, y: top + 24.5, width: badgeW, height: 15.5)
                let sealColor = theme.festive ? theme.accent : (dark ? NSColor(hex: 0xd98a73) : NSColor(hex: 0xa64633))
                ctx.saveGState()
                ctx.setFillColor(sealColor.withAlphaComponent(dark ? 0.22 : 0.12).cgColor)
                ctx.addPath(CGPath(roundedRect: pillRect, cornerWidth: 4.5, cornerHeight: 4.5, transform: nil))
                ctx.fillPath()
                ctx.restoreGState()
                drawText(badge, at: CGPoint(x: pillRect.midX, y: pillRect.minY + 11.4), size: 9.5, color: sealColor, weight: .semibold, align: .center)
            }
        }
    }

    // MARK: - Metric Tiles

    private func drawMetricTile(in ctx: CGContext, rect: CGRect, tile: MetricTile, theme: PaperTheme, dark: Bool) {
        let path = CGPath(roundedRect: rect, cornerWidth: 11, cornerHeight: 11, transform: nil)
        ctx.saveGState()
        ctx.setFillColor(theme.cardFill.withAlphaComponent(dark ? 0.56 : 0.68).cgColor)
        ctx.addPath(path)
        ctx.fillPath()
        ctx.setStrokeColor(theme.muted.withAlphaComponent(dark ? 0.16 : 0.12).cgColor)
        ctx.setLineWidth(0.65)
        ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: 0.35, dy: 0.35), cornerWidth: 11, cornerHeight: 11, transform: nil))
        ctx.strokePath()
        ctx.restoreGState()

        let pad: CGFloat = 10
        drawSymbol(tile.symbol, in: CGRect(x: rect.minX + pad, y: rect.minY + 8, width: 11.5, height: 11.5), pointSize: 9.5, palette: [theme.accent], ctx: ctx)
        drawText(tile.label, at: CGPoint(x: rect.minX + pad + 15, y: rect.minY + 17.2), size: 10, color: theme.muted, weight: .medium, align: .left)

        if let cue = tile.cue {
            drawText(cue, at: CGPoint(x: rect.maxX - pad, y: rect.minY + 17.2), size: 9.5, color: theme.accent, weight: .semibold, align: .right)
        }

        let valueY = tile.fillFraction == nil ? rect.maxY - 11 : rect.maxY - 14.5
        drawText(tile.value, at: CGPoint(x: rect.minX + pad, y: valueY), size: 16, color: theme.ink, weight: .semibold, align: .left, mono: true)

        if let fraction = tile.fillFraction {
            let barRect = CGRect(x: rect.minX + pad, y: rect.maxY - 8.5, width: rect.width - pad * 2, height: 3)
            ctx.saveGState()
            ctx.setFillColor(theme.muted.withAlphaComponent(dark ? 0.22 : 0.15).cgColor)
            ctx.addPath(CGPath(roundedRect: barRect, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
            ctx.fillPath()
            let fillW = max(fraction > 0 ? 4 : 0, barRect.width * fraction)
            if fillW > 0 {
                let fillRect = CGRect(x: barRect.minX, y: barRect.minY, width: fillW, height: barRect.height)
                ctx.setFillColor(theme.accent.withAlphaComponent(0.85).cgColor)
                ctx.addPath(CGPath(roundedRect: fillRect, cornerWidth: 1.5, cornerHeight: 1.5, transform: nil))
                ctx.fillPath()
            }
            ctx.restoreGState()
        }
    }

    // MARK: - 5-Day Mini Forecast Strip

    private func drawForecastStrip(in ctx: CGContext, rect: CGRect, snapshot: WeatherSheetSnapshot, dark: Bool) {
        let theme = snapshot.theme
        let items = snapshot.nearby
        guard !items.isEmpty else { return }

        ctx.saveGState()
        ctx.setFillColor(theme.cardFill.withAlphaComponent(dark ? 0.42 : 0.54).cgColor)
        ctx.addPath(CGPath(roundedRect: rect, cornerWidth: 11, cornerHeight: 11, transform: nil))
        ctx.fillPath()
        ctx.setStrokeColor(theme.muted.withAlphaComponent(dark ? 0.16 : 0.12).cgColor)
        ctx.setLineWidth(0.65)
        ctx.addPath(CGPath(roundedRect: rect.insetBy(dx: 0.35, dy: 0.35), cornerWidth: 11, cornerHeight: 11, transform: nil))
        ctx.strokePath()
        ctx.restoreGState()

        let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
        let pad: CGFloat = 4
        let colW = (rect.width - pad * 2) / CGFloat(items.count)
        var rects: [(CivilDate, CGRect)] = []

        for (i, entry) in items.enumerated() {
            let cell = CGRect(x: rect.minX + pad + CGFloat(i) * colW, y: rect.minY + 4, width: colW, height: rect.height - 8)
            rects.append((entry.day, cell))
            let isSelected = entry.day == snapshot.day
            let isHovered = entry.day == hoveredForecastDay && !isSelected

            if isSelected || isHovered {
                let highlight = cell.insetBy(dx: 1.5, dy: 0)
                ctx.saveGState()
                let alpha: CGFloat = isSelected ? (dark ? 0.22 : 0.13) : (dark ? 0.11 : 0.07)
                ctx.setFillColor(theme.accent.withAlphaComponent(alpha).cgColor)
                ctx.addPath(CGPath(roundedRect: highlight, cornerWidth: 8, cornerHeight: 8, transform: nil))
                ctx.fillPath()
                if isSelected {
                    ctx.setStrokeColor(theme.accent.withAlphaComponent(0.32).cgColor)
                    ctx.setLineWidth(0.7)
                    ctx.addPath(CGPath(roundedRect: highlight.insetBy(dx: 0.35, dy: 0.35), cornerWidth: 8, cornerHeight: 8, transform: nil))
                    ctx.strokePath()
                }
                ctx.restoreGState()
            }

            let dayLabel: String
            if entry.day == snapshot.today {
                dayLabel = "今天"
            } else if entry.day == snapshot.today.adding(days: 1) {
                dayLabel = "明天"
            } else {
                dayLabel = "周\(weekdays[entry.day.weekday() - 1])"
            }

            drawText(
                dayLabel,
                at: CGPoint(x: cell.midX, y: cell.minY + 12.5),
                size: 9.5,
                color: isSelected ? theme.accent : theme.muted,
                weight: isSelected ? .semibold : .medium,
                align: .center
            )

            let cond = entry.weather.condition
            drawSymbol(
                cond.symbolName,
                in: CGRect(x: cell.midX - 8, y: cell.minY + 17.5, width: 16, height: 16),
                pointSize: 12.5,
                palette: emblemPalette(for: cond.atmosphere, theme: theme, dark: dark),
                ctx: ctx
            )

            let range = "\(snapshot.unit.formatted(entry.weather.tempMinC))/\(snapshot.unit.formatted(entry.weather.tempMaxC))"
            drawText(
                range,
                at: CGPoint(x: cell.midX, y: cell.maxY - 4.5),
                size: 9,
                color: isSelected ? theme.ink : theme.muted,
                weight: isSelected ? .semibold : .regular,
                align: .center,
                mono: true
            )
        }
        forecastRects = rects
    }

    // MARK: - Drawing Primitives

    private func drawHairline(in ctx: CGContext, from start: CGPoint, to end: CGPoint, color: CGColor) {
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setLineWidth(0.65)
        ctx.move(to: start)
        ctx.addLine(to: end)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private func drawSymbol(_ name: String, in rect: CGRect, pointSize: CGFloat, palette: [NSColor], ctx: CGContext) {
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return }
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: palette))
        let symbol = base.withSymbolConfiguration(config) ?? base
        let size = symbol.size
        guard size.width > 0, size.height > 0 else { return }
        let scale = min(rect.width / size.width, rect.height / size.height)
        let drawW = size.width * scale
        let drawH = size.height * scale
        let target = CGRect(
            x: rect.minX + (rect.width - drawW) / 2,
            y: rect.minY + (rect.height - drawH) / 2,
            width: drawW,
            height: drawH
        )
        symbol.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
    }

    private func measureText(_ string: String, size: CGFloat, weight: NSFont.Weight, mono: Bool = false, kern: CGFloat = 0) -> CGSize {
        let font = mono ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
        var attrs: [NSAttributedString.Key: Any] = [.font: font]
        if kern != 0 { attrs[.kern] = kern }
        return NSAttributedString(string: string, attributes: attrs).size()
    }

    private func drawText(_ string: String, at point: CGPoint, size: CGFloat, color: NSColor, weight: NSFont.Weight, align: NSTextAlignment, mono: Bool = false, kern: CGFloat = 0) {
        let font = mono ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight) : NSFont.systemFont(ofSize: size, weight: weight)
        var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        if kern != 0 { attrs[.kern] = kern }
        let attributed = NSAttributedString(string: string, attributes: attrs)
        let textSize = attributed.size()
        var origin = point
        origin.y -= textSize.height * 0.78
        switch align {
        case .center: origin.x -= textSize.width / 2
        case .right: origin.x -= textSize.width
        default: break
        }
        attributed.draw(at: origin)
    }

    private func drawSingleLine(_ string: String, in rect: CGRect, size: CGFloat, color: NSColor, weight: NSFont.Weight) {
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: color,
            .paragraphStyle: style
        ]
        NSAttributedString(string: string, attributes: attrs).draw(
            with: rect,
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        )
    }

    private func drawWrappedCentered(_ string: String, in rect: CGRect, size: CGFloat, color: NSColor) {
        let style = NSMutableParagraphStyle()
        style.alignment = .center
        style.lineBreakMode = .byWordWrapping
        style.lineSpacing = 2.5
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: .regular),
            .foregroundColor: color,
            .paragraphStyle: style
        ]
        NSAttributedString(string: string, attributes: attrs).draw(
            with: rect,
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        )
    }
}
