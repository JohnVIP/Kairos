import AppKit

private final class FlippedMonthCardView: NSView {
    override var isFlipped: Bool { true }
}

final class MonthPickerPanel: NSView {
    var onSelectDay: ((CivilDate) -> Void)?
    var onOpenGoToDate: (() -> Void)?
    var onClose: (() -> Void)?

    private let card = FlippedMonthCardView()
    private let prevButton = NSButton()
    private let nextButton = NSButton()
    private let closeButton = NSButton()
    private let titleLabel = NSTextField(labelWithString: "")
    private let gridView = MonthGridCanvas()
    private let todayButton = NSButton(title: "回到今天", target: nil, action: nil)
    private let customDateButton = NSButton(title: "前往日期…", target: nil, action: nil)

    private(set) var displayedMonth = CivilDate.today().firstOfMonth
    private(set) var selectedDay = CivilDate.today()
    private(set) var focusedDay = CivilDate.today()
    private var today = CivilDate.today()
    private var look = PaperLook.current(systemDark: false)

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        isHidden = true

        card.wantsLayer = true
        card.layer?.cornerRadius = 18
        card.layer?.borderWidth = 0.75
        card.layer?.masksToBounds = true
        addSubview(card)

        prevButton.image = NSImage(systemSymbolName: "chevron.left", accessibilityDescription: "上个月")
        prevButton.isBordered = false
        prevButton.toolTip = "上个月（Page Up）"
        prevButton.target = self
        prevButton.action = #selector(previousMonth)
        card.addSubview(prevButton)

