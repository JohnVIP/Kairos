import AppKit

final class PostOffice: NSWindowController, NSWindowDelegate, NSTextViewDelegate {
    private let box: LetterBox
    private let picker = NSPopUpButton()
    private let heading = NSTextField(labelWithString: "")
    private let note = NSTextField(labelWithString: "")
    private let date = NSDatePicker()
    private let shortcuts = NSSegmentedControl(labels: ["一周后", "一月后", "一年后"], trackingMode: .momentary, target: nil, action: nil)
    private let scroll = NSScrollView()
    private let editor = LetterEditor()
    private let mark = Postmark()
    private let dateLabel = NSTextField(labelWithString: "收信日")
    private let envelope = EnvelopeView()
    private let action = NSButton()
    private let remove = NSButton(title: "删除信件…", target: nil, action: nil)
    private let write = NSButton(title: "写一封信", target: nil, action: nil)
    private var selected: Letter?
    private var draft = ""
    private var draftDate: CivilDate?
    private var reading = false

    var hasUnsealedDraft: Bool {
        let text = selected == nil && window?.isVisible == true ? editor.string : draft
        return !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private var today: CivilDate { .today() }

    init(box: LetterBox = .shared) {
        self.box = box
        let panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 410, height: 444),
                            styleMask: [.titled, .closable], backing: .buffered, defer: false)
        super.init(window: panel)
        panel.title = "知时邮局"
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = true
        panel.delegate = self
        panel.center()
        let content = LetterPaper(frame: panel.contentView!.bounds)
        content.wantsLayer = true
        panel.contentView = content
        func add(_ v: NSView, _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
            v.frame = NSRect(x: x, y: y, width: w, height: h)
            content.addSubview(v)
        }
        add(picker, 21, 390, 266, 30)
        picker.target = self
        picker.action = #selector(choose)
        picker.setAccessibilityLabel("本机信箱")
        add(write, 290, 390, 100, 30)
        write.target = self
        write.action = #selector(compose)
        add(heading, 25, 331, 285, 36)
        add(mark, 305, 322, 80, 55)
        heading.font = NSFont(name: "Songti SC Bold", size: 21) ?? .systemFont(ofSize: 20, weight: .semibold)
        add(dateLabel, 25, 294, 43, 20)
        dateLabel.font = .systemFont(ofSize: 12, weight: .medium)
        dateLabel.textColor = .secondaryLabelColor
        add(date, 69, 291, 130, 27)
        date.controlSize = .small
        date.datePickerStyle = .textFieldAndStepper
        date.datePickerElements = .yearMonthDay
        date.calendar = .kairos
        date.setAccessibilityLabel("收信日期")
        add(shortcuts, 204, 291, 181, 27)
        shortcuts.target = self
        shortcuts.action = #selector(setDate)
        shortcuts.segmentDistribution = .fillEqually

