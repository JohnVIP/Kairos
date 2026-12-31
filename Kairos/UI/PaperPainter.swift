import AppKit

enum PaperPainter {
    struct WeatherColumnLayout: Equatable {
        let tempText: String
        let tempFontSize: CGFloat
        let conditionText: String
        let cityText: String
        let cityWidth: CGFloat
        let rightText: String
        let rightFontSize: CGFloat
        let rightWidth: CGFloat
    }

    private static var cache: [String: NSImage] = [:]
    private static var recentlyUsed: [String] = []

    static func scene(day: CivilDate, today: CivilDate, look: PaperLook, scale: CGFloat, overlayRings: Bool = true) -> NSImage {
        let todoRev = look.bottomCardMode == .dailyTodo ? TodoStore.shared.revision : 0
        let key = "scene:\(day):\(today):\(look.dark):\(look.festivalEnabled):\(look.weekStartsOnMonday):\(look.temperatureUnit.rawValue):\(look.bottomCardMode.rawValue):\(look.theatreEnabled):\(look.hasMail):\(todoRev):\(scale):\(overlayRings)"
        if let cached = cachedImage(for: key) { return cached }
        let image = render(size: CGSize(width: DesignMetrics.sceneWidth, height: DesignMetrics.sceneHeight), scale: scale) { ctx in
            drawScene(in: ctx, day: day, today: today, look: look, overlayRings: overlayRings)
        }
        store(key, image)
        return image
    }

    static func pageTexture(day: CivilDate, today: CivilDate, look: PaperLook, scale: CGFloat, punchHoles: Bool) -> NSImage {
        let todoRev = look.bottomCardMode == .dailyTodo ? TodoStore.shared.revision : 0
        let key = "page:\(day):\(today):\(look.dark):\(look.festivalEnabled):\(look.weekStartsOnMonday):\(look.temperatureUnit.rawValue):\(look.bottomCardMode.rawValue):\(look.theatreEnabled):\(look.hasMail):\(todoRev):\(scale):\(punchHoles)"
        if let cached = cachedImage(for: key) { return cached }
        let image = render(size: CGSize(width: DesignMetrics.paperWidth, height: DesignMetrics.sheetHeight), scale: scale) { ctx in
            drawPaper(in: ctx, day: day, today: today, look: look, punchHoles: punchHoles)
        }
        store(key, image)
        return image
    }

    static func ringFront(scale: CGFloat) -> NSImage {
        let key = "rings:\(scale)"
        if let cached = cachedImage(for: key) { return cached }
        let image = render(size: CGSize(width: DesignMetrics.sceneWidth, height: DesignMetrics.sceneHeight), scale: scale) { ctx in
            drawFrontBinding(in: ctx)
        }
        store(key, image)
        return image
    }

    static func clearCache() {
        cache.removeAll()
        recentlyUsed.removeAll()
    }

    private static func cachedImage(for key: String) -> NSImage? {
        guard let image = cache[key] else { return nil }
        recentlyUsed.removeAll { $0 == key }
        recentlyUsed.append(key)
        return image
    }

    private static func store(_ key: String, _ image: NSImage) {
        cache[key] = image
        recentlyUsed.append(key)
        if recentlyUsed.count > 32 {
            cache.removeValue(forKey: recentlyUsed.removeFirst())
        }
    }

