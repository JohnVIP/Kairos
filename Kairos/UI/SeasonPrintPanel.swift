import AppKit
import UniformTypeIdentifiers

final class SeasonPrintPanel: NSView {
    var onClose: (() -> Void)?
    private let collection: PrintCollection
    private let heading = NSTextField(labelWithString: "岁时印谱")
    private let year = NSTextField(labelWithString: "")
    private let earlier = NSButton()
    private let later = NSButton()
    private let close = NSButton()
    private let seasons = NSSegmentedControl(labels: SeasonPrint.Season.allCases.map(\.rawValue),
                                              trackingMode: .selectOne, target: nil, action: nil)
    private let painting = NSImageView()
    private let title = NSTextField(labelWithString: "")
    private let terms = (0..<6).map { _ in NSTextField(labelWithString: "") }
    private let caption = NSTextField(labelWithString: "")
    private let action = NSButton()
    private let unlockDate = NSTextField(labelWithString: "")
    private var today: CivilDate
    private var theme = PaperTheme.resolve(day: .today(), dark: false)
    private(set) var page: SeasonPrint
    private(set) var printed = 0
    private var saving = false
    private var captionReset: DispatchWorkItem?
    private var lastImage: (page: SeasonPrint, count: Int, dark: Bool)?
    private var inkLayer: CALayer?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(collection: PrintCollection = PrintCollection()) {
        self.collection = collection
        today = .today()
        page = SeasonPrint(containing: today)
        super.init(frame: .zero)
        isHidden = true
        wantsLayer = true
        autoresizingMask = [.width, .height]
        setAccessibilityElement(true)
        setAccessibilityRole(.group)
        setAccessibilityLabel("岁时印谱")

        for (button, icon, label, selector) in [
            (earlier, "chevron.left", "上一年", #selector(changeYear(_:))),
            (later, "chevron.right", "下一年", #selector(changeYear(_:))),
            (close, "xmark.circle.fill", "关闭印谱", #selector(dismiss))
        ] {
            button.image = NSImage(systemSymbolName: icon, accessibilityDescription: label)
            button.title = ""
            button.isBordered = false
            button.target = self
            button.action = selector
            button.toolTip = label
            button.setAccessibilityLabel(label)
            addSubview(button)
        }
        close.keyEquivalent = "\u{1b}"
        seasons.target = self
        seasons.action = #selector(changeSeason)
        seasons.segmentDistribution = .fillEqually
        seasons.setAccessibilityLabel("四季画册")
        addSubview(seasons)
        painting.imageScaling = .scaleProportionallyUpOrDown
        painting.wantsLayer = true
        addSubview(painting)
        for label in [heading, year, title, caption] + terms {
            label.alignment = .center
            label.lineBreakMode = .byClipping
            addSubview(label)
        }
        year.toolTip = "每卷从当年立春至次年大寒"
        action.isBordered = false
        action.wantsLayer = true
        action.layer?.cornerRadius = 10
        action.target = self
        action.action = #selector(performAction)
        addSubview(action)
        unlockDate.alignment = .center
        unlockDate.isHidden = true
        addSubview(unlockDate)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(day: CivilDate, today: CivilDate, look: PaperLook) {
        self.today = today
        page = SeasonPrint(containing: day)
        isHidden = false
        applyTheme(day: day, look: look)
        render()
        if let parent = superview { window?.invalidateCursorRects(for: parent) }
        window?.makeFirstResponder(self)
        announce()
    }

    func updateIfVisible(day: CivilDate, today: CivilDate, look: PaperLook) {
        guard !isHidden else { return }
        let oldKind = theme.kind, oldToday = self.today
        self.today = today
        applyTheme(day: day, look: look)
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { stopInk() }
        if oldKind != theme.kind || oldToday != today { render() }
    }

    private func applyTheme(day: CivilDate, look: PaperLook) {
        theme = PaperTheme.resolve(day: day, dark: look.dark, festivalEnabled: look.festivalEnabled)
        let name: NSAppearance.Name = theme.kind == .ivory ? .aqua : .darkAqua
        if appearance?.name != name { appearance = NSAppearance(named: name) }
        heading.textColor = theme.ink
        title.textColor = theme.ink
        year.textColor = theme.muted
        caption.textColor = theme.accent
        [earlier, later, close].forEach { $0.contentTintColor = theme.muted }
        needsDisplay = true
    }

    @objc func dismiss() {
        guard !isHidden else { return }
        stopInk()
        captionReset?.cancel()
        captionReset = nil
        isHidden = true
        onClose?()
    }

    @objc private func changeYear(_ button: NSButton) {
        select(year: page.year + (button === earlier ? -1 : 1), season: page.season)
    }

    @objc private func changeSeason() {
        guard SeasonPrint.Season.allCases.indices.contains(seasons.selectedSegment) else { return }
        select(year: page.year, season: SeasonPrint.Season.allCases[seasons.selectedSegment])
    }

    func select(year: Int, season: SeasonPrint.Season) {
        guard !saving else { return }
        page = SeasonPrint(year: year, season: season)
        render()
        announce()
    }

    private func announce() {
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
            .announcement: "\(page.year)年，\(title.stringValue)，\(caption.stringValue)，\(action.title)",
            .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
    }

    private func render(animated: Bool = false) {
        captionReset?.cancel()
        captionReset = nil
        printed = collection.count(page)
        for (i, season) in SeasonPrint.Season.allCases.enumerated() {
            let count = collection.count(year: page.year, season: season)
            let suffix = count == 6 ? " ✓" : (count == 0 ? "" : " · \(count)")
            seasons.setLabel(season.rawValue + suffix, forSegment: i)
            seasons.setToolTip("\(season.title) · 已印 \(count) / 6", forSegment: i)
        }
        year.stringValue = "\(page.year) 卷"
        earlier.isEnabled = !saving && page.year > 1
        later.isEnabled = !saving && page.year <= today.year
        seasons.selectedSegment = SeasonPrint.Season.allCases.firstIndex(of: page.season) ?? 0
        seasons.isEnabled = !saving
        title.stringValue = "\(page.season.title)   ·   \(printed) / 6"
        let red = theme.kind == .ivory ? NSColor(hex: 0xad3824) : NSColor(hex: 0xffac8d)
        for (index, label) in terms.enumerated() {
            let entry = page.impressions[index]
            label.stringValue = entry.name
            label.textColor = index < printed ? red : theme.muted
            label.toolTip = "\(entry.day)  ·  \(entry.caption)"
            let state = index < printed ? "已印" : (entry.day <= today ? "可补印" : "未到")
            label.setAccessibilityLabel("\(entry.name)，\(entry.day)，\(state)")
        }
        let label: String
        let locked = printed < 6 && page.impressions[printed].day > today
        action.isHidden = locked
        unlockDate.isHidden = !locked
        if printed == 6 {
            caption.stringValue = saving ? "正在生成壁纸…" : "六印齐，\(page.season.rawValue)卷成"
            label = "保存 4K 壁纸…"
            action.isEnabled = !saving
        } else {
            let next = page.impressions[printed]
            let unlocked = next.day <= today
            let prefix = next.day.year == today.year ? "" : "\(next.day.year)年"
            let date = "\(prefix)\(next.day.month)月\(next.day.day)日"
            caption.stringValue = "\(next.name) · \(next.caption)"
            label = unlocked ? (next.day == today ? "盖印 · \(next.name)" : "补印 · \(next.name)") : "\(date)解锁 · \(next.name)"
            action.isEnabled = unlocked
            unlockDate.stringValue = label
            unlockDate.textColor = theme.ink
        }
        if animated, printed > 0, printed < 6 {
            let impression = page.impressions[printed - 1]
            let upcoming = caption.stringValue
            caption.stringValue = "已印 · \(impression.name)　\(impression.caption)"
            caption.textColor = red
            let reset = DispatchWorkItem { [weak self] in
                guard let self else { return }
                self.caption.textColor = self.theme.accent
                self.caption.stringValue = upcoming
                self.captionReset = nil
            }
            captionReset = reset
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: reset)
        } else {
            caption.textColor = theme.accent
        }
        action.attributedTitle = NSAttributedString(string: label, attributes: [
            .foregroundColor: action.isEnabled ? theme.paper : theme.ink,
            .font: NSFont.systemFont(ofSize: bounds.width < 280 ? 12 : 14, weight: .semibold)
        ])
        action.setAccessibilityLabel(label)
        action.layer?.backgroundColor = (action.isEnabled ? theme.ink : theme.edge).cgColor
        let loop: [NSView] = [seasons, action, earlier, later, close].filter { ($0 as? NSControl)?.isEnabled == true }
        for (i, view) in loop.enumerated() { view.nextKeyView = loop[(i+1) % loop.count] }
        needsLayout = true
        layoutSubtreeIfNeeded()
        needsDisplay = true
        updateArtwork(animated: animated)
    }

    private func stopInk() {
        painting.layer?.removeAnimation(forKey: "press")
        inkLayer?.removeFromSuperlayer()
        inkLayer = nil
    }

    private func updateArtwork(animated: Bool) {
        let dark = theme.kind != .ivory
        if let lastImage, lastImage.page == page, lastImage.count == printed, lastImage.dark == dark { return }
        let art = SeasonArtwork(page: page, count: printed, dark: dark)
        guard let image = art.image(pixels: 720) else { return }
        stopInk()
        lastImage = (page, printed, dark)
        let previous = painting.image
        painting.image = NSImage(cgImage: image, size: NSSize(width: 360, height: 360))
        painting.setAccessibilityLabel("\(page.season.title)，" + page.impressions.prefix(printed).map(\.caption).joined(separator: "、"))
        guard animated, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
              let previous, let base = painting.layer else { return }

        let pressure = CAKeyframeAnimation(keyPath: "transform.scale")
        pressure.values = [1, 0.978, 1.003, 1]
        pressure.keyTimes = [0, 0.20, 0.70, 1]
        pressure.duration = 0.58
        pressure.calculationMode = .cubic
        base.add(pressure, forKey: "press")
        // The new print is already in place. Lift the old paper through a feathered radial mask.
        let cover = CALayer()
        cover.frame = base.bounds
        cover.contents = previous.cgImage(forProposedRect: nil, context: nil, hints: nil)
        let mask = CAGradientLayer()
        mask.frame = cover.bounds
        mask.type = .radial
        mask.colors = [NSColor.clear.cgColor, NSColor.black.cgColor, NSColor.black.cgColor]
        mask.startPoint = CGPoint(x: 0.5, y: 0.5)
        mask.endPoint = CGPoint(x: 1, y: 1)
        cover.mask = mask
        base.addSublayer(cover)
        inkLayer = cover
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self, weak cover] in
            if self?.inkLayer === cover { self?.stopInk() }
        }
        let spread = CABasicAnimation(keyPath: "locations")
        spread.fromValue = [0, 0.02, 1]
        spread.toValue = [1, 1, 1]
        spread.duration = 0.94
        spread.timingFunction = CAMediaTimingFunction(controlPoints: 0.24, 0.1, 0.23, 1)
        CATransaction.setDisableActions(true)
        mask.locations = [1, 1, 1]
        mask.add(spread, forKey: "ink")
        let fade = CABasicAnimation(keyPath: "opacity")
        fade.fromValue = 1
        fade.toValue = 0
        fade.duration = spread.duration
        cover.opacity = 0
        cover.add(fade, forKey: "fade")
        CATransaction.commit()
    }

    @objc func performAction() {
        guard !isHidden, !saving, action.isEnabled else { return }
        if printed == 6 {
            if NSApp.currentEvent?.type == .leftMouseUp, (NSApp.currentEvent?.clickCount ?? 1) > 1 { return }
            saveWallpaper()
        } else if collection.stamp(page, index: printed, today: today) {
            render(animated: true)
            announce()
        }
    }

    private func saveWallpaper() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue = "知时-\(page.year)-\(page.season.title).png"
        panel.canCreateDirectories = true
        let art = SeasonArtwork(page: page, count: printed, dark: theme.kind != .ivory)
        NSApp.activate(ignoringOtherApps: true)
        guard panel.runModal() == .OK, let url = panel.url else { return }
        saving = true
        render()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = Result { try art.writeWallpaper(to: url) }
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                self.saving = false
                self.render()
                switch result {
                case .success:
                    if self.page == art.page, !self.isHidden {
                        self.caption.stringValue = "壁纸已保存 · 3840 × 2160"
                        self.announce()
                    }
                case .failure(let error):
                    NSAlert(error: error).runModal()
                }
            }
        }
    }

    override func cancelOperation(_ sender: Any?) { dismiss() }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 53: dismiss()
        case 36, 76, 49: if !event.isARepeat { performAction() }
        case 48: window?.makeFirstResponder(event.modifierFlags.contains(.shift) ? close : seasons)
        case 123, 124:
            let choices = SeasonPrint.Season.allCases
            let index = seasons.selectedSegment + (event.keyCode == 123 ? -1 : 1)
            if choices.indices.contains(index) { select(year: page.year, season: choices[index]) }
        default: super.keyDown(with: event)
        }
    }

    private var paper: CGRect {
        let sx = bounds.width / DesignMetrics.sceneWidth, sy = bounds.height / DesignMetrics.sceneHeight
        return CGRect(x: DesignMetrics.paperOriginX * sx, y: DesignMetrics.paperOriginY * sy,
                      width: DesignMetrics.paperWidth * sx, height: DesignMetrics.sheetHeight * sy)
    }

    override func mouseDown(with event: NSEvent) {
        if !paper.contains(convert(event.locationInWindow, from: nil)) { dismiss() }
    }

    override func layout() {
        super.layout()
        guard !isHidden else { return }
        let scale = paper.width / DesignMetrics.paperWidth
        let fontScale = max(0.82, min(scale, 1.15))
        func place(_ view: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            view.frame = CGRect(x: paper.minX + x*scale, y: paper.minY + y*scale,
                                width: w*scale, height: h*scale).integral
        }
        heading.font = NSFont(name: "Songti SC Bold", size: 19 * fontScale) ?? .systemFont(ofSize: 19*fontScale, weight: .semibold)
        heading.alignment = .left
        title.font = .systemFont(ofSize: 13 * fontScale, weight: .semibold)
        caption.font = .systemFont(ofSize: 12 * fontScale, weight: .medium)
        year.font = .systemFont(ofSize: 13 * fontScale, weight: .medium)
        unlockDate.font = .systemFont(ofSize: 13 * fontScale, weight: .semibold)
        place(heading, 23, 31, 120, 28)
        place(earlier, 146, 29, 32, 32)
        place(year, 176, 36, 68, 22)
        place(later, 243, 29, 32, 32)
        place(close, 288, 29, 34, 32)
        seasons.controlSize = scale < 0.86 ? .small : .regular
        place(seasons, 21, 67, 298, 27)
        place(painting, 55, 106, 230, 230)
        place(title, 20, 349, 300, 20)
        for (i, label) in terms.enumerated() {
            label.font = .systemFont(ofSize: 12 * fontScale, weight: i < printed ? .bold : .regular)
            place(label, 20 + CGFloat(i)*50, 374, 50, 19)
        }
        place(caption, 14, 399, 312, 20)
        place(action, 24, 424, 292, 36)
        place(unlockDate, 24, 433, 292, 23)
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let s = paper.width / DesignMetrics.paperWidth
        ctx.saveGState()
        let r = DesignMetrics.paperCorner * s
        ctx.addPath(CGPath(roundedRect: paper, cornerWidth: r, cornerHeight: r, transform: nil))
        ctx.clip()
        ctx.clip(to: CGRect(x: 0, y: paper.minY + 26*s, width: bounds.width, height: paper.height))
        ctx.setFillColor(theme.paper.cgColor)
        ctx.fill(paper)
        if let stock = AssetStore.stock(for: theme.kind) {
            ctx.translateBy(x: 0, y: paper.minY + paper.maxY)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(stock, in: paper)
        }
        ctx.restoreGState()
        if !unlockDate.isHidden {
            ctx.setFillColor(theme.ink.withAlphaComponent(0.07).cgColor)
            ctx.addPath(CGPath(roundedRect: action.frame, cornerWidth: 10, cornerHeight: 10, transform: nil))
            ctx.fillPath()
        }
        ctx.setStrokeColor(theme.accent.withAlphaComponent(0.48).cgColor)
        ctx.setLineWidth(0.7*s)
        ctx.strokeEllipse(in: painting.frame.insetBy(dx: -4*s, dy: -4*s))
        for label in terms.prefix(printed) {
            ctx.setFillColor(label.textColor?.cgColor ?? theme.accent.cgColor)
            ctx.fillEllipse(in: CGRect(x: label.frame.midX - 1.5*s, y: label.frame.maxY - 1, width: 3*s, height: 3*s))
        }
    }
}