        add(scroll, 25, 109, 360, 164)
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.wantsLayer = true
        scroll.layer?.cornerRadius = 10
        editor.frame = NSRect(origin: .zero, size: scroll.contentSize)
        editor.minSize = scroll.contentSize
        editor.isRichText = false
        editor.allowsUndo = false
        editor.autoresizingMask = [.width]
        editor.isVerticallyResizable = true
        editor.textContainer?.widthTracksTextView = true
        editor.textContainerInset = NSSize(width: 12, height: 12)
        editor.drawsBackground = false
        scroll.drawsBackground = false
        editor.font = NSFont(name: "Songti SC", size: 17) ?? .systemFont(ofSize: 16)
        editor.delegate = self
        editor.setAccessibilityLabel("给自己的信")
        editor.setAccessibilityHelp("最多 500 字，按 Command 加回车封信")
        scroll.documentView = editor
        add(envelope, 30, 132, 350, 126)
        envelope.setAccessibilityElement(true)
        envelope.setAccessibilityRole(.image)
        add(note, 25, 74, 360, 22)
        note.font = .systemFont(ofSize: 12)
        note.textColor = .secondaryLabelColor
        add(remove, 19, 20, 110, 34)
        remove.target = self
        remove.action = #selector(deleteLetter)
        add(action, 224, 20, 166, 34)
        action.bezelStyle = .rounded
        action.target = self
        action.action = #selector(submit)
        action.toolTip = "⌘ Return"
        action.keyEquivalent = "\r"
        action.keyEquivalentModifierMask = .command
    }

    required init?(coder: NSCoder) { fatalError() }

    func present(day: CivilDate) {
        if window?.isVisible != true {
            if draft.isEmpty { draftDate = day > today ? day : today.adding(days: 7) }
            let arrival = box.letters.first { $0.state(on: today) == .arrived }
            display(arrival ?? (draft.isEmpty ? box.letters.first(where: { $0.due == day }) : nil))
        }
        if let panel = window {
            panel.appearance = NSAppearance(named: PaperLook.current(systemDark: NSApp.effectiveAppearance.bestMatch(from: [.aqua,.darkAqua]) == .darkAqua).dark ? .darkAqua : .aqua)
        }
        NSApp.activate(ignoringOtherApps: true)
        showWindow(nil)
        window?.makeKeyAndOrderFront(nil)
        if selected == nil { window?.makeFirstResponder(editor) }
    }

    func windowWillClose(_ notification: Notification) {
        rememberDraft()
        editor.string = ""
        reading = false
    }

    private func rememberDraft() {
        if selected == nil {
            draft = editor.string
            draftDate = CivilDate.today(now: date.dateValue)
        }
    }

    func updateDay() {
        guard window?.isVisible == true, !reading else { return }
        rememberDraft()
        display(selected)
    }

    @objc private func compose() {
        rememberDraft()
        display(nil)
        window?.makeFirstResponder(editor)
    }

    @objc private func choose() {
        let id = picker.selectedItem?.representedObject as? UUID
        rememberDraft()
        display(box.letters.first { $0.id == id })
    }

    private func display(_ letter: Letter?, body: String? = nil) {
        selected = letter
        reading = body != nil
        let state = letter?.state(on: today)
        let composing = letter == nil
        picker.removeAllItems()
        picker.addItem(withTitle: draft.isEmpty ? "新信 · 寄给未来的自己" : "草稿 · 继续写信")
        let now = today
        let eve = LunarCalendar.lunarDate(for: now).festival == "除夕"
        let groups = Dictionary(grouping: box.letters.enumerated(), by: { entry in
            eve && entry.element.written > now.adding(months: -12) ? Int.max : entry.element.written.year
        })
        for year in groups.keys.sorted(by: >) {
            let items = groups[year] ?? []
            let section = year == Int.max ? "除夕回顾 · 近一年" : "\(year) 年写下"
            picker.menu?.addItem(.sectionHeader(title: "\(section) · \(items.count) 封"))
            for (i, item) in items {
                picker.addItem(withTitle: "\(item.due)  ·  \(item.state(on: now).rawValue)  ·  第 \(box.letters.count-i) 封")
                picker.lastItem?.representedObject = item.id
                if item.id == letter?.id { picker.select(picker.lastItem) }
            }
        }
        date.isHidden = !(composing || state == .sealed)
        shortcuts.isHidden = date.isHidden
        dateLabel.isHidden = date.isHidden
        note.textColor = .secondaryLabelColor
        mark.day = letter?.written ?? now
        date.minDate = today.adding(days: 1).noonDate()
        date.dateValue = max(letter?.due ?? draftDate ?? today.adding(days: 7), today.adding(days: 1)).noonDate()
        write.isHidden = composing
        date.toolTip = "收信日，按本机日期解锁"
        remove.isHidden = composing
        scroll.isHidden = !composing && !reading
        envelope.isHidden = !scroll.isHidden
        editor.isEditable = composing
        editor.string = body ?? (composing ? draft : "")
        editor.needsDisplay = true
        editor.scrollToBeginningOfDocument(nil)
        if let letter {
            envelope.setAccessibilityLabel(state?.rawValue)
            heading.stringValue = reading ? "来自 \(letter.written) 的你" : (state == .sealed ? "信已封好，静候那一天" : "你有一封来自过去的信")
            note.stringValue = "写于 \(letter.written)    ·    收信日 \(letter.due)"
            action.title = reading ? "收起信件" : (state == .sealed ? "更改收信日" : (state == .arrived ? "拆开这封信" : "重读这封信"))
            action.isEnabled = true
        } else {
            heading.stringValue = "亲爱的未来的我，"
            action.title = "封好这封信"
            updateCount()
        }
    }

    private func updateCount() {
        let count = editor.string.trimmingCharacters(in: .whitespacesAndNewlines).count
        let extra = count - LetterBox.limit
        note.textColor = box.damaged || extra > 0 ? .systemRed : .secondaryLabelColor
        if box.damaged {
            note.stringValue = "读取失败，已保护原文件"
        } else if extra > 0 {
            note.stringValue = "超出 \(extra) 字，请精简后再封信    ·    \(count) / \(LetterBox.limit)"
        } else {
            note.stringValue = "仅保存在这台 Mac 上    ·    \(count) / \(LetterBox.limit)"
        }
        action.isEnabled = !box.damaged && (1...LetterBox.limit).contains(count)
    }

    func textDidChange(_ notification: Notification) {
        editor.needsDisplay = true
        if selected == nil { updateCount() }
    }

    @objc private func setDate() {
        let options = [today.adding(days: 7), today.adding(months: 1), today.adding(months: 12)]
        guard options.indices.contains(shortcuts.selectedSegment) else { return }
        date.dateValue = options[shortcuts.selectedSegment].noonDate()
    }

    @objc private func submit() {
        window?.makeFirstResponder(nil)
        let due = CivilDate.today(now: date.dateValue)
        do {
            if let letter = selected {
                if reading {
                    display(letter)
                } else if !date.isHidden {
                    try box.changeDate(letter.id, to: due, today: today)
                    display(box.letters.first { $0.id == letter.id })
                } else {
                    let text = try box.unseal(letter.id, today: today)
                    display(box.letters.first { $0.id == letter.id }, body: text)
                }
            } else {
                let sent = try box.send(editor.string, due: due, today: today)
                draft = ""
                draftDate = nil
                display(sent)
            }
            if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
                let fade = CATransition()
                fade.duration = 0.38
                fade.type = .fade
                window?.contentView?.layer?.add(fade, forKey: "letter")
            }
        } catch { NSAlert(error: error).runModal() }
    }

    @objc private func deleteLetter() {
        guard let letter = selected else { return }
        let alert = NSAlert()
        alert.messageText = "删除收信日为 \(letter.due) 的信？"
        alert.informativeText = "这封信将从本机永久删除。"
        alert.addButton(withTitle: "取消")
        alert.addButton(withTitle: "删除").hasDestructiveAction = true
        guard alert.runModal() == .alertSecondButtonReturn else { return }
        do {
            try box.remove(letter.id)
            display(nil)
        } catch { NSAlert(error: error).runModal() }
    }
}

