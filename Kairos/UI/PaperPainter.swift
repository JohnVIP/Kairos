import AppKit

enum PaperPainter {
    private static var cache: [String: NSImage] = [:]

    static func scene(day: CivilDate, today: CivilDate, look: PaperLook, scale: CGFloat, overlayRings: Bool = true) -> NSImage {
        let key = "scene:\(day):\(today):\(look.dark):\(look.festivalEnabled):\(look.weekStartsOnMonday):\(look.temperatureUnit.rawValue):\(scale):\(overlayRings)"
        if let cached = cache[key] { return cached }
        let image = render(size: CGSize(width: DesignMetrics.sceneWidth, height: DesignMetrics.sceneHeight), scale: scale) { ctx in
            drawScene(in: ctx, day: day, today: today, look: look, overlayRings: overlayRings)
        }
        store(key, image)
        return image
    }

    static func pageTexture(day: CivilDate, today: CivilDate, look: PaperLook, scale: CGFloat, punchHoles: Bool) -> NSImage {
        let key = "page:\(day):\(today):\(look.dark):\(look.festivalEnabled):\(look.weekStartsOnMonday):\(look.temperatureUnit.rawValue):\(scale):\(punchHoles)"
        if let cached = cache[key] { return cached }
        let image = render(size: CGSize(width: DesignMetrics.paperWidth, height: DesignMetrics.sheetHeight), scale: scale) { ctx in
            drawPaper(in: ctx, day: day, today: today, look: look, punchHoles: punchHoles)
        }
        store(key, image)
        return image
    }

    static func ringFront(scale: CGFloat) -> NSImage {
        let key = "rings:\(scale)"
        if let cached = cache[key] { return cached }
        let image = render(size: CGSize(width: DesignMetrics.sceneWidth, height: DesignMetrics.sceneHeight), scale: scale) { ctx in
            drawFrontBinding(in: ctx)
        }
        store(key, image)
        return image
    }

    static func clearCache() {
        cache.removeAll()
    }