        nextButton.image = NSImage(systemSymbolName: "chevron.right", accessibilityDescription: "下个月")
        nextButton.isBordered = false
        nextButton.toolTip = "下个月（Page Down）"
        nextButton.target = self
        nextButton.action = #selector(nextMonth)
        card.addSubview(nextButton)

        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "关闭月历")
        closeButton.isBordered = false
        closeButton.toolTip = "关闭月历（Esc）"
        closeButton.keyEquivalent = "\u{1b}"
        closeButton.target = self
        closeButton.action = #selector(dismiss)
        card.addSubview(closeButton)

        titleLabel.font = .systemFont(ofSize: 14, weight: .semibold)
        titleLabel.alignment = .center
        titleLabel.isBezeled = false
        titleLabel.drawsBackground = false
        titleLabel.isEditable = false
        card.addSubview(titleLabel)

        gridView.onSelectDay = { [weak self] day in
            self?.commit(day)
        }
        card.addSubview(gridView)

        todayButton.bezelStyle = .inline
        todayButton.target = self
        todayButton.action = #selector(jumpToday)
        card.addSubview(todayButton)

        customDateButton.bezelStyle = .inline
        customDateButton.target = self
        customDateButton.action = #selector(openGoToDate)
        card.addSubview(customDateButton)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(day: CivilDate, today: CivilDate, look: PaperLook) {
        let opening = isHidden
        self.selectedDay = day
        self.today = today
        self.look = look
        if opening {
            self.displayedMonth = day.firstOfMonth
            self.focusedDay = day
        }
        isHidden = false
        syncContent()
        updateLayout()
        guard opening else { return }
        if let parent = superview { window?.invalidateCursorRects(for: parent) }
        window?.makeFirstResponder(self)
        announceFocus()
    }

    func updateIfVisible(day: CivilDate, today: CivilDate, look: PaperLook) {
        guard !isHidden else { return }
        self.selectedDay = day
        self.today = today
        self.look = look
        syncContent()
        updateLayout()
    }

    @objc func dismiss() {
        guard !isHidden else { return }
        isHidden = true
        onClose?()
    }

    func containsCard(_ point: CGPoint) -> Bool {
        !isHidden && card.frame.contains(point)
    }

    func accessibleDateElements() -> [NSAccessibilityElement] {
        gridView.dateElements
    }

    @objc func previousMonth() {
        shiftMonth(by: -1)
    }

    @objc func nextMonth() {
        shiftMonth(by: 1)
    }

    func shiftMonth(by delta: Int) {
        displayedMonth = displayedMonth.adding(months: delta).firstOfMonth
        focusedDay = focusedDay.adding(months: delta)
        if focusedDay.year != displayedMonth.year || focusedDay.month != displayedMonth.month {
            focusedDay = displayedMonth
        }
        syncContent()
        updateLayout()
        announceMonth()
    }

    func moveFocus(byDays delta: Int) {
        focusedDay = focusedDay.adding(days: delta)
        if focusedDay.year != displayedMonth.year || focusedDay.month != displayedMonth.month {
            displayedMonth = focusedDay.firstOfMonth
            updateLayout()
        }
        syncContent()
        announceFocus()
    }

    @objc private func jumpToday() {
        commit(today)
    }

    @objc private func openGoToDate() {
        dismiss()
        onOpenGoToDate?()
    }

    func commit(_ day: CivilDate) {
        dismiss()
        onSelectDay?(day)
    }

    override func cancelOperation(_ sender: Any?) {
        dismiss()
    }

    override func keyDown(with event: NSEvent) {
        let modifiers = event.modifierFlags.intersection([.command, .control, .option, .shift])
        switch event.keyCode {
        case 53: dismiss(); return
        case 123 where modifiers.isEmpty: moveFocus(byDays: -1); return
        case 124 where modifiers.isEmpty: moveFocus(byDays: 1); return
        case 125 where modifiers.isEmpty: moveFocus(byDays: 7); return
        case 126 where modifiers.isEmpty: moveFocus(byDays: -7); return
        case 116: shiftMonth(by: -1); return
        case 121: shiftMonth(by: 1); return
        case 115:
            displayedMonth = today.firstOfMonth
            focusedDay = today
            syncContent()
            updateLayout()
            announceFocus()
            return
        case 36, 76, 49:
            commit(focusedDay)
            return
        default:
            if event.charactersIgnoringModifiers == "[" { shiftMonth(by: -1); return }
            if event.charactersIgnoringModifiers == "]" { shiftMonth(by: 1); return }
            super.keyDown(with: event)
        }
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if !containsCard(point) { dismiss() }
    }

    override func layout() {
        super.layout()
        if !isHidden { updateLayout() }
    }

    private func syncContent() {
        let theme = PaperTheme.resolve(day: selectedDay, dark: look.dark, festivalEnabled: look.festivalEnabled)
        let appearanceName: NSAppearance.Name = theme.kind == .ivory ? .aqua : .darkAqua
        if card.appearance?.name != appearanceName {
            card.appearance = NSAppearance(named: appearanceName)
        }
        card.layer?.backgroundColor = theme.paper.cgColor
        card.layer?.borderColor = theme.accent.withAlphaComponent(0.28).cgColor
        titleLabel.stringValue = "\(displayedMonth.year) 年 \(displayedMonth.month) 月"
        titleLabel.textColor = theme.ink
        prevButton.contentTintColor = theme.muted
        nextButton.contentTintColor = theme.muted
        closeButton.contentTintColor = theme.muted

        todayButton.attributedTitle = NSAttributedString(
            string: "回到今天",
            attributes: [.foregroundColor: theme.accent, .font: NSFont.systemFont(ofSize: 12.5, weight: .semibold)]
        )
        customDateButton.attributedTitle = NSAttributedString(
            string: "前往日期…",
            attributes: [.foregroundColor: theme.muted, .font: NSFont.systemFont(ofSize: 12.5, weight: .medium)]
        )

        let days = displayedMonth.monthGridDays(monday: look.weekStartsOnMonday)
        let todoDays = look.bottomCardMode == .dailyTodo ? TodoStore.shared.daysWithTodos(in: days) : []
        gridView.configure(
            days: days,
            displayedMonth: displayedMonth,
            selectedDay: selectedDay,
            focusedDay: focusedDay,
            today: today,
            todoDays: todoDays,
            weekStartsOnMonday: look.weekStartsOnMonday,
            theme: theme
        )
        needsDisplay = true
    }

    private func updateLayout() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let width = max(216, (bounds.width * (DesignMetrics.paperWidth - 20) / DesignMetrics.sceneWidth).rounded())
        let inset: CGFloat = width < 260 ? 12 : 18
        let rows = max(5, gridView.days.count / 7)
        let cellHeight: CGFloat = width < 260 ? 27 : 31
        let weekdayHeight: CGFloat = 20
        let gridHeight = weekdayHeight + CGFloat(rows) * cellHeight
        let headerHeight: CGFloat = 44
        let footerHeight: CGFloat = 40
        let height = min(bounds.height * 0.82, headerHeight + gridHeight + footerHeight + 12)

        card.frame = NSRect(
            x: floor(bounds.midX - width / 2),
            y: floor(bounds.midY - height / 2),
            width: width,
            height: height
        )
        closeButton.frame = NSRect(x: width - 36, y: 8, width: 26, height: 26)
        prevButton.frame = NSRect(x: inset - 4, y: 9, width: 24, height: 24)
        nextButton.frame = NSRect(x: width - 36 - 28, y: 9, width: 24, height: 24)
        titleLabel.frame = NSRect(x: prevButton.frame.maxX + 2, y: 12,
                                  width: max(40, nextButton.frame.minX - prevButton.frame.maxX - 4), height: 20)

        let gridTop = headerHeight
        gridView.frame = NSRect(x: inset, y: gridTop, width: width - inset * 2, height: max(100, height - headerHeight - footerHeight - 6))
        gridView.updateAccessibleFrames()

        todayButton.sizeToFit()
        customDateButton.sizeToFit()
        let footerY = height - footerHeight + 10
        todayButton.setFrameOrigin(NSPoint(x: inset, y: footerY))
        customDateButton.setFrameOrigin(NSPoint(x: width - inset - customDateButton.frame.width, y: footerY))
    }

    private func announceMonth() {
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
            .announcement: "\(displayedMonth.year)年\(displayedMonth.month)月",
            .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
    }

    private func announceFocus() {
        let label = Self.dateLabel(focusedDay, today: today) + (focusedDay == selectedDay ? "，已选中" : "")
        if let element = gridView.element(for: focusedDay) {
            NSAccessibility.post(element: element, notification: .focusedUIElementChanged)
        }
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
            .announcement: label,
            .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
    }

    static func dateLabel(_ day: CivilDate, today: CivilDate) -> String {
        let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
        let weekday = weekdays[day.weekday() - 1]
        var result = "\(day.year)年\(day.month)月\(day.day)日，星期\(weekday)" + (day == today ? "，今天" : "")
        if let holiday = ChinaHolidayCalendar.entry(for: day) {
            result += "，\(holiday.detailLabel)"
        }
        return result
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
}