private final class LetterEditor: NSTextView {
    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard isEditable, string.isEmpty, !hasMarkedText() else { return }
        let x = textContainerOrigin.x + (textContainer?.lineFragmentPadding ?? 0)
        ("今天，有什么想留给那时的自己？" as NSString).draw(
            at: CGPoint(x: x + 2, y: textContainerOrigin.y),
            withAttributes: [.font: font ?? NSFont.systemFont(ofSize: 16),
                             .foregroundColor: NSColor.secondaryLabelColor])
        NSColor.labelColor.withAlphaComponent(0.12).setFill()
        for line in 0..<5 {
            CGRect(x: x, y: 40 + CGFloat(line)*27, width: bounds.width - 2*x, height: 0.65).fill()
        }
    }
}

private final class Postmark: NSView {
    var day = CivilDate.today() { didSet { needsDisplay = true } }

    override func draw(_ dirtyRect: NSRect) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        let ink = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            ? NSColor(hex: 0xf1a482) : NSColor(hex: 0xa43b26)
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: 52, y: bounds.midY)
        ctx.rotate(by: -0.14)
        ctx.setAlpha(0.84)
        ctx.setStrokeColor(ink.cgColor)
        ctx.setLineWidth(1.2)
        ctx.strokeEllipse(in: CGRect(x: -23, y: -23, width: 46, height: 46))
        ctx.setLineWidth(0.5)
        ctx.strokeEllipse(in: CGRect(x: -21, y: -21, width: 42, height: 42))
        for sign: CGFloat in [-1, 1] {
            ctx.move(to: CGPoint(x: -20, y: sign*6))
            ctx.addLine(to: CGPoint(x: 20, y: sign*6))
            ctx.strokePath()
        }
        for i in 0...2 {
            let y = CGFloat(i - 1) * 5
            ctx.move(to: CGPoint(x: -51, y: y))
            ctx.addCurve(to: CGPoint(x: -23, y: y), control1: CGPoint(x: -43, y: y+7), control2: CGPoint(x: -31, y: y-7))
            ctx.strokePath()
        }
        func imprint(_ text: String, _ y: CGFloat, _ size: CGFloat) {
            let line = NSAttributedString(string: text, attributes: [
                .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: .semibold), .foregroundColor: ink])
            line.draw(at: CGPoint(x: -line.size().width/2, y: y - line.size().height/2))
        }
        imprint("知 时", 12, 8)
        imprint(String(format: "%02d · %02d", day.month, day.day), 0, 9)
        imprint(String(day.year), -12, 8)
    }
}

