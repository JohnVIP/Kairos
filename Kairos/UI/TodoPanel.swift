import AppKit

private final class FlippedTodoCardView: NSView {
    override var isFlipped: Bool { true }
}

final class TodoPanel: NSView, NSTextFieldDelegate {
    var onClose: (() -> Void)?

    private let todoStore: TodoStore
    private let card = FlippedTodoCardView()
    private let headerLabel = NSTextField(labelWithString: "")
    private let progressLabel = NSTextField(labelWithString: "")
    private let closeButton = NSButton()
    private let inputContainer = FlippedTodoCardView()
    private let inputField = NSTextField(string: "")
    private let addButton = NSButton()
    private let scroll = NSScrollView()
    private let listContent = FlippedTodoCardView()
    private let carryOverButton = NSButton(title: "", target: nil, action: nil)
    private let clearCompletedButton = NSButton(title: "清理已完成", target: nil, action: nil)

    private var rowViews: [TodoRowView] = []
    private let emptyTagLabel = NSTextField(wrappingLabelWithString: "")
    private let emptyQuoteLabel = NSTextField(wrappingLabelWithString: "")
    private let emptyFootnoteLabel = NSTextField(wrappingLabelWithString: "")
    private let emptyHintLabel = NSTextField(wrappingLabelWithString: "")

    private(set) var currentDay = CivilDate.today()
    private var currentToday = CivilDate.today()
    private var currentLook = PaperLook.current(systemDark: false)
    private var currentTheme = PaperTheme.resolve(day: CivilDate.today(), dark: false, festivalEnabled: true)