private final class MonthGridCanvas: NSView {
    var onSelectDay: ((CivilDate) -> Void)?
    private(set) var days: [CivilDate] = []
    private(set) var dateElements: [MonthDateAccessibilityElement] = []

    private var displayedMonth = CivilDate.today().firstOfMonth
    private var selectedDay = CivilDate.today()
    private var focusedDay = CivilDate.today()
    private var today = CivilDate.today()
    private var todoDays: Set<CivilDate> = []
    private var weekStartsOnMonday = true
    private var theme = PaperTheme.resolve(day: CivilDate.today(), dark: false, festivalEnabled: true)
    private var hoveredIndex: Int? {
        didSet { if hoveredIndex != oldValue { needsDisplay = true } }
    }
    private var trackingArea: NSTrackingArea?

    override var isFlipped: Bool { true }

    func configure(
        days: [CivilDate],
        displayedMonth: CivilDate,
        selectedDay: CivilDate,
        focusedDay: CivilDate,
        today: CivilDate,
        todoDays: Set<CivilDate>,
        weekStartsOnMonday: Bool,
        theme: PaperTheme
    ) {
        self.days = days
        self.displayedMonth = displayedMonth
        self.selectedDay = selectedDay
        self.focusedDay = focusedDay
        self.today = today
        self.todoDays = todoDays
        self.weekStartsOnMonday = weekStartsOnMonday
        self.theme = theme
        rebuildAccessibleElements()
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
        let gridRect = CGRect(x: 0, y: weekdayHeight, width: bounds.width, height: max(0, bounds.height - weekdayHeight))
        if !gridRect.isEmpty { addCursorRect(gridRect, cursor: .pointingHand) }
    }