private final class LetterPaper: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let dark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
        if let stock = AssetStore.stock(for: dark ? .graphite : .ivory) {
            NSGraphicsContext.current?.cgContext.draw(stock, in: bounds)
        }
        NSColor.labelColor.withAlphaComponent(0.14).setFill()
        NSRect(x: 25, y: 379, width: 360, height: 1).fill()
        NSColor.textBackgroundColor.withAlphaComponent(0.54).setFill()
        NSBezierPath(roundedRect: NSRect(x: 25, y: 109, width: 360, height: 164), xRadius: 10, yRadius: 10).fill()
    }
}

private final class EnvelopeView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        let rect = CGRect(x: bounds.midX - 95, y: 5, width: 190, height: 116)
        let paper = NSBezierPath(roundedRect: rect, xRadius: 6, yRadius: 6)
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowBlurRadius = 4
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.shadowColor = NSColor(hex: 0x401906, alpha: 0.24)
        shadow.set()
        NSColor(hex: 0xe5cfaa).setFill()
        paper.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGraphicsContext.saveGraphicsState()
        paper.addClip()
        NSGradient(starting: NSColor(hex: 0xf5e4be), ending: NSColor(hex: 0xd6af7e))?.draw(in: rect, angle: -75)
        let seam = NSBezierPath()
        seam.move(to: rect.origin)
        seam.line(to: CGPoint(x: bounds.midX, y: 79))
        seam.line(to: CGPoint(x: rect.maxX, y: rect.minY))
        NSColor(hex: 0xbf9e72).setStroke()
        seam.stroke()
        let flap = NSBezierPath()
        flap.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        flap.line(to: CGPoint(x: bounds.midX, y: 48))
        flap.line(to: CGPoint(x: rect.maxX, y: rect.maxY))
        NSGradient(starting: NSColor(hex: 0xfff1d4), ending: NSColor(hex: 0xe9cfa9))?.draw(in: flap, angle: -85)
        flap.stroke()
        if let stock = AssetStore.stock(for: .ivory), let ctx = NSGraphicsContext.current?.cgContext {
            ctx.setBlendMode(.multiply)
            ctx.draw(stock, in: rect)
        }
        NSGraphicsContext.restoreGraphicsState()
        let wax = NSBezierPath(ovalIn: NSRect(x: bounds.midX - 17, y: 35, width: 34, height: 34))
        NSGraphicsContext.saveGraphicsState()
        shadow.shadowBlurRadius = 2
        shadow.set()
        NSColor(hex: 0x962d1a).setFill()
        wax.fill()
        NSGraphicsContext.restoreGraphicsState()
        NSGradient(starting: NSColor(hex: 0xd76340), ending: NSColor(hex: 0x8a2016))?.draw(in: wax, angle: -55)
        NSColor(hex: 0xffbd83).setStroke()
        NSBezierPath(ovalIn: wax.bounds.insetBy(dx: 3, dy: 3)).stroke()
        ("时" as NSString).draw(at: CGPoint(x: bounds.midX - 9, y: 40),
            withAttributes: [.font: NSFont(name: "Songti SC Bold", size: 18) ?? NSFont.systemFont(ofSize: 18),
                             .foregroundColor: NSColor(hex: 0xffe6bc)])
    }
}