    var displayedItems: [TodoItem] {
        todoStore.items(for: currentDay)
    }

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }

    init(frame frameRect: NSRect = .zero, todoStore: TodoStore = .shared) {
        self.todoStore = todoStore
        super.init(frame: frameRect)
        wantsLayer = true
        isHidden = true

        card.wantsLayer = true
        card.layer?.cornerRadius = 18
        card.layer?.borderWidth = 0.75
        card.layer?.masksToBounds = true
        addSubview(card)

        headerLabel.font = .systemFont(ofSize: 13, weight: .semibold)
        headerLabel.isBezeled = false
        headerLabel.drawsBackground = false
        headerLabel.isEditable = false
        card.addSubview(headerLabel)

        progressLabel.font = .monospacedDigitSystemFont(ofSize: 11, weight: .medium)
        progressLabel.alignment = .right
        progressLabel.isBezeled = false
        progressLabel.drawsBackground = false
        progressLabel.isEditable = false
        card.addSubview(progressLabel)

        closeButton.image = NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: "关闭待办")
        closeButton.isBordered = false
        closeButton.toolTip = "关闭待办（Esc）"
        closeButton.keyEquivalent = "\u{1b}"
        closeButton.target = self
        closeButton.action = #selector(dismiss)
        card.addSubview(closeButton)

        inputContainer.wantsLayer = true
        inputContainer.layer?.cornerRadius = 9
        inputContainer.layer?.borderWidth = 0.75
        card.addSubview(inputContainer)

        inputField.isBezeled = false
        inputField.drawsBackground = false
        inputField.focusRingType = .none
        inputField.font = .systemFont(ofSize: 12.5)
        inputField.placeholderString = "写下一件事，回车添加…"
        inputField.delegate = self
        inputField.setAccessibilityLabel("新增待办事项")
        inputContainer.addSubview(inputField)

        addButton.image = NSImage(systemSymbolName: "plus.circle.fill", accessibilityDescription: "添加待办")
        addButton.isBordered = false
        addButton.toolTip = "添加待办（Return）"
        addButton.target = self
        addButton.action = #selector(submitInputField)
        inputContainer.addSubview(addButton)

        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.documentView = listContent
        card.addSubview(scroll)

        [emptyTagLabel, emptyQuoteLabel, emptyFootnoteLabel, emptyHintLabel].forEach {
            $0.isBezeled = false
            $0.drawsBackground = false
            $0.isEditable = false
            $0.maximumNumberOfLines = 0
            $0.lineBreakMode = .byWordWrapping
            listContent.addSubview($0)
        }
        emptyTagLabel.font = .systemFont(ofSize: 11, weight: .semibold)
        emptyQuoteLabel.font = .systemFont(ofSize: 13.5, weight: .medium)
        emptyFootnoteLabel.font = .systemFont(ofSize: 11)
        emptyHintLabel.font = .systemFont(ofSize: 11.5)

        carryOverButton.bezelStyle = .inline
        carryOverButton.target = self
        carryOverButton.action = #selector(carryOverAction)
        carryOverButton.isHidden = true
        card.addSubview(carryOverButton)

        clearCompletedButton.bezelStyle = .inline
        clearCompletedButton.target = self
        clearCompletedButton.action = #selector(clearCompletedAction)
        clearCompletedButton.isHidden = true
        card.addSubview(clearCompletedButton)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func show(day: CivilDate, today: CivilDate, look: PaperLook) {
        let opening = isHidden
        currentDay = day
        currentToday = today
        currentLook = look
        isHidden = false
        if opening {
            inputField.stringValue = ""
        }
        reloadContent()
        guard opening else { return }
        if let parent = superview { window?.invalidateCursorRects(for: parent) }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKey()
        window?.makeFirstResponder(inputField)
        NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
            .announcement: "\(headerLabel.stringValue)，共 \(displayedItems.count) 项待办",
            .priority: NSAccessibilityPriorityLevel.medium.rawValue
        ])
    }

    func updateIfVisible(day: CivilDate, today: CivilDate, look: PaperLook) {
        guard !isHidden else { return }
        currentDay = day
        currentToday = today
        currentLook = look
        reloadContent()
    }

    @objc func dismiss() {
        guard !isHidden else { return }
        if window?.firstResponder === inputField.currentEditor() {
            window?.makeFirstResponder(nil)
        }
        isHidden = true
        onClose?()
    }

    func containsCard(_ point: CGPoint) -> Bool {
        !isHidden && card.frame.contains(point)
    }

    @discardableResult
    func submitDraft(_ text: String) -> TodoItem? {
        let added = todoStore.add(title: text, for: currentDay)
        if let added {
            inputField.stringValue = ""
            reloadContent()
            scrollToBottom()
            NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
                .announcement: "已添加待办：\(added.title)",
                .priority: NSAccessibilityPriorityLevel.medium.rawValue
            ])
        }
        return added
    }

    @discardableResult
    func toggleItem(id: UUID) -> TodoItem? {
        let updated = todoStore.toggle(id: id, for: currentDay)
        reloadContent()
        if let updated {
            NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
                .announcement: (updated.isCompleted ? "已完成：" : "已取消完成：") + updated.title,
                .priority: NSAccessibilityPriorityLevel.medium.rawValue
            ])
        }
        return updated
    }

    @discardableResult
    func deleteItem(id: UUID) -> Bool {
        let removed = todoStore.delete(id: id, for: currentDay)
        if removed {
            reloadContent()
        }
        return removed
    }

    @discardableResult
    func carryOverPending() -> Int {
        let moved = todoStore.carryOverIncomplete(to: currentDay)
        if moved > 0 {
            reloadContent()
            NSAccessibility.post(element: self, notification: .announcementRequested, userInfo: [
                .announcement: "已将 \(moved) 项未完成待办顺延到今天",
                .priority: NSAccessibilityPriorityLevel.medium.rawValue
            ])
        }
        return moved
    }

    @discardableResult
    func clearCompletedItems() -> Int {
        let cleared = todoStore.clearCompleted(for: currentDay)
        if cleared > 0 {
            reloadContent()
        }
        return cleared
    }

    @objc private func submitInputField() {
        _ = submitDraft(inputField.stringValue)
        window?.makeFirstResponder(inputField)
    }

    @objc private func carryOverAction() {
        _ = carryOverPending()
    }

    @objc private func clearCompletedAction() {
        _ = clearCompletedItems()
    }

    func control(_ control: NSControl, textView: NSTextView, doCommandBy commandSelector: Selector) -> Bool {
        guard !textView.hasMarkedText() else { return false }
        if commandSelector == #selector(NSResponder.insertNewline(_:)) {
            submitInputField()
            return true
        }
        if commandSelector == #selector(NSResponder.cancelOperation(_:)) {
            dismiss()
            return true
        }
        return false
    }

    override func cancelOperation(_ sender: Any?) {
        dismiss()
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 {
            dismiss()
            return
        }
        super.keyDown(with: event)
    }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if !containsCard(point) { dismiss() }
    }

    override func layout() {
        super.layout()
        if !isHidden { updateLayout() }
    }

    private func reloadContent() {
        let theme = PaperTheme.resolve(day: currentDay, dark: currentLook.dark, festivalEnabled: currentLook.festivalEnabled)
        currentTheme = theme
        let appearanceName: NSAppearance.Name = theme.kind == .ivory ? .aqua : .darkAqua
        if card.appearance?.name != appearanceName {
            card.appearance = NSAppearance(named: appearanceName)
        }
        card.layer?.backgroundColor = theme.paper.cgColor
        card.layer?.borderColor = theme.accent.withAlphaComponent(0.28).cgColor

        let kindLabel: String
        if currentDay == currentToday {
            kindLabel = "今日待办"
        } else if currentDay < currentToday {
            kindLabel = "待办记录"
        } else {
            kindLabel = "待办计划"
        }
        headerLabel.stringValue = "\(currentDay.month)月\(currentDay.day)日 · \(kindLabel)"
        headerLabel.textColor = theme.accent

        let items = todoStore.items(for: currentDay)
        let completed = items.filter(\.isCompleted).count
        if items.isEmpty {
            progressLabel.stringValue = ""
        } else if completed == items.count {
            progressLabel.stringValue = "全部完成 ✓"
            progressLabel.textColor = theme.accent
        } else {
            progressLabel.stringValue = "\(completed)/\(items.count)"
            progressLabel.textColor = theme.muted
        }
        closeButton.contentTintColor = theme.muted

        let dark = theme.kind == .graphite
        inputContainer.layer?.backgroundColor = theme.cardFill.withAlphaComponent(theme.festive || dark ? 0.65 : 0.85).cgColor
        inputContainer.layer?.borderColor = theme.accent.withAlphaComponent(0.32).cgColor
        inputField.textColor = theme.ink
        inputField.placeholderAttributedString = NSAttributedString(
            string: "写下一件事，回车添加…",
            attributes: [
                .foregroundColor: theme.muted.withAlphaComponent(0.8),
                .font: NSFont.systemFont(ofSize: 12.5)
            ]
        )
        addButton.contentTintColor = theme.accent

        rowViews.forEach { $0.removeFromSuperview() }
        rowViews.removeAll()

        if items.isEmpty {
            let note = DailyNoteCatalog.note(for: currentDay)
            emptyTagLabel.stringValue = note.tag
            emptyTagLabel.textColor = theme.accent
            emptyQuoteLabel.stringValue = note.text
            emptyQuoteLabel.textColor = theme.ink
            emptyFootnoteLabel.stringValue = note.footnote
            emptyFootnoteLabel.textColor = theme.muted
            emptyHintLabel.stringValue = "当前暂无待办，可在上方直接记下 1～3 件要紧事。"
            emptyHintLabel.textColor = theme.muted.withAlphaComponent(0.85)
            [emptyTagLabel, emptyQuoteLabel, emptyFootnoteLabel, emptyHintLabel].forEach { $0.isHidden = false }
        } else {
            [emptyTagLabel, emptyQuoteLabel, emptyFootnoteLabel, emptyHintLabel].forEach { $0.isHidden = true }
            for (index, item) in items.enumerated() {
                let row = TodoRowView(
                    item: item,
                    theme: theme,
                    showDivider: index < items.count - 1,
                    onToggle: { [weak self] in _ = self?.toggleItem(id: item.id) },
                    onDelete: { [weak self] in _ = self?.deleteItem(id: item.id) }
                )
                listContent.addSubview(row)
                rowViews.append(row)
            }
        }

        let carryCount = currentDay == currentToday ? todoStore.pendingCarryOverCount(before: currentDay) : 0
        carryOverButton.isHidden = carryCount == 0
        if carryCount > 0 {
            carryOverButton.attributedTitle = NSAttributedString(
                string: "顺延未完成 (\(carryCount))",
                attributes: [.foregroundColor: theme.accent, .font: NSFont.systemFont(ofSize: 12, weight: .semibold)]
            )
        }
        clearCompletedButton.isHidden = completed == 0
        clearCompletedButton.attributedTitle = NSAttributedString(
            string: "清理已完成",
            attributes: [.foregroundColor: theme.muted, .font: NSFont.systemFont(ofSize: 12, weight: .medium)]
        )

        updateLayout()
        needsDisplay = true
    }

    private func updateLayout() {
        guard bounds.width > 1, bounds.height > 1 else { return }
        let width = max(216, (bounds.width * (DesignMetrics.paperWidth - 20) / DesignMetrics.sceneWidth).rounded())
        let maxHeight = max(210, (bounds.height * 0.78).rounded())
        let inset: CGFloat = width < 260 ? 14 : 18
        let oldY = scroll.contentView.bounds.minY

        closeButton.frame = NSRect(x: width - 36, y: 8, width: 26, height: 26)
        progressLabel.sizeToFit()
        let progressWidth = progressLabel.stringValue.isEmpty ? 0 : min(72, ceil(progressLabel.frame.width) + 4)
        progressLabel.frame = NSRect(x: closeButton.frame.minX - progressWidth - 4, y: 14, width: progressWidth, height: 16)
        headerLabel.frame = NSRect(x: inset, y: 13, width: max(60, progressLabel.frame.minX - inset - 6), height: 18)

        let inputTop: CGFloat = 42
        let inputHeight: CGFloat = 32
        inputContainer.frame = NSRect(x: inset, y: inputTop, width: width - inset * 2, height: inputHeight)
        addButton.frame = NSRect(x: inputContainer.bounds.width - 28, y: 4, width: 24, height: 24)
        inputField.frame = NSRect(x: 9, y: 7, width: max(40, addButton.frame.minX - 12), height: 19)

        let listTop = inputTop + inputHeight + 10
        let gutter: CGFloat = scroll.scrollerStyle == .legacy ? 16 : 0
        let contentWidth = max(120, width - inset * 2 - gutter)
        var contentHeight: CGFloat = 0

        if rowViews.isEmpty {
            func place(_ label: NSTextField, y: CGFloat) -> CGFloat {
                guard !label.isHidden, !label.stringValue.isEmpty else { return y }
                let size = label.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: contentWidth, height: 1000))
                let h = ceil(size?.height ?? 18) + 2
                label.frame = NSRect(x: 0, y: y, width: contentWidth, height: h)
                return label.frame.maxY
            }
            contentHeight = place(emptyTagLabel, y: 4)
            contentHeight = place(emptyQuoteLabel, y: contentHeight + 6)
            contentHeight = place(emptyFootnoteLabel, y: contentHeight + 6)
            contentHeight = place(emptyHintLabel, y: contentHeight + 14) + 6
        } else {
            for row in rowViews {
                let rowHeight = row.preferredHeight(forWidth: contentWidth)
                row.frame = NSRect(x: 0, y: contentHeight, width: contentWidth, height: rowHeight)
                contentHeight += rowHeight
            }
            contentHeight += 4
        }

        let hasFooter = !carryOverButton.isHidden || !clearCompletedButton.isHidden
        let footerHeight: CGFloat = hasFooter ? 38 : 14
        let idealHeight = listTop + max(108, contentHeight) + footerHeight
        let height = min(maxHeight, idealHeight)

        card.frame = NSRect(
            x: floor(bounds.midX - width / 2),
            y: floor(bounds.midY - height / 2),
            width: width,
            height: height
        )
        scroll.frame = NSRect(
            x: inset,
            y: listTop,
            width: width - inset,
            height: max(48, height - listTop - footerHeight)
        )
        listContent.frame = NSRect(x: 0, y: 0, width: contentWidth, height: contentHeight)

        if hasFooter {
            carryOverButton.sizeToFit()
            clearCompletedButton.sizeToFit()
            let footerY = height - footerHeight + 9
            carryOverButton.setFrameOrigin(NSPoint(x: inset, y: footerY))
            clearCompletedButton.setFrameOrigin(NSPoint(x: width - inset - clearCompletedButton.frame.width, y: footerY))
        }

        let maxScrollY = max(0, contentHeight - scroll.contentView.bounds.height)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: min(oldY, maxScrollY)))
        scroll.reflectScrolledClipView(scroll.contentView)
    }

    private func scrollToBottom() {
        let maxY = max(0, listContent.bounds.height - scroll.contentView.bounds.height)
        scroll.contentView.scroll(to: NSPoint(x: 0, y: maxY))
        scroll.reflectScrolledClipView(scroll.contentView)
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

private final class TodoRowView: NSView {
    private let item: TodoItem
    private let theme: PaperTheme
    private let showDivider: Bool
    private let onToggle: () -> Void
    private let onDelete: () -> Void

    private let checkButton = NSButton()
    private let titleLabel = NSTextField(wrappingLabelWithString: "")
    private let deleteButton = NSButton()

    override var isFlipped: Bool { true }

    init(
        item: TodoItem,
        theme: PaperTheme,
        showDivider: Bool,
        onToggle: @escaping () -> Void,
        onDelete: @escaping () -> Void
    ) {
        self.item = item
        self.theme = theme
        self.showDivider = showDivider
        self.onToggle = onToggle
        self.onDelete = onDelete
        super.init(frame: .zero)

        let symbol = item.isCompleted ? "checkmark.circle.fill" : "circle"
        checkButton.image = NSImage(systemSymbolName: symbol, accessibilityDescription: item.isCompleted ? "取消完成：\(item.title)" : "标记完成：\(item.title)")
        checkButton.isBordered = false
        checkButton.contentTintColor = item.isCompleted ? theme.accent : theme.muted
        checkButton.target = self
        checkButton.action = #selector(toggleAction)
        addSubview(checkButton)

        titleLabel.isBezeled = false
        titleLabel.drawsBackground = false
        titleLabel.isEditable = false
        titleLabel.maximumNumberOfLines = 3
        titleLabel.lineBreakMode = .byWordWrapping
        var attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 12.8, weight: item.isCompleted ? .regular : .medium),
            .foregroundColor: item.isCompleted ? theme.muted.withAlphaComponent(0.75) : theme.ink
        ]
        if item.isCompleted {
            attrs[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            attrs[.strikethroughColor] = theme.muted.withAlphaComponent(0.6)
        }
        titleLabel.attributedStringValue = NSAttributedString(string: item.title, attributes: attrs)
        addSubview(titleLabel)

        deleteButton.image = NSImage(systemSymbolName: "xmark", accessibilityDescription: "删除：\(item.title)")
        deleteButton.isBordered = false
        deleteButton.contentTintColor = theme.muted.withAlphaComponent(0.65)
        deleteButton.toolTip = "删除"
        deleteButton.target = self
        deleteButton.action = #selector(deleteAction)
        addSubview(deleteButton)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        let textWidth = max(40, width - 26 - 24)
        let size = titleLabel.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: textWidth, height: 200))
        return max(32, ceil(size?.height ?? 18) + 14)
    }

    override func layout() {
        super.layout()
        checkButton.frame = NSRect(x: 0, y: 6, width: 22, height: 22)
        deleteButton.frame = NSRect(x: bounds.width - 22, y: 7, width: 20, height: 20)
        let textWidth = max(40, deleteButton.frame.minX - checkButton.frame.maxX - 8)
        let size = titleLabel.cell?.cellSize(forBounds: NSRect(x: 0, y: 0, width: textWidth, height: 200))
        let h = ceil(size?.height ?? 18) + 2
        titleLabel.frame = NSRect(x: checkButton.frame.maxX + 4, y: floor((bounds.height - h) / 2), width: textWidth, height: h)
    }

    override func mouseUp(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        if !deleteButton.frame.contains(point) {
            onToggle()
        }
    }

    override func draw(_ dirtyRect: NSRect) {
        guard showDivider else { return }
        theme.muted.withAlphaComponent(0.14).setFill()
        NSRect(x: 26, y: bounds.height - 0.75, width: max(0, bounds.width - 26), height: 0.75).fill()
    }

    @objc private func toggleAction() { onToggle() }
    @objc private func deleteAction() { onDelete() }
}
