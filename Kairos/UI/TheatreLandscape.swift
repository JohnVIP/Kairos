import AppKit

/// A transparent strip of layered ink. Coordinates are in paper points, positive y down.
struct TheatreLandscape {
    let month: Int
    let dark: Bool
    let c: CGContext
    typealias Ink = UInt32
    let cream: Ink = 0xfff7da
    let lamp: Ink = 0xffce71
    var accent: Ink { dark ? 0xff854b : 0xcf4826 }
    var snow: Ink { dark ? 0xc6dfea : 0xfffef7 }
    var winter: Bool { month == 1 || month == 12 }
    var night: Bool { month == 6 || month == 10 }
    var water: Bool { [3, 6, 7, 8, 9, 10, 11].contains(month) }
    var shore: Ink {
        switch month {
        case 1, 12: return 0x285168
        case 4, 5: return 0x39614c
        case 6, 10: return 0x1a3948
        case 8: return 0x2e5776
        case 9, 11: return 0x723e31
        default: return 0x1a5652
        }
    }
    var tint: Ink {
        switch month {
        case 1, 12: return 0x6793af
        case 4, 5: return 0x85a76f
        case 6, 10: return 0x315779
        case 7: return 0x568d8d
        case 8: return 0x4b91b0
        case 9, 11: return 0xba7043
        default: return 0x46847d
        }
    }

    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    func color(_ ink: Ink, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            srgbRed: CGFloat(ink >> 16) / 255, green: CGFloat((ink >> 8) & 255) / 255,
            blue: CGFloat(ink & 255) / 255, alpha: min(1, max(0, alpha)))
    }

    func line(_ ink: Ink, _ opacity: CGFloat, _ width: CGFloat, _ pts: CGPoint...) {
        c.setStrokeColor(color(ink, opacity))
        c.setLineWidth(width)
        c.addLines(between: pts)
        c.strokePath()
    }

    func shape(_ ink: Ink, _ opacity: CGFloat, _ pts: CGPoint...) {
        c.setFillColor(color(ink, opacity))
        c.addLines(between: pts)
        c.fillPath()
    }

    func oval(_ x: CGFloat, _ y: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ ink: Ink, _ opacity: CGFloat = 1) {
        c.setFillColor(color(ink, opacity))
        c.fillEllipse(in: CGRect(x: x - rx, y: y - ry, width: rx * 2, height: ry * 2))
    }

    func wash(_ colors: [CGColor], _ top: CGFloat, _ bottom: CGFloat) {
        guard
            let gradient = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: nil)
        else { return }
        c.drawLinearGradient(
            gradient, start: p(0, top), end: p(0, bottom), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func glow(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat, _ ink: Ink, _ alpha: CGFloat) {
        let stops = [color(ink, alpha), color(ink, alpha * 0.22), color(ink, 0)] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops, locations: nil)
        else { return }
        c.drawRadialGradient(
            gradient, startCenter: p(x, y), startRadius: 0,
            endCenter: p(x, y), endRadius: r, options: [])
    }

    func local(_ x: CGFloat, _ y: CGFloat, angle: CGFloat = 0, scale: CGFloat = 1, draw: () -> Void) {
        guard scale > 0 else { return }
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.rotate(by: angle)
        c.scaleBy(x: scale, y: scale)
        draw()
        c.restoreGState()
    }

    // Cache only static plates. The sun, characters and reflections follow continuous time.
    private static let plates: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.totalCostLimit = 12 * 1024 * 1024
        return cache
    }()

    func plate(foreground: Bool) {
        let key = "\(month)-\(dark)-\(foreground)" as NSString
        let image: CGImage
        if let cached = Self.plates.object(forKey: key) {
            image = cached
        } else {
            guard
                let buffer = CGContext(
                    data: nil, width: 1020, height: 282, bitsPerComponent: 8, bytesPerRow: 0,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return }
            buffer.translateBy(x: 0, y: 282)
            buffer.scaleBy(x: 3, y: -3)
            buffer.setLineCap(.round)
            buffer.setLineJoin(.round)
            let layer = TheatreLandscape(month: month, dark: dark, c: buffer)
            if foreground { layer.terrain() } else { layer.sky() }
            guard let rendered = buffer.makeImage() else { return }
            Self.plates.setObject(rendered, forKey: key, cost: rendered.bytesPerRow * rendered.height)
            image = rendered
        }
        c.saveGState()
        c.translateBy(x: 0, y: 94)
        c.scaleBy(x: 1, y: -1)
        c.draw(image, in: CGRect(x: 0, y: 0, width: 340, height: 94))
        c.restoreGState()
    }

    private func sky() {
        let horizon: Ink = winter ? 0xffdbaf : (month == 7 ? 0xd1e0d3 : 0xffc07d)
        if night {
            wash([color(shore, 0), color(0x28476b, 0.94), color(tint), color(0x83a5ac)], 0, 62)
        } else {
            wash([color(tint, 0), color(tint, dark ? 0.32 : 0.11), color(horizon, dark ? 0.38 : 0.65)], 0, 62)
        }
        var random = Speck(seed: UInt64(month))
        if night || dark {
            for _ in 0..<40 {
                let r = random.next * 0.8
                oval(random.next * 340, 8 + random.next * 40, r, r, cream, 0.72)
            }
        }
        for _ in 0..<16 {
            oval(
                random.next * 340, 14 + random.next * 32, random.next * 30 + 4, 0.35 + random.next, cream,
                night ? 0.1 : 0.33)
        }
    }

    private func terrain() {
        var random = Speck(seed: UInt64(410 + month))
        // Four progressively sharper ridges, with a clear central channel for the subject.
        for layer in 0..<4 {
            let base = CGFloat(30 + 9 * layer)
            let level = CGFloat(layer)
            let peaks = (0...17).map { i -> CGFloat in
                let shape = cos(CGFloat(i) * 0.37) * (winter ? 13 : 8)
                let gap = sin(CGFloat(i) * 0.19) * 10
                return base + gap - shape - random.next * (winter ? 23 : 16)
            }
            var ridge: [CGPoint] = []
            for i in 0...340 {
                let n = min(i / 20, 16)
                let t = CGFloat(i - n * 20) / 20
                var height = peaks[n] + (peaks[n + 1] - peaks[n]) * t
                height += 1.3 * sin(CGFloat(i) * 0.34 + level) + random.next * 1.65
                if month == 8 { height = 61 - (61 - height) * 0.54 }
                if winter { height = max(7, height) }
                ridge.append(p(CGFloat(i), min(62, height)))
            }
            c.saveGState()
            c.addLines(between: ridge + [p(340, 65), p(0, 65)])
            c.clip()
            let opacity: CGFloat = [0.28, 0.50, 0.78, 0.94][layer]
            wash([color(layer < 2 ? tint : shore, opacity), color(tint, opacity * 0.48)], base - 8, 63)
            for i in stride(from: 0, to: 340, by: 2) {
                let start = ridge[i]
                let reach = random.next * 13
                line(shore, 0.10, 0.6, start, p(start.x - reach * 0.6, start.y + reach))
                if winter && layer < 2 {
                    line(snow, 0.62, 1.6, start, p(start.x - reach * 0.4, start.y + reach * 0.5))
                }
            }
            c.restoreGState()
            if layer == 3 {
                for i in stride(from: 0, to: 340, by: 3) where i < 100 || i > 250 {
                    let h = random.next * 7
                    shape(
                        shore, 0.48, p(CGFloat(i) - 2, ridge[i].y + 2), p(CGFloat(i), ridge[i].y - h),
                        p(CGFloat(i) + 2, ridge[i].y + 2))
                }
            }
        }
        c.saveGState()
        c.clip(to: CGRect(x: 0, y: 62, width: 340, height: 32))
        if winter {
            wash([color(0xb3ced8), color(snow, 0.88), color(tint, 0.22)], 62, 95)
        } else if water {
            let sky: Ink = night ? 0x89aebf : 0xffdda0
            wash([color(sky, 0.74), color(tint, 0.65), color(shore, 0.86)], 62, 97)
            for _ in 0..<95 {
                let x = random.next * 340
                let y = 62 + random.next * 32
                oval(x, y, random.next * 13 + 1, random.next * 0.45 + 0.1, random.next > 0.5 ? cream : shore, 0.42)
            }
        } else {
            wash([color(0xadb877, 0.75), color(shore, 0.9)], 62, 96)
            for _ in 0..<124 {
                let x = random.next * 340
                let y = 67 + random.next * 27
                line(cream, 0.35, 0.5, p(x, y), p(x + 1, y - 4 * random.next))
                if random.next > 0.73 { oval(x, y - 3, 1, 0.85, random.next > 0.6 ? lamp : cream) }
            }
        }
        c.restoreGState()
        for side in 0...1 {
            c.saveGState()
            if side == 1 {
                c.translateBy(x: 340, y: 0)
                c.scaleBy(x: -1, y: 1)
            }
            let extent: CGFloat = (side == 1 && (month == 3 || month == 8)) ? 85 : 46
            shape(shore, 0.94, p(0, 42), p(extent * 0.33, 55), p(extent, 65), p(extent * 0.7, 67), p(0, 70))
            if winter { shape(snow, 0.9, p(0, 57), p(extent, 65), p(0, 70)) }
            for i in 0..<7 {
                let x = CGFloat(i) * 4.6
                let y = 59 + CGFloat(i)
                pine(x, y, height: (1 - x / 44) * (21 + random.next * 34), ink: shore, snowy: winter)
            }
            c.restoreGState()
        }
        if month == 3 || month == 8 {
            // Stone breakwater, lantern room, glazed gallery and painted bands.
            local(293, 59) {
                shape(0x254347, 1, p(-23, 3), p(-13, -3), p(7, -5), p(19, 4))
                shape(cream, 1, p(-6, 0), p(-3, -28), p(3, -28), p(6, 0))
                for y: CGFloat in [-21, -10] {
                    let w = 6 + y * 0.1
                    shape(0xc14d34, 1, p(-w, y), p(w, y), p(w + 0.5, y + 5), p(-w - 0.5, y + 5))
                }
                shape(shore, 0.25, p(0, 0), p(0, -28), p(3, -28), p(6, 0))
                line(shore, 1, 2, p(-6, -28), p(6, -28))
                shape(0x233b40, 1, p(-5, -34), p(0, -40), p(5, -34))
                line(shore, 1, 1, p(0, -42), p(0, -39))
                for x: CGFloat in [-3, 3] { line(shore, 1, 1, p(x, -28), p(x, -34)) }
                line(shore, 1, 2, p(-1, -1), p(-1, -5))
            }
        }
        if month == 12 {
            local(292, 63) {
                shape(0x81452e, 1, p(-17, 0), p(-17, -15), p(-4, -29), p(15, -15), p(15, 0))
                line(shore, 1, 4, p(8, -18), p(8, -30))
                shape(0x3d4650, 1, p(-22, -13), p(-5, -32), p(6, -32), p(21, -13), p(11, -13), p(-5, -25), p(-15, -13))
                line(snow, 1, 3, p(-22, -14), p(-5, -33), p(6, -33), p(21, -15))
                line(shore, 1, 5, p(6, 0), p(6, -10))
                line(snow, 0.95, 2, p(-21, 0), p(15, 0))
            }
        }
    }

    private func pine(_ x: CGFloat, _ y: CGFloat, height h: CGFloat, ink: Ink, snowy: Bool) {
        line(ink, 1, 1, p(x, y), p(x, y - h))
        for i in 1...6 {
            let f = CGFloat(i) / 7
            let top = y - h + f * h * 0.77
            let w = h * (0.045 + 0.17 * f)
            shape(
                ink, 0.97, p(x, top - h * 0.12), p(x - w, top + h * 0.12), p(x, top + h * 0.08),
                p(x + w, top + h * 0.14))
            if snowy {
                line(snow, 0.85, 0.85, p(x - w, top + h * 0.09), p(x, top - h * 0.12), p(x + w, top + h * 0.10))
            }
        }
    }

    struct Speck {
        var seed: UInt64
        var next: CGFloat {
            mutating get {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return CGFloat(seed >> 32) / CGFloat(UInt32.max)
            }
        }
    }
}