    private static func render(size: CGSize, scale: CGFloat, draw: (CGContext) -> Void) -> NSImage {
        let pixelsWide = max(1, Int((size.width * scale).rounded()))
        let pixelsHigh = max(1, Int((size.height * scale).rounded()))
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: pixelsWide,
            pixelsHigh: pixelsHigh,
            bitsPerSample: 8,
            samplesPerPixel: 4,
            hasAlpha: true,
            isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0,
            bitsPerPixel: 0
        ) else {
            return NSImage(size: size)
        }
        rep.size = size
        NSGraphicsContext.saveGraphicsState()
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else {
            NSGraphicsContext.restoreGraphicsState()
            return NSImage(size: size)
        }
        context.imageInterpolation = .high
        NSGraphicsContext.current = context
        let ctx = context.cgContext
        ctx.saveGState()
        // NSGraphicsContext(bitmapImageRep:) already maps the rep's point size onto its pixels.
        // Scale only by the remaining factor so a Retina bitmap is not drawn twice as large and clipped.
        let existingScale = max(abs(ctx.ctm.a), 0.001)
        let extraScale = scale / existingScale
        ctx.scaleBy(x: extraScale, y: extraScale)
        // Keep AppKit's bottom-left origin, then map the design's top-left coordinates.
        ctx.translateBy(x: 0, y: size.height)
        ctx.scaleBy(x: 1, y: -1)
        draw(ctx)
        ctx.restoreGState()
        NSGraphicsContext.restoreGraphicsState()
        let image = NSImage(size: size)
        image.addRepresentation(rep)
        return image
    }

    private static func drawScene(in ctx: CGContext, day: CivilDate, today: CivilDate,
                                  look: PaperLook, overlayRings: Bool) {
        drawWires(AssetStore.wireBack, in: ctx)
        ctx.saveGState()
        ctx.translateBy(x: DesignMetrics.paperOriginX, y: DesignMetrics.paperOriginY)
        // The lower leaves stay on the desk when the top sheet turns. Keep them inside the original silhouette.
        ctx.saveGState()
        let depth = DesignMetrics.paperHeight - DesignMetrics.sheetHeight
        ctx.clip(to: CGRect(x: 0, y: DesignMetrics.sheetHeight - 24,
                            width: DesignMetrics.paperWidth, height: 24 + depth))
        let colors: [UInt32] = look.dark
            ? [0x222826, 0x49504d, 0x303833, 0x626660, 0x202722]
            : [0x817d72, 0xd0cabb, 0xa29c8f, 0xe1dbcd, 0x736f63]
        for (offset, color) in zip([depth, 2.6, 2, 1.5, 0.7], colors) {
            let rect = CGRect(x: 0, y: offset, width: DesignMetrics.paperWidth, height: DesignMetrics.sheetHeight)
            ctx.setFillColor(NSColor(hex: color).cgColor)
            ctx.addPath(CGPath(roundedRect: rect, cornerWidth: DesignMetrics.paperCorner,
                               cornerHeight: DesignMetrics.paperCorner, transform: nil))
            ctx.fillPath()
        }
        ctx.restoreGState()
        drawPaper(in: ctx, day: day, today: today, look: look, punchHoles: false)
        ctx.restoreGState()
        if overlayRings { drawFrontBinding(in: ctx) }
    }

    private static func drawPaper(in ctx: CGContext, day: CivilDate, today: CivilDate, look: PaperLook, punchHoles: Bool) {
        let theme = PaperTheme.resolve(day: day, dark: look.dark, festivalEnabled: look.festivalEnabled)
        let paperRect = CGRect(x: 0, y: 0, width: DesignMetrics.paperWidth, height: DesignMetrics.sheetHeight)
        ctx.saveGState()
        let path = CGPath(roundedRect: paperRect, cornerWidth: DesignMetrics.paperCorner,
                          cornerHeight: DesignMetrics.paperCorner, transform: nil)
        ctx.addPath(path)
        ctx.clip()
        if let stock = AssetStore.stock(for: theme.kind) {
            drawImage(stock, in: paperRect, ctx: ctx)
        } else {
            ctx.setFillColor(theme.paper.cgColor)
            ctx.fill(paperRect)
        }
        drawPerforations(in: ctx, punchHoles: punchHoles)
        drawContent(in: ctx, day: day, today: today, theme: theme, look: look)
        ctx.restoreGState()
    }

    private static let shadowGradient = CGGradient(
        colorSpace: CGColorSpaceCreateDeviceGray(), colorComponents: [0, 1, 0, 0.46, 0, 0],
        locations: [0, 0.44, 1], count: 3)!

    private static func drawFrontBinding(in ctx: CGContext) {
        func shadow(_ x: CGFloat, _ y: CGFloat, _ width: CGFloat, _ height: CGFloat, _ alpha: CGFloat) {
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: 0.44)
            ctx.scaleBy(x: width, y: height)
            ctx.setAlpha(alpha)
            ctx.drawRadialGradient(shadowGradient, startCenter: .zero, startRadius: 0,
                                   endCenter: .zero, endRadius: 1, options: [])
            ctx.restoreGState()
        }
        ctx.saveGState()
        ctx.translateBy(x: DesignMetrics.paperOriginX, y: DesignMetrics.paperOriginY)
        ctx.clip(to: CGRect(x: 0, y: 0, width: DesignMetrics.paperWidth, height: 26))
        for center in DesignMetrics.ringCenters {
            for offset in DesignMetrics.wireOffsets {
                ctx.saveGState()
                ctx.translateBy(x: center + offset, y: DesignMetrics.holeY)
                // Broad penumbra beneath the raised loop, tightening at the punched edge.
                shadow(6, -4.5, 5.8, 11, 0.27)
                shadow(2.4, -0.7, 4, 6.5, 0.46)
                ctx.restoreGState()
            }
        }
        ctx.restoreGState()
        drawWires(AssetStore.wireFront, in: ctx)
    }

    private static func drawPerforations(in ctx: CGContext, punchHoles: Bool) {
        for center in DesignMetrics.ringCenters {
            for offset in DesignMetrics.wireOffsets {
                ctx.saveGState()
                ctx.translateBy(x: center + offset, y: DesignMetrics.holeY)
                let opening = CGRect(x: -3.45, y: -3.95, width: 6.9, height: 7.9)
                ctx.setFillColor(CGColor(gray: 0, alpha: 0.32))
                ctx.fillEllipse(in: opening.insetBy(dx: -0.55, dy: -0.55).offsetBy(dx: -0.15, dy: -0.32))
                ctx.setFillColor(CGColor(gray: 1, alpha: 0.48))
                ctx.fillEllipse(in: opening.insetBy(dx: -0.38, dy: -0.38).offsetBy(dx: 0.18, dy: 0.4))
                ctx.setFillColor(CGColor(gray: 0.055, alpha: 0.98))
                ctx.fillEllipse(in: opening)
                if punchHoles {
                    ctx.setBlendMode(.clear)
                    ctx.fillEllipse(in: opening.insetBy(dx: 0.38, dy: 0.38))
                }
                ctx.restoreGState()
            }
        }
    }

    private static func drawContent(in ctx: CGContext, day: CivilDate, today: CivilDate, theme: PaperTheme, look: PaperLook) {
        let w = DesignMetrics.paperWidth
        let months = ["一", "二", "三", "四", "五", "六", "七", "八", "九", "十", "十一", "十二"]
        let monthEN = ["JAN", "FEB", "MAR", "APR", "MAY", "JUN", "JUL", "AUG", "SEP", "OCT", "NOV", "DEC"]
        let weekdays = ["日", "一", "二", "三", "四", "五", "六"]
        let weekdayEN = ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"]
        let dark = theme.kind == .graphite
        let fg = theme.ink
        let secondary = theme.muted
        let accent = theme.accent
        let lunar = LunarCalendar.lunarDate(for: day)

        // Masthead: clickable Solar month on left, tracked English month/year & today indicator on right.
        let monthTitle = "\(months[day.month - 1])月"
        drawText(monthTitle, at: CGPoint(x: 24, y: 57), size: 22, color: fg, weight: .semibold, align: .left)
        let monthTitleWidth = measureText(monthTitle, size: 22, weight: .semibold).width
        drawSymbol("chevron.down", in: CGRect(x: 24 + monthTitleWidth + 5, y: 46, width: 10, height: 10),
                   pointSize: 8.5, color: secondary.withAlphaComponent(0.65), ctx: ctx)
        drawText("\(monthEN[day.month - 1])  \(day.year)", at: CGPoint(x: w - 24, y: 44), size: 10.5, color: secondary, weight: .semibold, align: .right, kern: 0.7)
        if day == today {
            let todayLabel = "今日"
            let labelWidth = measureText(todayLabel, size: 10, weight: .semibold).width
            ctx.setFillColor(accent.cgColor)
            ctx.fillEllipse(in: CGRect(x: w - 24 - labelWidth - 8, y: 53.8, width: 3.5, height: 3.5))
            drawText(todayLabel, at: CGPoint(x: w - 24, y: 59), size: 10, color: accent, weight: .semibold, align: .right)
        } else {
            drawText("↩ 回到今天", at: CGPoint(x: w - 24, y: 59), size: 10, color: accent, weight: .semibold, align: .right)
        }

        let badge = look.hasMail ? "有信" : "玩法"
        let seal = theme.kind == .ivory ? NSColor(hex: 0xa14330) : NSColor(hex: 0xf2bd88)
        let badgeRect = CGRect(x: 142, y: 39, width: 56, height: 22)
        ctx.setFillColor(seal.withAlphaComponent(look.hasMail ? 1 : 0.09).cgColor)
        ctx.addPath(CGPath(roundedRect: badgeRect, cornerWidth: 7, cornerHeight: 7, transform: nil))
        ctx.fillPath()
        drawText(badge, at: CGPoint(x: 165, y: 54), size: 11, color: look.hasMail ? theme.paper : seal,
                 weight: .semibold, align: .center, kern: 1)
        drawSymbol("chevron.down", in: CGRect(x: 181, y: 46, width: 9, height: 9),
                   pointSize: 8, color: look.hasMail ? theme.paper : seal, ctx: ctx)

        let hairlineColor = (theme.festive
            ? NSColor(hex: 0xe1ca91, alpha: 0.25)
            : (dark ? NSColor(calibratedWhite: 0.85, alpha: 0.14) : NSColor(hex: 0x414f3e, alpha: 0.13))).cgColor
        drawHairline(in: ctx, from: CGPoint(x: 24, y: 74), to: CGPoint(x: w - 24, y: 74), color: hairlineColor, width: 0.65)

        // Hero Solar Centerpiece: generous editorial whitespace around weekday eyebrow + monumental numeral.
        let weekdayIndex = day.weekday() - 1
        let weekdayCN = "星期\(weekdays[weekdayIndex])"
        let holidayEntry = ChinaHolidayCalendar.entry(for: day)
        let eyebrowRight: String
        if let festivalLabel = theme.festivalLabel {
            eyebrowRight = festivalLabel
        } else if let holidayEntry {
            eyebrowRight = holidayEntry.isRestDay ? holidayEntry.holidayName : "\(holidayEntry.holidayName)调休"
        } else {
            eyebrowRight = weekdayEN[weekdayIndex]
        }
        let eyebrowLine = "\(weekdayCN)  ·  \(eyebrowRight)"
        let eyebrowKern: CGFloat = (theme.festivalLabel == nil && holidayEntry == nil) ? 1.0 : 0.45
        let eyebrowSize: CGFloat = look.theatreEnabled ? 11.5 : 12.5
        let eyebrowY: CGFloat = look.theatreEnabled ? 92 : 114
        if let holidayEntry {
            let lineW = measureText(eyebrowLine, size: eyebrowSize, weight: .medium, kern: eyebrowKern).width
            let pillSize: CGFloat = 15
            let gap: CGFloat = 6
            let totalW = lineW + gap + pillSize
            let startX = (w - totalW) / 2
            drawText(eyebrowLine, at: CGPoint(x: startX, y: eyebrowY), size: eyebrowSize, color: accent, weight: .medium, align: .left, kern: eyebrowKern)
            let pillColor: NSColor
            if holidayEntry.isRestDay {
                pillColor = theme.kind == .ivory ? NSColor(hex: 0xa64633) : NSColor(hex: 0xf0bd82)
            } else {
                pillColor = theme.kind == .ivory ? NSColor(hex: 0x5c6860) : NSColor(hex: 0xa8b3ac)
            }
            let pillRect = CGRect(x: startX + lineW + gap, y: eyebrowY - 12.2, width: pillSize, height: pillSize)
            ctx.saveGState()
            ctx.setFillColor(pillColor.withAlphaComponent(theme.kind == .ivory ? 0.13 : 0.22).cgColor)
            ctx.addPath(CGPath(roundedRect: pillRect, cornerWidth: 4, cornerHeight: 4, transform: nil))
            ctx.fillPath()
            ctx.setStrokeColor(pillColor.withAlphaComponent(theme.kind == .ivory ? 0.34 : 0.42).cgColor)
            ctx.setLineWidth(0.6)
            ctx.addPath(CGPath(roundedRect: pillRect.insetBy(dx: 0.3, dy: 0.3), cornerWidth: 4, cornerHeight: 4, transform: nil))
            ctx.strokePath()
            ctx.restoreGState()
            drawText(holidayEntry.shortTag, at: CGPoint(x: pillRect.midX, y: pillRect.minY + 11.2), size: 9, color: pillColor, weight: .semibold, align: .center)
        } else {
            drawText(eyebrowLine, at: CGPoint(x: w / 2, y: eyebrowY), size: eyebrowSize, color: accent, weight: .medium, align: .center, kern: eyebrowKern)
        }
        drawText(String(format: "%02d", day.day), at: CGPoint(x: w / 2, y: look.theatreEnabled ? 157 : 248), size: look.theatreEnabled ? 81 : 142, color: theme.number, weight: .bold, align: .center, mono: true, kern: -3.0)

        if look.theatreEnabled {
            let story = PaperTheatre(day: day, monday: look.weekStartsOnMonday)
            drawStory(story, in: ctx, theme: theme)
        }

        // Editorial Dual-Info Folio: Lunar Calendar (left) & Weather (right).
        let subtleHairline = (theme.festive
            ? NSColor(hex: 0xe1ca91, alpha: 0.20)
            : (dark ? NSColor(calibratedWhite: 0.85, alpha: 0.12) : NSColor(hex: 0x414f3e, alpha: 0.11))).cgColor
        drawHairline(in: ctx, from: CGPoint(x: 24, y: 286), to: CGPoint(x: w - 24, y: 286), color: subtleHairline, width: 0.65)
        drawHairline(in: ctx, from: CGPoint(x: w / 2, y: 298), to: CGPoint(x: w / 2, y: 344), color: hairlineColor, width: 0.75)

        drawLunarColumn(in: ctx, lunar: lunar, theme: theme, dark: dark)
        drawWeatherColumn(in: ctx, day: day, today: today, theme: theme, look: look)
        drawBottomCard(in: ctx, day: day, today: today, theme: theme, look: look, dark: dark)
    }

    static func drawStory(_ story: PaperTheatre, in ctx: CGContext, theme: PaperTheme, replay: StoryTimeline? = nil) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        let dissolving = (replay?.opacity ?? 1) < 1
        if let replay {
            ctx.clip(to: PaperRegions.story)
            if dissolving {
                ctx.setAlpha(replay.opacity)
                ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            }
            ctx.setFillColor(theme.paper.cgColor)
            ctx.fill(PaperRegions.story)
            if let stock = AssetStore.stock(for: theme.kind) {
                drawImage(stock, in: CGRect(x: 0, y: 0, width: DesignMetrics.paperWidth, height: DesignMetrics.sheetHeight), ctx: ctx)
            }
        }
        defer { if dissolving { ctx.endTransparencyLayer() } }
        story.draw(ctx, theme: theme, progress: replay?.progress)
        let control = CGRect(x: 24, y: 263.5, width: 16, height: 16)
        ctx.setFillColor(theme.accent.cgColor)
        ctx.fillEllipse(in: control)
        ctx.setFillColor(theme.paper.cgColor)
        if replay == nil {
            ctx.move(to: CGPoint(x: 30, y: 267.5))
            ctx.addLine(to: CGPoint(x: 36, y: 271.5))
            ctx.addLine(to: CGPoint(x: 30, y: 275.5))
            ctx.fillPath()
        } else {
            ctx.fill(CGRect(x: 29, y: 268.5, width: 6, height: 6))
        }
        drawText(story.title, at: CGPoint(x: 46, y: 275.5), size: 11.5, color: theme.accent, weight: .semibold, align: .left, kern: 0.6)
        drawText(story.caption, at: CGPoint(x: DesignMetrics.paperWidth/2, y: 275.5), size: 11.5, color: theme.ink, weight: .medium, align: .center, kern: 0.45)
        for i in 0...6 {
            let selected = i == story.frame
            let x = 259 + CGFloat(i) * 9
            ctx.setFillColor(theme.accent.withAlphaComponent(selected ? 1 : (i < story.frame ? 0.58 : 0.2)).cgColor)
            let mark = CGRect(x: x - 1.75, y: 269.75, width: 3.5, height: 3.5)
            ctx.fillEllipse(in: selected ? mark.insetBy(dx: -1.4, dy: -1.4) : mark)
        }
    }

    private static func drawBottomCard(in ctx: CGContext, day: CivilDate, today: CivilDate, theme: PaperTheme, look: PaperLook, dark: Bool) {
        let card = PaperRegions.bottomCard
        let fg = theme.ink
        let secondary = theme.muted
        let accent = theme.accent

        ctx.setFillColor(theme.cardFill.withAlphaComponent(theme.festive || dark ? 0.55 : 0.76).cgColor)
        ctx.addPath(CGPath(roundedRect: card, cornerWidth: 13, cornerHeight: 13, transform: nil))
        ctx.fillPath()
        ctx.setStrokeColor(accent.withAlphaComponent(0.15).cgColor)
        ctx.setLineWidth(0.75)
        ctx.addPath(CGPath(roundedRect: card.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 13, cornerHeight: 13, transform: nil))
        ctx.strokePath()

        if look.bottomCardMode == .aiEvents {
            let copy = NewsRepository.shared.card(for: day, today: today)
            let header = copy.tag == "AI" ? "每日 AI 事件" : "每日 AI 事件  ·  \(copy.tag)"
            drawText(header, at: CGPoint(x: 30, y: 387), size: 10.5, color: accent, weight: .semibold, align: .left)
            drawWrapped(copy.title, in: CGRect(x: 30, y: 396, width: 280, height: 37), size: 14.8, color: fg)
            drawText(copy.status, at: CGPoint(x: 30, y: 443), size: 10, color: secondary, weight: .regular, align: .left)
            return
        }

        let summary = TodoStore.shared.summary(for: day)
        if !summary.isEmpty {
            let title: String
            if day == today {
                title = "今日待办"
            } else if day < today {
                title = "待办记录"
            } else {
                title = "待办计划"
            }
            drawText(title, at: CGPoint(x: 30, y: 385), size: 10.5, color: accent, weight: .semibold, align: .left)
            if summary.allCompleted {
                drawText("全部完成 ✓", at: CGPoint(x: card.maxX - 12, y: 385), size: 10, color: accent, weight: .semibold, align: .right)
            } else {
                drawText("\(summary.completed)/\(summary.total)", at: CGPoint(x: card.maxX - 12, y: 385), size: 10, color: secondary, weight: .medium, align: .right, mono: true)
            }

            let checkStrokeColor = theme.festive || dark ? theme.paper : NSColor(hex: 0xfbf9ef)
            for (index, item) in summary.visibleItems.enumerated() {
                let row = PaperRegions.todoRowRect(at: index)
                let box = PaperRegions.todoCheckboxVisualRect(at: index)
                drawTodoCheckbox(in: ctx, rect: box, completed: item.isCompleted, accent: accent, checkColor: checkStrokeColor)
                let textRect = CGRect(x: 47, y: row.minY + 1.5, width: card.maxX - 12 - 47, height: 16)
                drawSingleLineTruncated(
                    item.title,
                    in: textRect,
                    size: 12,
                    color: item.isCompleted ? secondary.withAlphaComponent(0.75) : fg,
                    weight: item.isCompleted ? .regular : .medium,
                    strikethrough: item.isCompleted
                )
            }

            if summary.overflowCount > 0 {
                let overflowRow = PaperRegions.todoRowRect(at: 2)
                drawSingleLineTruncated(
                    "+ 还有 \(summary.overflowCount) 项 · 点此查看全部",
                    in: CGRect(x: 47, y: overflowRow.minY + 2.2, width: card.maxX - 12 - 47, height: 15),
                    size: 10.5,
                    color: secondary,
                    weight: .regular
                )
            }
            return
        }

        // Fallback when no todos exist for this day: calm offline almanac / daily reflection note.
        let note = DailyNoteCatalog.note(for: day)
        drawText(note.tag, at: CGPoint(x: 30, y: 386), size: 10.5, color: accent, weight: .semibold, align: .left)
        drawText("+ 记待办", at: CGPoint(x: card.maxX - 12, y: 386), size: 10, color: accent, weight: .medium, align: .right)
        drawNote(note.text, month: day.month, in: ctx, theme: theme)
        drawSingleLineTruncated(note.footnote, in: CGRect(x: 30, y: 434.5, width: 280, height: 15), size: 10, color: secondary, weight: .regular)
    }

    // Break at a natural pause so that even a short final clause has its own line.
    private static func drawNote(_ text: String, month: Int, in ctx: CGContext, theme: PaperTheme) {
        let font = NSFont(name: "Songti SC Bold", size: 14.5) ?? .systemFont(ofSize: 13.5, weight: .medium)
        let style: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: theme.ink]
        let lines = noteLines(text)
        let strings = lines.map { NSAttributedString(string: $0, attributes: style) }
        let width = strings.map { $0.size().width }.max() ?? 0
        guard width <= 280 else {
            drawWrapped(text, in: CGRect(x: 30, y: 394, width: 280, height: 37), size: 13.2,
                        color: theme.ink, weight: .medium, lineSpacing: 2)
            return
        }
        for (i, string) in strings.enumerated() {
            let y: CGFloat = strings.count == 1 ? 411 : (i == 0 ? 402 : 421)
            drawAttributed(string, at: CGPoint(x: 30, y: y - string.size().height / 2))
        }
        if width < 218 { drawSprig(month: month, in: ctx, theme: theme) }
    }

    static func noteLines(_ text: String) -> [String] {
        let cuts = text.indices.filter { "，。！？；".contains(text[$0]) && text.index(after: $0) != text.endIndex }
        func imbalance(_ boundary: String.Index) -> Int {
            abs(text[...boundary].count - text[text.index(after: boundary)...].count)
        }
        guard let split = cuts.min(by: { imbalance($0) < imbalance($1) }) else { return [text] }
        return [String(text[...split]), String(text[text.index(after: split)...])]
    }

    private static func drawSprig(month: Int, in ctx: CGContext, theme: PaperTheme) {
        ctx.saveGState()
        defer { ctx.restoreGState() }
        ctx.translateBy(x: 281, y: 415)
        let tone = theme.kind == .ivory ? NSColor(hex: 0x53604a) : theme.accent
        let warm = theme.kind == .ivory ? NSColor(hex: 0xc54c33) : NSColor(hex: 0xffb68b)
        ctx.setStrokeColor(tone.withAlphaComponent(0.63).cgColor)
        ctx.setLineWidth(1.1)
        ctx.setLineCap(.round)
        ctx.move(to: CGPoint(x: 21, y: 17))
        ctx.addCurve(to: CGPoint(x: -18, y: -17), control1: CGPoint(x: -3, y: 13), control2: CGPoint(x: 9, y: -15))
        ctx.strokePath()
        let season = (month % 12) / 3
        for (i, point) in [CGPoint(x: 10, y: 12), CGPoint(x: 4, y: 4), CGPoint(x: 0, y: -6),
                           CGPoint(x: -6, y: -13), CGPoint(x: -16, y: -17)].enumerated() {
            ctx.saveGState()
            ctx.translateBy(x: point.x, y: point.y)
            ctx.rotate(by: i.isMultiple(of: 2) ? -1.18 : 0.38)
            let leaf = season == 3 ? warm : tone
            ctx.setFillColor(leaf.withAlphaComponent(i.isMultiple(of: 2) ? 0.68 : 0.42).cgColor)
            ctx.move(to: .zero)
            ctx.addQuadCurve(to: CGPoint(x: -16, y: -3), control: CGPoint(x: -6, y: -10))
            ctx.addQuadCurve(to: .zero, control: CGPoint(x: -9, y: 3))
            ctx.fillPath()
            if season < 2 && i != 0 {
                ctx.translateBy(x: 4, y: -2)
                ctx.setFillColor(warm.withAlphaComponent(0.85).cgColor)
                for _ in 0..<(season == 0 ? 1 : 5) {
                    ctx.fillEllipse(in: CGRect(x: -2, y: -4, width: 4, height: 4))
                    ctx.rotate(by: 2 * .pi / 5)
                }
            }
            ctx.restoreGState()
        }
    }

    private static func drawTodoCheckbox(in ctx: CGContext, rect: CGRect, completed: Bool, accent: NSColor, checkColor: NSColor) {
        ctx.saveGState()
        if completed {
            ctx.setFillColor(accent.withAlphaComponent(0.88).cgColor)
            ctx.fillEllipse(in: rect)
            ctx.setStrokeColor(checkColor.cgColor)
            ctx.setLineWidth(1.35)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            ctx.move(to: CGPoint(x: rect.minX + rect.width * 0.27, y: rect.minY + rect.height * 0.53))
            ctx.addLine(to: CGPoint(x: rect.minX + rect.width * 0.44, y: rect.minY + rect.height * 0.71))
            ctx.addLine(to: CGPoint(x: rect.minX + rect.width * 0.74, y: rect.minY + rect.height * 0.33))
            ctx.strokePath()
        } else {
            ctx.setStrokeColor(accent.withAlphaComponent(0.72).cgColor)
            ctx.setLineWidth(1.15)
            ctx.strokeEllipse(in: rect.insetBy(dx: 0.6, dy: 0.6))
        }
        ctx.restoreGState()
    }

    private static func drawLunarColumn(in ctx: CGContext, lunar: LunarDate, theme: PaperTheme, dark: Bool) {
        let leftX: CGFloat = 24
        let maxRight: CGFloat = 160
        let primaryText = lunar.shortDate
        drawText(primaryText, at: CGPoint(x: leftX, y: 319), size: 16, color: theme.ink, weight: .semibold, align: .left)

        if let badge = lunar.highlightBadge {
            let textSize = measureText(primaryText, size: 16, weight: .semibold)
            let badgeSize = measureText(badge, size: 9.5, weight: .semibold)
            let pillWidth = badgeSize.width + 10
            let pillHeight: CGFloat = 16
            let pillX = leftX + textSize.width + 6
            if pillX + pillWidth <= maxRight {
                let pillRect = CGRect(x: pillX, y: 305.5, width: pillWidth, height: pillHeight)
                ctx.setFillColor(theme.accent.withAlphaComponent(theme.festive || dark ? 0.22 : 0.13).cgColor)
                ctx.addPath(CGPath(roundedRect: pillRect, cornerWidth: 4.5, cornerHeight: 4.5, transform: nil))
                ctx.fillPath()
                ctx.setStrokeColor(theme.accent.withAlphaComponent(0.32).cgColor)
                ctx.setLineWidth(0.6)
                ctx.addPath(CGPath(roundedRect: pillRect.insetBy(dx: 0.3, dy: 0.3), cornerWidth: 4.5, cornerHeight: 4.5, transform: nil))
                ctx.strokePath()
                drawText(badge, at: CGPoint(x: pillRect.midX, y: 316.3), size: 9.5, color: theme.accent, weight: .semibold, align: .center)
            }
        }

        let subLine: String
        if let festival = lunar.festival, let term = lunar.solarTerm, festival != term {
            subLine = "\(lunar.yearCaption) · \(term)"
        } else {
            subLine = "\(lunar.yearCaption) · 农历"
        }
        drawSingleLineTruncated(subLine, in: CGRect(x: leftX, y: 330, width: maxRight - leftX, height: 16), size: 10.5, color: theme.muted, weight: .regular)
    }

    static func shortConditionLabel(_ full: String) -> String {
        switch full {
        case "晴间多云": return "多云"
        case "毛毛雨": return "小雨"
        case "强阵雨": return "阵雨"
        case "雷阵雨": return "雷雨"
        case "雷暴冰雹": return "雷暴"
        default: return full
        }
    }

    static func weatherColumnLayout(
        weather: DailyWeather,
        location: WeatherLocation,
        unit: TemperatureUnit,
        isLiveToday: Bool,
        offline: Bool,
        columnWidth: CGFloat = DesignMetrics.paperWidth - 24 - 182
    ) -> WeatherColumnLayout {
        let iconReserve: CGFloat = 22
        let row1Width = max(40, columnWidth - iconReserve)
        let primaryTempValue = isLiveToday ? (weather.currentTempC ?? weather.tempMaxC) : weather.tempMaxC
        let tempText = (isLiveToday ? "" : "高 ") + unit.formatted(primaryTempValue, includeUnitLetter: true)

        // Preserve the full temperature + "高 " distinction while keeping room for a short condition label when possible.
        var tempFontSize: CGFloat = 16.5
        var tempWidth = measureText(tempText, size: tempFontSize, weight: .semibold, mono: true).width
        if tempWidth > row1Width - 24 {
            tempFontSize = 15.0
            tempWidth = measureText(tempText, size: tempFontSize, weight: .semibold, mono: true).width
        }
        if tempWidth > row1Width - 22 {
            tempFontSize = 14.0
            tempWidth = measureText(tempText, size: tempFontSize, weight: .semibold, mono: true).width
        }

        let fullCond = weather.condition.label
        let shortCond = shortConditionLabel(fullCond)
        let availCond = row1Width - tempWidth - 4
        let fullCondWidth = measureText(fullCond, size: 11.5, weight: .medium).width
        let shortCondWidth = measureText(shortCond, size: 11.5, weight: .medium).width
        let conditionText: String
        if fullCondWidth <= availCond {
            conditionText = fullCond
        } else if shortCondWidth <= availCond {
            conditionText = shortCond
        } else {
            conditionText = ""
        }

        // Row 2: guarantee minimum readable city width while keeping range/cache tag completely untruncated.
        let minCityWidth: CGFloat = 52
        let gap: CGFloat = 6
        let rangeText = "\(unit.formatted(weather.tempMinC))/\(unit.formatted(weather.tempMaxC))"
        var rightFontSize: CGFloat = 10.5
        let rightText: String
        var rightWidth: CGFloat
        if offline {
            let fullOffline = "缓存 · \(rangeText)"
            let fullWidth = ceil(measureText(fullOffline, size: rightFontSize, weight: .regular, mono: true).width)
            if columnWidth - fullWidth - gap >= minCityWidth {
                rightText = fullOffline
                rightWidth = fullWidth
            } else {
                rightText = "缓存"
                rightWidth = ceil(measureText(rightText, size: rightFontSize, weight: .medium).width)
            }
        } else {
            rightText = rangeText
            rightWidth = ceil(measureText(rightText, size: rightFontSize, weight: .regular, mono: true).width)
            if columnWidth - rightWidth - gap < minCityWidth {
                rightFontSize = 9.5
                rightWidth = ceil(measureText(rightText, size: rightFontSize, weight: .regular, mono: true).width)
            }
        }
        let cityWidth = max(minCityWidth, columnWidth - rightWidth - gap)

        return WeatherColumnLayout(
            tempText: tempText,
            tempFontSize: tempFontSize,
            conditionText: conditionText,
            cityText: location.displayName,
            cityWidth: cityWidth,
            rightText: rightText,
            rightFontSize: rightFontSize,
            rightWidth: rightWidth
        )
    }

    private static func drawWeatherColumn(in ctx: CGContext, day: CivilDate, today: CivilDate, theme: PaperTheme, look: PaperLook) {
        let leftX: CGFloat = 182
        let maxRight: CGFloat = DesignMetrics.paperWidth - 24
        let columnWidth = maxRight - leftX
        let unit = look.temperatureUnit
        let state = WeatherRepository.shared.state(for: day, today: today)

        switch state {
        case .available(let weather, let location, let isLiveToday, let offline):
            let condition = weather.condition
            let layout = weatherColumnLayout(
                weather: weather,
                location: location,
                unit: unit,
                isLiveToday: isLiveToday,
                offline: offline,
                columnWidth: columnWidth
            )
            drawSymbol(condition.symbolName, in: CGRect(x: leftX, y: 305, width: 18, height: 18), pointSize: 15, color: theme.accent, ctx: ctx)
            let tempX = leftX + 22
            drawText(layout.tempText, at: CGPoint(x: tempX, y: 319), size: layout.tempFontSize, color: theme.ink, weight: .semibold, align: .left, mono: true)
            if !layout.conditionText.isEmpty {
                let tempWidth = measureText(layout.tempText, size: layout.tempFontSize, weight: .semibold, mono: true).width
                let condX = tempX + tempWidth + 4
                drawSingleLineTruncated(layout.conditionText, in: CGRect(x: condX, y: 308.2, width: max(1, maxRight - condX), height: 17), size: 11.5, color: theme.ink.withAlphaComponent(0.86), weight: .medium)
            }
            drawSingleLineTruncated(layout.cityText, in: CGRect(x: leftX, y: 330, width: layout.cityWidth, height: 16), size: 10.5, color: theme.muted, weight: .regular)
            drawText(layout.rightText, at: CGPoint(x: maxRight, y: 341.5), size: layout.rightFontSize, color: offline ? theme.accent : theme.muted, weight: offline ? .medium : .regular, align: .right, mono: true)

        case .hidden, .needsSetup:
            let hidden = state == .hidden
            drawSymbol(hidden ? "eye.slash" : "cloud.sun", in: CGRect(x: leftX, y: 305, width: 18, height: 18), pointSize: 14.5, color: theme.accent, ctx: ctx)
            drawSingleLineTruncated(hidden ? "天气已隐藏" : "设置天气", in: CGRect(x: leftX + 23, y: 307, width: columnWidth - 23, height: 18), size: 13, color: theme.ink, weight: .medium)
            drawSingleLineTruncated(hidden ? "查看农历详情" : "选择城市，查看天气", in: CGRect(x: leftX, y: 330, width: columnWidth, height: 16), size: 10.5, color: theme.muted, weight: .regular)

        case .loading:
            drawSymbol("cloud.sun", in: CGRect(x: leftX, y: 305, width: 18, height: 18), pointSize: 14.5, color: theme.muted, ctx: ctx)
            drawSingleLineTruncated(WeatherRepository.shared.isRefreshing ? "获取天气中" : "尚未获取天气", in: CGRect(x: leftX + 23, y: 307, width: maxRight - leftX - 23, height: 18), size: 13, color: theme.muted, weight: .medium)
            drawSingleLineTruncated("点此查看农历与天气", in: CGRect(x: leftX, y: 330, width: maxRight - leftX, height: 16), size: 10.5, color: theme.muted, weight: .regular)

        case .outOfRange:
            drawSymbol("sun.horizon", in: CGRect(x: leftX, y: 305, width: 18, height: 18), pointSize: 14.5, color: theme.muted.withAlphaComponent(0.75), ctx: ctx)
            drawSingleLineTruncated("暂无天气", in: CGRect(x: leftX + 23, y: 307, width: maxRight - leftX - 23, height: 18), size: 13, color: theme.muted, weight: .medium)
            drawSingleLineTruncated("可查前 31 天至后 15 天", in: CGRect(x: leftX, y: 330, width: maxRight - leftX, height: 16), size: 10.5, color: theme.muted, weight: .regular)

        case .unavailable:
            drawSymbol("cloud.slash", in: CGRect(x: leftX, y: 305, width: 18, height: 18), pointSize: 14.5, color: theme.muted, ctx: ctx)
            drawSingleLineTruncated("天气暂不可用", in: CGRect(x: leftX + 23, y: 307, width: maxRight - leftX - 23, height: 18), size: 13, color: theme.muted, weight: .medium)
            drawSingleLineTruncated("点此重试或设城市", in: CGRect(x: leftX, y: 330, width: maxRight - leftX, height: 16), size: 10.5, color: theme.muted, weight: .regular)
        }
    }

    private static func drawHairline(in ctx: CGContext, from start: CGPoint, to end: CGPoint, color: CGColor, width: CGFloat) {
        ctx.saveGState()
        ctx.setStrokeColor(color)
        ctx.setLineWidth(width)
        ctx.move(to: start)
        ctx.addLine(to: end)
        ctx.strokePath()
        ctx.restoreGState()
    }

    private static func drawSymbol(_ name: String, in rect: CGRect, pointSize: CGFloat, color: NSColor, ctx: CGContext) {
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else { return }
        let config = NSImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color, color.withAlphaComponent(0.78)]))
        let symbol = base.withSymbolConfiguration(config) ?? base
        let symbolSize = symbol.size
        guard symbolSize.width > 0, symbolSize.height > 0 else { return }
        let scale = min(rect.width / symbolSize.width, rect.height / symbolSize.height)
        let drawWidth = symbolSize.width * scale
        let drawHeight = symbolSize.height * scale
        let target = CGRect(
            x: (rect.width - drawWidth) / 2,
            y: (rect.height - drawHeight) / 2,
            width: drawWidth,
            height: drawHeight
        )
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        symbol.draw(in: target, from: .zero, operation: .sourceOver, fraction: 1)
        ctx.restoreGState()
    }

    private static func measureText(_ string: String, size: CGFloat, weight: NSFont.Weight, mono: Bool = false, kern: CGFloat = 0) -> CGSize {
        let font = mono
            ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            : NSFont.systemFont(ofSize: size, weight: weight)
        var attributes: [NSAttributedString.Key: Any] = [.font: font]
        if kern != 0 { attributes[.kern] = kern }
        return NSAttributedString(string: string, attributes: attributes).size()
    }

    private static func drawSingleLineTruncated(_ string: String, in rect: CGRect, size: CGFloat, color: NSColor, weight: NSFont.Weight, mono: Bool = false, strikethrough: Bool = false) {
        let font = mono
            ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            : NSFont.systemFont(ofSize: size, weight: weight)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style
        ]
        if strikethrough {
            attributes[.strikethroughStyle] = NSUnderlineStyle.single.rawValue
            attributes[.strikethroughColor] = color.withAlphaComponent(0.75)
        }
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        NSAttributedString(string: string, attributes: attributes).draw(
            with: CGRect(x: 0, y: 0, width: rect.width, height: rect.height),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        )
        ctx.restoreGState()
    }

    private static func drawWires(_ wires: CGImage?, in ctx: CGContext) {
        guard let wires else { return }
        let rect = CGRect(x: DesignMetrics.paperOriginX, y: DesignMetrics.paperOriginY - DesignMetrics.bindingTop,
                          width: DesignMetrics.paperWidth, height: DesignMetrics.bindingHeight)
        drawImage(wires, in: rect, ctx: ctx)
    }

    private static func drawImage(_ cgImage: CGImage, in rect: CGRect, ctx: CGContext) {
        ctx.saveGState()
        // The design context is top-left flipped, so unflip locally before drawing CGImage.
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: rect.width, height: rect.height))
        ctx.restoreGState()
    }

    private static func drawText(_ string: String, at point: CGPoint, size: CGFloat, color: NSColor, weight: NSFont.Weight, align: NSTextAlignment, mono: Bool = false, kern: CGFloat = 0) {
        let font = mono
            ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            : NSFont.systemFont(ofSize: size, weight: weight)
        var attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color
        ]
        if kern != 0 {
            attributes[.kern] = kern
        }
        let attributed = NSAttributedString(string: string, attributes: attributes)
        let textSize = attributed.size()
        var origin = point
        origin.y -= textSize.height * 0.78
        switch align {
        case .center: origin.x -= textSize.width / 2
        case .right: origin.x -= textSize.width
        default: break
        }
        drawAttributed(attributed, at: origin)
    }

    private static func drawWrapped(_ string: String, in rect: CGRect, size: CGFloat, color: NSColor, weight: NSFont.Weight = .semibold, lineSpacing: CGFloat = 0) {
        let font = NSFont.systemFont(ofSize: size, weight: weight)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byWordWrapping
        if lineSpacing > 0 { style.lineSpacing = lineSpacing }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: font,
            .foregroundColor: color,
            .paragraphStyle: style
        ]
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.translateBy(x: rect.minX, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)
        NSAttributedString(string: string, attributes: attributes).draw(
            with: CGRect(x: 0, y: 0, width: rect.width, height: rect.height),
            options: [.usesLineFragmentOrigin, .truncatesLastVisibleLine]
        )
        ctx.restoreGState()
    }

    private static func drawAttributed(_ attributed: NSAttributedString, at origin: CGPoint) {
        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        if NSGraphicsContext.current?.isFlipped == true {
            attributed.draw(at: origin)
            return
        }
        let size = attributed.size()
        ctx.saveGState()
        ctx.translateBy(x: origin.x, y: origin.y + size.height)
        ctx.scaleBy(x: 1, y: -1)
        attributed.draw(at: .zero)
        ctx.restoreGState()
    }
}
