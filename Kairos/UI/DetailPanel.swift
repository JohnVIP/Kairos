import AppKit

private final class FlippedContentView: NSView {
    override var isFlipped: Bool { true }
}

final class DetailPanel: NSView {
    var onClose: (() -> Void)?
    private let dateLabel = NSTextField(wrappingLabelWithString: "")
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let bodyLabel = NSTextField(wrappingLabelWithString: "")
    private let sourceLabel = NSTextField(wrappingLabelWithString: "")
    private let badge = NSTextField(wrappingLabelWithString: "")
    private let linkButton = NSButton(title: "打开原始来源", target: nil, action: nil)
    private let secondaryButton = NSButton(title: "更改城市…", target: nil, action: nil)
    private let card = NSView()
    private let scroll = NSScrollView()
    private let content = FlippedContentView()
    private var cardWidth: NSLayoutConstraint!
    private var cardHeight: NSLayoutConstraint!
    private var contentWidth: NSLayoutConstraint!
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
        card.translatesAutoresizingMaskIntoConstraints = false
        addSubview(card)
        card.layer?.masksToBounds = true
        scroll.translatesAutoresizingMaskIntoConstraints = false
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        content.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = content
        card.addSubview(scroll)

        [dateLabel, titleLabel, bodyLabel, sourceLabel, badge].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            $0.isBezeled = false
            $0.drawsBackground = false
            $0.isEditable = false
            content.addSubview($0)
        }
        linkButton.translatesAutoresizingMaskIntoConstraints = false
        linkButton.bezelStyle = .inline
        linkButton.target = self
        linkButton.action = #selector(runPrimaryAction)
        content.addSubview(linkButton)

        secondaryButton.translatesAutoresizingMaskIntoConstraints = false
        secondaryButton.bezelStyle = .inline
        secondaryButton.target = self
        secondaryButton.action = #selector(runSecondaryAction)
        secondaryButton.isHidden = true
        content.addSubview(secondaryButton)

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

        cardWidth = card.widthAnchor.constraint(equalToConstant: 320)
        cardHeight = card.heightAnchor.constraint(equalToConstant: 240)
        contentWidth = content.widthAnchor.constraint(equalToConstant: 320)
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: centerXAnchor),
            card.centerYAnchor.constraint(equalTo: centerYAnchor),
            cardWidth, cardHeight, contentWidth,
            scroll.topAnchor.constraint(equalTo: card.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: card.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: card.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: card.trailingAnchor),
            content.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            content.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            linkButton.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -22),
            dateLabel.topAnchor.constraint(equalTo: content.topAnchor, constant: 20),
            dateLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            dateLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
            badge.topAnchor.constraint(equalTo: dateLabel.bottomAnchor, constant: 8),
            badge.leadingAnchor.constraint(equalTo: dateLabel.leadingAnchor),
            badge.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
            titleLabel.topAnchor.constraint(equalTo: badge.bottomAnchor, constant: 10),
            titleLabel.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 22),
            titleLabel.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -22),
            bodyLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 10),
            bodyLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            bodyLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            sourceLabel.topAnchor.constraint(equalTo: bodyLabel.bottomAnchor, constant: 12),
            sourceLabel.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            sourceLabel.trailingAnchor.constraint(equalTo: titleLabel.trailingAnchor),
            linkButton.topAnchor.constraint(equalTo: sourceLabel.bottomAnchor, constant: 12),
            linkButton.leadingAnchor.constraint(equalTo: titleLabel.leadingAnchor),
            secondaryButton.centerYAnchor.constraint(equalTo: linkButton.centerYAnchor),
            secondaryButton.leadingAnchor.constraint(equalTo: linkButton.trailingAnchor, constant: 14),
            secondaryButton.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor, constant: -22),
            linkButton.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -18)
        ])
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(day: CivilDate, today: CivilDate, look: PaperLook = PaperLook.current(systemDark: false)) {
        apply(look: look, day: day, primaryTitle: "打开原始来源", secondaryTitle: nil)
        let copy = NewsRepository.shared.card(for: day, today: today)
        dateLabel.stringValue = "\(day)  ·  \(copy.tag)"
        titleLabel.stringValue = copy.title
        sourceURL = nil
        primaryAction = nil
        secondaryAction = nil
        linkButton.isHidden = true
        secondaryButton.isHidden = true
        switch NewsRepository.shared.state(for: day, today: today) {
        case .event(let event, _, let status):
            bodyLabel.stringValue = event.summary
            sourceLabel.stringValue = status == event.source.publisher ? event.source.publisher : "\(event.source.publisher) · \(status)"
            badge.stringValue = "来源已记录 · 打开原文核对"
            sourceURL = event.source.url
            primaryAction = { [weak self] in
                guard let url = self?.sourceURL else { return }
                NSWorkspace.shared.open(url)
            }
            linkButton.isHidden = false
        default:
            bodyLabel.stringValue = ""
            sourceLabel.stringValue = copy.status
            badge.stringValue = ""
        }
        presentPanel()
    }

    func showAlmanacAndWeather(day: CivilDate, today: CivilDate, look: PaperLook = PaperLook.current(systemDark: false)) {
        let lunar = LunarCalendar.lunarDate(for: day)
        let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
        let weekday = "星期\(weekdays[day.weekday() - 1])"
        let unit = look.temperatureUnit
        apply(look: look, day: day, primaryTitle: "刷新天气", secondaryTitle: "更改城市…")

        dateLabel.stringValue = "公历 \(day.year)年\(day.month)月\(day.day)日  ·  \(weekday)"
        badge.stringValue = lunar.fullDescription
        sourceURL = nil

        switch WeatherRepository.shared.state(for: day, today: today) {
        case .available(let weather, let location, let isLiveToday, let offline):
            let primaryTemp = unit.formatted(isLiveToday ? (weather.currentTempC ?? weather.tempMaxC) : weather.tempMaxC, includeUnitLetter: true)
            titleLabel.stringValue = "\(location.displayName)  ·  \(primaryTemp) \(weather.condition.label)"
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
            formatter.dateFormat = "HH:mm"
            let timeText = formatter.string(from: weather.updatedAt)
            let modeText = offline ? "离线缓存" : (isLiveToday ? "实况与当日预报" : (day < today ? "历史观测" : "未来预报"))
            sourceLabel.stringValue = "\(location.fullLabel) · \(modeText) · Open-Meteo (\(timeText))"
        case .loading:
            titleLabel.stringValue = "正在获取天气"
            bodyLabel.stringValue = "正在同步当地天气实况与近 47 天温度预报。"
            sourceLabel.stringValue = "数据来源：Open-Meteo"
        case .outOfRange:
            titleLabel.stringValue = "该日期暂无天气数据"
            bodyLabel.stringValue = "台历天气支持过去 31 天至未来 15 天的实况与预报记录。"
            sourceLabel.stringValue = "农历与二十四节气全年份离线可用"
        case .unavailable:
            titleLabel.stringValue = "天气暂不可用"
            bodyLabel.stringValue = "无法连接天气服务或自动定位失败。你可以重试刷新，或在偏好设置中手动指定城市。"
            sourceLabel.stringValue = "数据来源：Open-Meteo"
        }

        primaryAction = { [weak self] in
            WeatherRepository.shared.refresh(force: true)
            self?.dismiss()
        }
        secondaryAction = { [weak self] in
            self?.dismiss()
            (NSApp.delegate as? AppDelegate)?.openPreferences()
        }
        linkButton.isHidden = false
        secondaryButton.isHidden = false
        presentPanel()
    }

    private func presentPanel() {
        isHidden = false
        updateCardMetrics()
        layoutSubtreeIfNeeded()
        scroll.contentView.scroll(to: .zero)
        scroll.reflectScrolledClipView(scroll.contentView)
        window?.makeFirstResponder(self)
    }

    override var acceptsFirstResponder: Bool { true }

    func dismiss() {
        guard !isHidden else { return }
        isHidden = true
        onClose?()
    }

    func containsCard(_ point: CGPoint) -> Bool { !isHidden && card.frame.contains(point) }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { dismiss() }
    }

    override func layout() {
        updateCardMetrics()
        super.layout()
        if !isHidden {
            scroll.reflectScrolledClipView(scroll.contentView)
        }
    }

    private func updateCardMetrics() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let width = max(200, (bounds.width * (DesignMetrics.paperWidth - 20) / DesignMetrics.sceneWidth).rounded())
        let maxHeight = max(180, (bounds.height * 0.68).rounded())
        cardWidth.constant = width
        contentWidth.constant = width
        let textWidth = max(1, width - 44)
        for label in [dateLabel, badge, titleLabel, bodyLabel, sourceLabel] {
            label.preferredMaxLayoutWidth = textWidth
        }
        content.layoutSubtreeIfNeeded()
        let naturalHeight = max(120, ceil(content.fittingSize.height))
        let finalCardHeight = min(maxHeight, naturalHeight)
        cardHeight.constant = finalCardHeight
    }

    private func apply(look: PaperLook, day: CivilDate, primaryTitle: String, secondaryTitle: String?) {
        let theme = PaperTheme.resolve(day: day, dark: look.dark, festivalEnabled: look.festivalEnabled)
        card.layer?.backgroundColor = theme.paper.cgColor
        card.layer?.borderColor = theme.accent.withAlphaComponent(0.28).cgColor
        dateLabel.textColor = theme.accent
        titleLabel.textColor = theme.ink
        bodyLabel.textColor = theme.muted
        sourceLabel.textColor = theme.muted
        badge.textColor = theme.muted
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