    override func mouseMoved(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        hoveredIndex = index(at: point)
    }

    override func mouseExited(with event: NSEvent) {
        hoveredIndex = nil
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if let index = index(at: point), days.indices.contains(index) {
            onSelectDay?(days[index])
        }
    }

    override func accessibilityChildren() -> [Any]? {
        dateElements
    }

    func element(for day: CivilDate) -> NSAccessibilityElement? {
        dateElements.first { $0.day == day }
    }

    func updateAccessibleFrames() {
        guard window != nil else { return }
        for (index, element) in dateElements.enumerated() {
            element.setAccessibilityFrame(NSAccessibility.screenRect(fromView: self, rect: cellRect(at: index)))
        }
    }

    private func rebuildAccessibleElements() {
        if dateElements.map(\.day) != days {
            dateElements = days.map { day in
                MonthDateAccessibilityElement(day: day, canvas: self)
            }
        }
        for element in dateElements {
            let isSelected = element.day == selectedDay
            var label = MonthPickerPanel.dateLabel(element.day, today: today)
            if todoDays.contains(element.day) {
                let count = TodoStore.shared.items(for: element.day).count
                if count > 0 { label += "，有 \(count) 项待办" }
            }
            element.setAccessibilityLabel(label)
            element.setAccessibilitySelected(isSelected)
            element.setAccessibilityValue(isSelected ? "已选中" : nil)
        }
        updateAccessibleFrames()
    }

    fileprivate func isDayFocused(_ day: CivilDate) -> Bool {
        focusedDay == day
    }

    private var weekdayHeight: CGFloat { 20 }

    private var rowCount: Int {
        max(1, days.count / 7)
    }

    private func cellRect(at index: Int) -> CGRect {
        let colWidth = bounds.width / 7
        let rowHeight = max(20, (bounds.height - weekdayHeight) / CGFloat(rowCount))
        return CGRect(
            x: CGFloat(index % 7) * colWidth,
            y: weekdayHeight + CGFloat(index / 7) * rowHeight,
            width: colWidth,
            height: rowHeight
        )
    }

    private func index(at point: CGPoint) -> Int? {
        guard point.x >= 0, point.x < bounds.width, point.y >= weekdayHeight, point.y < bounds.height else { return nil }
        let col = Int(point.x / (bounds.width / 7))
        let rowHeight = max(20, (bounds.height - weekdayHeight) / CGFloat(rowCount))
        let row = Int((point.y - weekdayHeight) / rowHeight)
        let idx = row * 7 + col
        return days.indices.contains(idx) ? idx : nil
    }