    private static func store(_ key: String, _ image: NSImage) {
        cache[key] = image
        if cache.count > 16, let first = cache.keys.first {
            cache.removeValue(forKey: first)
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

        // Masthead: Solar month on left, tracked English month/year & today indicator on right.
        drawText("\(months[day.month - 1])月", at: CGPoint(x: 24, y: 48), size: 20, color: fg, weight: .semibold, align: .left)
        drawText("\(monthEN[day.month - 1])  \(day.year)", at: CGPoint(x: w - 24, y: 37), size: 10.2, color: secondary, weight: .semibold, align: .right, kern: 0.6)
        if day == today {
            let todayLabel = "今日"
            let labelWidth = measureText(todayLabel, size: 10, weight: .semibold).width
            ctx.setFillColor(accent.cgColor)
            ctx.fillEllipse(in: CGRect(x: w - 24 - labelWidth - 8, y: 44.8, width: 3.5, height: 3.5))
            drawText(todayLabel, at: CGPoint(x: w - 24, y: 50), size: 10, color: accent, weight: .semibold, align: .right)
        } else {
            drawText("浏览日期", at: CGPoint(x: w - 24, y: 50), size: 10, color: accent, weight: .semibold, align: .right)
        }

        // Two-week solar mini-grid.
        let weekStart = day.startOfWeek(monday: look.weekStartsOnMonday)
        let labels = look.weekStartsOnMonday ? ["一", "二", "三", "四", "五", "六", "日"] : ["日", "一", "二", "三", "四", "五", "六"]
        let step: CGFloat = 41.5
        let base: CGFloat = 45
        for (index, label) in labels.enumerated() {
            drawText(label, at: CGPoint(x: base + CGFloat(index) * step, y: 71), size: 10.5, color: secondary, weight: .medium, align: .center)
        }
        for index in 0..<14 {
            let cell = weekStart.adding(days: index)
            let x = base + CGFloat(index % 7) * step
            let y = 91 + CGFloat(index / 7) * 23
            let picked = cell == day
            if picked {
                ctx.setFillColor((theme.festive ? NSColor(hex: 0xe8ce86) : (dark ? NSColor(hex: 0xd6e1c9) : NSColor(hex: 0x263b31))).cgColor)
                ctx.fillEllipse(in: CGRect(x: x - 11, y: y - 3.4 - 11, width: 22, height: 22))
            }
            let color: NSColor
            if picked {
                color = theme.festive ? NSColor(hex: 0x284734) : (dark ? NSColor(hex: 0x283c2f) : NSColor(hex: 0xfbf9ef))
            } else if cell.month != day.month {
                color = secondary.withAlphaComponent(0.75)
            } else {
                color = fg
            }
            drawText("\(cell.day)", at: CGPoint(x: x, y: y), size: 11.5, color: color, weight: picked ? .bold : .medium, align: .center, mono: true)
            if cell == today && !picked {
                ctx.setFillColor(accent.cgColor)
                ctx.fillEllipse(in: CGRect(x: x - 1.5, y: y + 5.2 - 1.5, width: 3, height: 3))
            }
        }

        let hairlineColor = (theme.festive
            ? NSColor(hex: 0xe1ca91, alpha: 0.25)
            : (dark ? NSColor(calibratedWhite: 0.85, alpha: 0.14) : NSColor(hex: 0x414f3e, alpha: 0.13))).cgColor
        drawHairline(in: ctx, from: CGPoint(x: 24, y: 128), to: CGPoint(x: w - 24, y: 128), color: hairlineColor, width: 0.75)

        // Hero Solar Centerpiece: weekday eyebrow + monumental day numeral.
        let weekdayIndex = day.weekday() - 1
        let weekdayCN = "星期\(weekdays[weekdayIndex])"
        let eyebrowRight = theme.festivalLabel ?? weekdayEN[weekdayIndex]
        let eyebrowLine = "\(weekdayCN)  ·  \(eyebrowRight)"
        let eyebrowKern: CGFloat = theme.festivalLabel == nil ? 0.9 : 0.4
        drawText(eyebrowLine, at: CGPoint(x: w / 2, y: 152), size: 11.8, color: accent, weight: .medium, align: .center, kern: eyebrowKern)
        drawText(String(format: "%02d", day.day), at: CGPoint(x: w / 2, y: 270), size: 124, color: theme.number, weight: .bold, align: .center, mono: true, kern: -2.4)

        // Editorial Dual-Info Folio: Lunar Calendar (left) & Weather (right).
        let subtleHairline = (theme.festive
            ? NSColor(hex: 0xe1ca91, alpha: 0.20)
            : (dark ? NSColor(calibratedWhite: 0.85, alpha: 0.12) : NSColor(hex: 0x414f3e, alpha: 0.11))).cgColor
        drawHairline(in: ctx, from: CGPoint(x: 24, y: 294), to: CGPoint(x: w - 24, y: 294), color: subtleHairline, width: 0.65)
        drawHairline(in: ctx, from: CGPoint(x: w / 2, y: 306), to: CGPoint(x: w / 2, y: 348), color: hairlineColor, width: 0.75)

        drawLunarColumn(in: ctx, lunar: lunar, theme: theme, dark: dark)
        drawWeatherColumn(in: ctx, day: day, today: today, theme: theme, look: look)

        // Bottom Daily AI Event Card.
        let card = CGRect(x: 18, y: 370, width: w - 36, height: 86)
        ctx.setFillColor(theme.cardFill.withAlphaComponent(theme.festive || dark ? 0.55 : 0.76).cgColor)
        ctx.addPath(CGPath(roundedRect: card, cornerWidth: 13, cornerHeight: 13, transform: nil))
        ctx.fillPath()
        ctx.setStrokeColor(accent.withAlphaComponent(0.26).cgColor)
        ctx.setLineWidth(0.75)
        ctx.addPath(CGPath(roundedRect: card.insetBy(dx: 0.5, dy: 0.5), cornerWidth: 13, cornerHeight: 13, transform: nil))
        ctx.strokePath()

        let copy = NewsRepository.shared.card(for: day, today: today)
        let header = copy.tag == "AI" ? "每日 AI 事件" : "每日 AI 事件  ·  \(copy.tag)"
        drawText(header, at: CGPoint(x: 30, y: 391), size: 10.5, color: accent, weight: .semibold, align: .left)
        drawWrapped(copy.title, in: CGRect(x: 30, y: 399, width: 280, height: 37), size: 14.8, color: fg)
        drawText(copy.status, at: CGPoint(x: 30, y: 446), size: 10, color: secondary, weight: .regular, align: .left)
    }

    private static func drawLunarColumn(in ctx: CGContext, lunar: LunarDate, theme: PaperTheme, dark: Bool) {
        let leftX: CGFloat = 24
        let maxRight: CGFloat = 160
        let primaryText = lunar.shortDate
        drawText(primaryText, at: CGPoint(x: leftX, y: 324), size: 16, color: theme.ink, weight: .semibold, align: .left)

        if let badge = lunar.highlightBadge {
            let textSize = measureText(primaryText, size: 16, weight: .semibold)
            let badgeSize = measureText(badge, size: 9.5, weight: .semibold)
            let pillWidth = badgeSize.width + 10
            let pillHeight: CGFloat = 16
            let pillX = leftX + textSize.width + 6
            if pillX + pillWidth <= maxRight {
                let pillRect = CGRect(x: pillX, y: 310.5, width: pillWidth, height: pillHeight)
                ctx.setFillColor(theme.accent.withAlphaComponent(theme.festive || dark ? 0.22 : 0.13).cgColor)
                ctx.addPath(CGPath(roundedRect: pillRect, cornerWidth: 4.5, cornerHeight: 4.5, transform: nil))
                ctx.fillPath()
                ctx.setStrokeColor(theme.accent.withAlphaComponent(0.32).cgColor)
                ctx.setLineWidth(0.6)
                ctx.addPath(CGPath(roundedRect: pillRect.insetBy(dx: 0.3, dy: 0.3), cornerWidth: 4.5, cornerHeight: 4.5, transform: nil))
                ctx.strokePath()
                drawText(badge, at: CGPoint(x: pillRect.midX, y: 321.3), size: 9.5, color: theme.accent, weight: .semibold, align: .center)
            }
        }

        let subLine: String
        if let festival = lunar.festival, let term = lunar.solarTerm, festival != term {
            subLine = "\(lunar.yearCaption) · \(term)"
        } else {
            subLine = "\(lunar.yearCaption) · 农历"
        }
        drawSingleLineTruncated(subLine, in: CGRect(x: leftX, y: 334, width: maxRight - leftX, height: 16), size: 10.5, color: theme.muted, weight: .regular)
    }

    private static func drawWeatherColumn(in ctx: CGContext, day: CivilDate, today: CivilDate, theme: PaperTheme, look: PaperLook) {
        let leftX: CGFloat = 182
        let maxRight: CGFloat = DesignMetrics.paperWidth - 24
        let unit = look.temperatureUnit
        let state = WeatherRepository.shared.state(for: day, today: today)

        switch state {
        case .available(let weather, let location, let isLiveToday, let offline):
            let condition = weather.condition
            drawSymbol(condition.symbolName, in: CGRect(x: leftX, y: 310, width: 19, height: 18), pointSize: 15.5, color: theme.accent, ctx: ctx)
            let primaryTempValue = isLiveToday ? (weather.currentTempC ?? weather.tempMaxC) : weather.tempMaxC
            let tempText = unit.formatted(primaryTempValue)
            let tempX = leftX + 24
            drawText(tempText, at: CGPoint(x: tempX, y: 324), size: 16.5, color: theme.ink, weight: .semibold, align: .left, mono: true)
            let tempWidth = measureText(tempText, size: 16.5, weight: .semibold, mono: true).width
            let condX = tempX + tempWidth + 5
            if condX + 16 <= maxRight {
                drawSingleLineTruncated(condition.label, in: CGRect(x: condX, y: 313.2, width: maxRight - condX, height: 17), size: 11.5, color: theme.ink.withAlphaComponent(0.86), weight: .medium)
            }
            let range = "\(unit.formatted(weather.tempMinC))/\(unit.formatted(weather.tempMaxC))"
            let bottomLine = offline ? "离线 · \(range)" : "\(location.displayName) · \(range)"
            drawSingleLineTruncated(bottomLine, in: CGRect(x: leftX, y: 334, width: maxRight - leftX, height: 16), size: 10.5, color: theme.muted, weight: .regular, mono: true)

        case .loading:
            drawSymbol("cloud.sun", in: CGRect(x: leftX, y: 310, width: 18, height: 18), pointSize: 14.5, color: theme.muted, ctx: ctx)
            drawSingleLineTruncated("获取天气中", in: CGRect(x: leftX + 23, y: 312, width: maxRight - leftX - 23, height: 18), size: 13, color: theme.muted, weight: .medium)
            drawSingleLineTruncated("正在同步当地天气", in: CGRect(x: leftX, y: 334, width: maxRight - leftX, height: 16), size: 10.5, color: theme.muted.withAlphaComponent(0.85), weight: .regular)

        case .outOfRange:
            drawSymbol("sun.horizon", in: CGRect(x: leftX, y: 310, width: 18, height: 18), pointSize: 14.5, color: theme.muted.withAlphaComponent(0.75), ctx: ctx)
            drawSingleLineTruncated("暂无天气", in: CGRect(x: leftX + 23, y: 312, width: maxRight - leftX - 23, height: 18), size: 13, color: theme.muted, weight: .medium)
            drawSingleLineTruncated("支持近期实况与预报", in: CGRect(x: leftX, y: 334, width: maxRight - leftX, height: 16), size: 10.5, color: theme.muted.withAlphaComponent(0.8), weight: .regular)

        case .unavailable:
            drawSymbol("cloud.slash", in: CGRect(x: leftX, y: 310, width: 18, height: 18), pointSize: 14.5, color: theme.muted.withAlphaComponent(0.8), ctx: ctx)
            drawSingleLineTruncated("天气暂不可用", in: CGRect(x: leftX + 23, y: 312, width: maxRight - leftX - 23, height: 18), size: 13, color: theme.muted, weight: .medium)
            drawSingleLineTruncated("点此重试或设城市", in: CGRect(x: leftX, y: 334, width: maxRight - leftX, height: 16), size: 10.5, color: theme.muted.withAlphaComponent(0.85), weight: .regular)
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

    private static func drawSingleLineTruncated(_ string: String, in rect: CGRect, size: CGFloat, color: NSColor, weight: NSFont.Weight, mono: Bool = false) {
        let font = mono
            ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
            : NSFont.systemFont(ofSize: size, weight: weight)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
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

    private static func drawWrapped(_ string: String, in rect: CGRect, size: CGFloat, color: NSColor) {
        let font = NSFont.systemFont(ofSize: size, weight: .semibold)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byTruncatingTail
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
        let size = attributed.size()
        ctx.saveGState()
        ctx.translateBy(x: origin.x, y: origin.y + size.height)
        ctx.scaleBy(x: 1, y: -1)
        attributed.draw(at: .zero)
        ctx.restoreGState()
    }
}