    override func draw(_ dirtyRect: NSRect) {
        let labels = weekStartsOnMonday ? ["一", "二", "三", "四", "五", "六", "日"] : ["日", "一", "二", "三", "四", "五", "六"]
        let colWidth = bounds.width / 7
        let headerAttrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 10.5, weight: .medium),
            .foregroundColor: theme.muted
        ]
        for (i, label) in labels.enumerated() {
            let str = NSAttributedString(string: label, attributes: headerAttrs)
            let size = str.size()
            str.draw(at: NSPoint(x: CGFloat(i) * colWidth + (colWidth - size.width) / 2, y: (weekdayHeight - size.height) / 2))
        }

        let dark = theme.kind == .graphite
        let selectedFill = theme.festive ? NSColor(hex: 0xe8ce86) : (dark ? NSColor(hex: 0xd6e1c9) : NSColor(hex: 0x263b31))
        let selectedText = theme.festive ? NSColor(hex: 0x284734) : (dark ? NSColor(hex: 0x283c2f) : NSColor(hex: 0xfbf9ef))

        for (index, day) in days.enumerated() {
            let rect = cellRect(at: index)
            let isCurrentMonth = day.year == displayedMonth.year && day.month == displayedMonth.month
            let isSelected = day == selectedDay
            let isFocused = day == focusedDay
            let isHovered = hoveredIndex == index

            let circleDiameter = min(rect.width - 6, rect.height - 4, 24)
            let circleRect = CGRect(
                x: rect.midX - circleDiameter / 2,
                y: rect.midY - circleDiameter / 2 - 1,
                width: circleDiameter,
                height: circleDiameter
            )

            if isHovered && !isSelected {
                theme.accent.withAlphaComponent(dark || theme.festive ? 0.16 : 0.10).setFill()
                NSBezierPath(ovalIn: circleRect).fill()
            }
            if isSelected {
                selectedFill.setFill()
                NSBezierPath(ovalIn: circleRect).fill()
            }
            if isFocused {
                theme.accent.setStroke()
                let ring = NSBezierPath(ovalIn: circleRect.insetBy(dx: -1.5, dy: -1.5))
                ring.lineWidth = 1.6
                ring.stroke()
            }

            let textColor: NSColor
            if isSelected {
                textColor = selectedText
            } else if !isCurrentMonth {
                textColor = theme.muted.withAlphaComponent(0.45)
            } else {
                textColor = theme.ink
            }
            let attrs: [NSAttributedString.Key: Any] = [
                .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: isSelected ? .bold : .medium),
                .foregroundColor: textColor
            ]
            let label = NSAttributedString(string: "\(day.day)", attributes: attrs)
            let size = label.size()
            label.draw(at: NSPoint(x: rect.midX - size.width / 2, y: circleRect.midY - size.height / 2))

            if let holiday = ChinaHolidayCalendar.entry(for: day) {
                let tagBase: NSColor
                if holiday.isRestDay {
                    tagBase = theme.kind == .ivory ? NSColor(hex: 0xa64633) : NSColor(hex: 0xf0bd82)
                } else {
                    tagBase = theme.muted
                }
                let tagColor = isCurrentMonth ? tagBase : tagBase.withAlphaComponent(0.45)
                let tagAttr = NSAttributedString(string: holiday.shortTag, attributes: [
                    .font: NSFont.systemFont(ofSize: 7.2, weight: .semibold),
                    .foregroundColor: tagColor
                ])
                let tagSize = tagAttr.size()
                let tagX = min(rect.maxX - tagSize.width - 1, circleRect.maxX - 1)
                let tagY = max(rect.minY, circleRect.minY - 1.5)
                tagAttr.draw(at: NSPoint(x: tagX, y: tagY))
            }

            if day == today && !isSelected {
                theme.accent.withAlphaComponent(0.55).setStroke()
                let todayRing = NSBezierPath(ovalIn: circleRect.insetBy(dx: 0.75, dy: 0.75))
                todayRing.lineWidth = 1.0
                todayRing.stroke()
            }
            if todoDays.contains(day) && !isSelected {
                let hasIncomplete = TodoStore.shared.hasIncompleteItems(for: day)
                (hasIncomplete ? theme.accent : theme.muted.withAlphaComponent(0.65)).setFill()
                NSBezierPath(ovalIn: CGRect(x: rect.midX - 1.5, y: circleRect.maxY + 1, width: 3, height: 3)).fill()
            } else if day == today && !isSelected {
                theme.accent.setFill()
                NSBezierPath(ovalIn: CGRect(x: rect.midX - 1.5, y: circleRect.maxY + 1, width: 3, height: 3)).fill()
            }
        }
    }
}

private final class MonthDateAccessibilityElement: NSAccessibilityElement {
    let day: CivilDate
    private weak var canvas: MonthGridCanvas?

    init(day: CivilDate, canvas: MonthGridCanvas) {
        self.day = day
        self.canvas = canvas
        super.init()
        setAccessibilityParent(canvas)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
    }

    override func isAccessibilityFocused() -> Bool {
        canvas?.isDayFocused(day) ?? false
    }

    override func accessibilityPerformPress() -> Bool {
        canvas?.onSelectDay?(day)
        return true
    }
}
