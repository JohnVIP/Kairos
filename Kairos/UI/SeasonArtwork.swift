import AppKit
import CoreText
import ImageIO
import UniformTypeIdentifiers

/// The paper preview and 4K print use the same vector plates, in a 360 pt circular field.
struct SeasonArtwork {
    let page: SeasonPrint
    let count: Int
    let dark: Bool

    private typealias Ink = UInt32
    private var paper: Ink { dark ? 0x243637 : 0xf8f1df }
    private var snow: Ink { dark ? 0xc6ddde : 0xfffdf4 }
    private var outline: Ink { dark ? 0x14232a : 0x243d3a }
    private var mountain: Ink {
        switch page.season {
        case .spring: return dark ? 0x7caf9f : 0x326659
        case .summer: return dark ? 0x59b6aa : 0x136864
        case .autumn: return dark ? 0xd59459 : 0xa45134
        case .winter: return dark ? 0x9fbccb : 0x435f73
        }
    }
    private var water: Ink {
        switch page.season {
        case .spring: return 0x6ca69b
        case .summer: return 0x408e86
        case .autumn: return 0x648080
        case .winter: return 0x95adbf
        }
    }
    private var vermilion: Ink { 0xb63b26 }
    private var sun: Ink { page.season == .winter ? 0xe7a36a : 0xdf764a }

    func image(pixels: Int, wallpaper: Bool = false) -> CGImage? {
        let width = wallpaper ? 3840 : pixels, height = wallpaper ? 2160 : pixels
        guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                                  bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        ctx.translateBy(x: 0, y: CGFloat(height))
        ctx.scaleBy(x: 1, y: -1)
        let canvas = CGRect(x: 0, y: 0, width: width, height: height)
        if wallpaper {
            ctx.setFillColor(color(paper))
            ctx.fill(canvas)
            grain(ctx, in: canvas)
        }
        let size = CGFloat(height) * (wallpaper ? 0.74 : 1)
        ctx.translateBy(x: (CGFloat(width) - size) / 2, y: (CGFloat(height) - size) / 2)
        ctx.scaleBy(x: size / 360, y: size / 360)
        if wallpaper {
            ctx.setStrokeColor(color(mountain, 0.5))
            ctx.setLineWidth(0.5)
            ctx.strokeEllipse(in: CGRect(x: -6, y: -6, width: 372, height: 372))
        }
        draw(ctx)
        return ctx.makeImage()
    }

    func writeWallpaper(to url: URL) throws {
        guard count == 6, let artwork = image(pixels: 2160, wallpaper: true),
              let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(dest, artwork, nil)
        guard CGImageDestinationFinalize(dest) else { throw CocoaError(.fileWriteUnknown) }
    }

    private func color(_ ink: Ink, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(ink >> 16) / 255, green: CGFloat(ink >> 8 & 255) / 255,
                blue: CGFloat(ink & 255) / 255, alpha: alpha)
    }

    private func wash(_ ctx: CGContext, _ ink: Ink, _ from: CGFloat, _ to: CGFloat,
                      _ top: CGFloat, _ bottom: CGFloat) {
        let colors = [color(ink, from), color(ink, to)] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: nil) else { return }
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: top), end: CGPoint(x: 0, y: bottom),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private func oval(_ ctx: CGContext, _ x: CGFloat, _ y: CGFloat, _ rx: CGFloat,
                      _ ry: CGFloat, _ ink: Ink, _ opacity: CGFloat = 1) {
        ctx.setFillColor(color(ink, opacity))
        ctx.fillEllipse(in: CGRect(x: x-rx, y: y-ry, width: rx*2, height: ry*2))
    }

    private func line(_ ctx: CGContext, _ points: [CGPoint], _ ink: Ink, _ width: CGFloat, _ opacity: CGFloat = 1) {
        ctx.setStrokeColor(color(ink, opacity))
        ctx.setLineWidth(width)
        ctx.addLines(between: points)
        ctx.strokePath()
    }

    private func shape(_ ctx: CGContext, _ points: [CGPoint], _ ink: Ink, _ opacity: CGFloat = 1) {
        ctx.setFillColor(color(ink, opacity))
        ctx.addLines(between: points)
        ctx.fillPath()
    }

    private func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }

    private func draw(_ ctx: CGContext) {
        let field = CGRect(x: 0, y: 0, width: 360, height: 360)
        ctx.addEllipse(in: field)
        ctx.clip()
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)
        ctx.setFillColor(color(paper))
        ctx.fill(field)
        // Alternate the riverbank and vary the ridgeline by volume. Keep the seal upright.
        ctx.saveGState()
        if !page.year.isMultiple(of: 2) {
            ctx.translateBy(x: 360, y: 0)
            ctx.scaleBy(x: -1, y: 1)
        }
        wash(ctx, page.season == .winter ? water : sun, dark ? 0.18 : 0.28, 0, 0, 198)
        let x = CGFloat(page.seed % 47) + 200
        oval(ctx, x, 86, 31, 31, sun, 0.94)
        for i in 0..<5 {
            oval(ctx, x - 34 + CGFloat(i * 11), 98 + CGFloat(i * 4), 34 + CGFloat(i * 5), 1.25, paper, 0.72)
        }
        // A pale guide plate underneath the colour impressions.
        ridge(ctx, index: 0, strength: 0.19)
        if count >= 1 {
            ridge(ctx, index: 1, strength: 0.58)
            ridge(ctx, index: 2, strength: 0.94)
        }
        if count >= 2 { lake(ctx) }
        if count >= 3 {
            switch page.season {
            case .spring, .autumn: branch(ctx)
            case .summer: lotus(ctx)
            case .winter: pine(ctx)
            }
        }
        if count >= 4 {
            switch page.season {
            case .spring, .autumn: birds(ctx)
            case .summer: blossoms(ctx)
            case .winter: boat(ctx)
            }
        }
        if count >= 5 {
            switch page.season {
            case .spring, .autumn: boat(ctx)
            case .summer: dragonfly(ctx)
            case .winter: branch(ctx)
            }
        }
        if count >= 6 { weather(ctx) }
        ctx.restoreGState()
        if count >= 6 { seal(ctx) }
        grain(ctx, in: field)
        ctx.setStrokeColor(color(mountain, 0.38))
        ctx.setLineWidth(1)
        ctx.strokeEllipse(in: field)
    }

    private func ridge(_ ctx: CGContext, index: Int, strength: CGFloat) {
        var random = Variation(state: UInt64(page.seed + index * 73))
        let points = [
            [118, 85, 132, 114, 78, 140, 112, 143, 132, 91, 118, 72, 96],
            [99, 126, 143, 130, 161, 153, 170, 154, 169, 145, 151, 121, 95],
            [138, 165, 148, 173, 182, 201, 207, 200, 190, 193, 168, 166, 137]
        ][index]
        var path: [CGPoint] = []
        for i in 0...180 {
            let n = min(i / 15, 11), t = CGFloat(i - n*15) / 15
            let level = CGFloat(points[n]) + CGFloat(points[n+1] - points[n]) * t
            let y = page.season == .summer ? level * 0.6 + 79 : level
            let slope = sin(CGFloat(i) * 0.054 + CGFloat(page.seed % 17)) * CGFloat(3 - index) * 6
            let variation = slope + sin(CGFloat(i) * 0.63 + CGFloat(page.seed)) * 3 + random.value * 4
            path.append(p(CGFloat(i * 2), y + variation))
        }
        ctx.saveGState()
        ctx.addLines(between: path + [p(361, 222), p(-1, 222)])
        ctx.clip()
        wash(ctx, mountain, strength, strength * 0.16, CGFloat(90 + 40 * index), 225)
        for point in path {
            let length = random.value * 51
            line(ctx, [point, p(point.x - length * 0.47, point.y + length)], mountain, 1.5, 0.12)
            if page.season == .winter {
                line(ctx, [point, p(point.x - 6, point.y + 9 * random.value)], snow, 2, 0.78)
            }
        }
        ctx.restoreGState()
    }

    private func lake(_ ctx: CGContext) {
        var random = Variation(state: UInt64(page.seed))
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: 218, width: 360, height: 145))
        wash(ctx, water, 0.16, 0.86, 218, 360)
        for _ in 0..<112 {
            let x = random.value * 360, y = 219 + random.value * 140
            oval(ctx, x, y, 2 + random.value * 22, 0.32 + random.value * 0.7,
                 abs(x - CGFloat(page.seed % 47 + 200)) < 27 ? sun : (x < 180 ? snow : water), 0.47)
        }
        ctx.restoreGState()
        shape(ctx, [p(0, 188),p(25, 195),p(66, 214),p(110, 223),p(37, 226),p(0, 230)], mountain, 0.88)
        shape(ctx, [p(360, 171),p(306, 202),p(272, 213),p(185, 221),p(360, 224)], mountain, 0.8)
        for i in 0..<48 {
            let x = CGFloat(i) * 2 + 266
            let y = 221 - (x - 266) * 0.23, h = 4 + random.value * 17
            shape(ctx, [p(x-3,y),p(x,y-h),p(x+3,y)], outline, 0.42)
        }
    }

    private func branch(_ ctx: CGContext) {
        var random = Variation(state: UInt64(page.seed))
        let autumn = page.season == .autumn
        let winter = page.season == .winter
        ctx.saveGState()
        if winter { ctx.translateBy(x: 360, y: 14); ctx.scaleBy(x: -1, y: 1) }
        shape(ctx, [p(-3, 195),p(31, 148),p(53, 105),p(94, 67),p(152, 45),p(93, 72),
                    p(63, 110),p(38, 160),p(0, 221)], outline)
        for arm in [[p(34,156),p(73,127),p(102,128),p(140,106)],
                    [p(52,120),p(45,90),p(60,50)], [p(65,102),p(92,94),p(122,70),p(158,70)],
                    [p(96,69),p(106,42),p(135,17)], [p(24,168),p(60,163),p(80,151)]] {
            line(ctx, arm, outline, 2.1)
            for tip in arm.dropFirst() {
                for _ in 0..<(winter ? 2 : 4) {
                    let x = tip.x + random.value * 24 - 12, y = tip.y + random.value * 26 - 13
                    line(ctx, [tip,p(x,y)], outline, 0.9)
                    ctx.saveGState()
                    ctx.translateBy(x: x, y: y)
                    ctx.rotate(by: random.value * .pi)
                    let r = (winter ? 2.2 : 3) + 3 * random.value
                    if autumn {
                        var leaf: [CGPoint] = []
                        for i in 0..<14 {
                            let angle = CGFloat(i) * .pi / 7
                            let len = i.isMultiple(of: 2) ? r * 2.4 : r * 0.88
                            leaf.append(p(cos(angle)*len, sin(angle)*len))
                        }
                        shape(ctx, leaf, random.value < 0.5 ? vermilion : 0xe88a28, 0.94)
                    } else {
                        let pink: Ink = winter ? 0xc53336 : (random.value < 0.45 ? 0xe68277 : 0xc95050)
                        for _ in 0..<5 {
                            oval(ctx, 0, -r, r * 0.72, r, pink, 0.94)
                            ctx.rotate(by: .pi * 0.4)
                        }
                        oval(ctx, 0, 0, r * 0.51, r * 0.51, 0xf9d995)
                    }
                    ctx.restoreGState()
                }
            }
        }
        ctx.restoreGState()
    }

    private func birds(_ ctx: CGContext) {
        let autumn = page.season == .autumn
        for i in 0..<(autumn ? 7 : 3) {
            ctx.saveGState()
            ctx.translateBy(x: CGFloat(152 + i * (autumn ? 22 : 37)),
                            y: CGFloat(autumn ? 97 + abs(3 - i) * 10 : 137 - i * 21))
            ctx.rotate(by: i.isMultiple(of: 2) ? 0.21 : -0.18)
            let scale: CGFloat = autumn ? 0.48 : 1 - CGFloat(i) * 0.26
            ctx.scaleBy(x: scale, y: scale)
            let ink = dark ? snow : outline
            shape(ctx, [p(-22,-8),p(-9,-7),p(0,-1),p(10,-8),p(23,-10),p(10,-5),
                        p(2,4),p(8,10),p(0,6),p(-8,10),p(-2,4),p(-10,-4)], ink)
            ctx.restoreGState()
        }
    }

    private func boat(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: 215 + CGFloat(page.year % 18), y: 266)
        oval(ctx, 0, 4, 44, 2, outline, 0.25)
        oval(ctx, 6, 10, 25, 1.3, outline, 0.18)
        shape(ctx, [p(-50,-9),p(-23,-5),p(29,-5),p(50,-10),p(37,0),p(-33,0)], outline)
        ctx.saveGState()
        ctx.clip(to: CGRect(x: -6, y: -21, width: 37, height: 15))
        oval(ctx, 13,-6, 16,13, 0x895634)
        for x in stride(from: 6, through: 22, by: 4) {
            line(ctx, [p(CGFloat(x),-17),p(CGFloat(x)-3,-5)], 0xf7dba4, 1, 0.62)
        }
        ctx.restoreGState()
        line(ctx, [p(-35,-6),p(35,-6)], outline, 3)
        line(ctx, [p(-32,-20),p(-65,3)], outline, 1.3)
        shape(ctx, [p(-30,-25),p(-22,-24),p(-17,-6),p(-36,-6)], vermilion)
        oval(ctx,-27,-26,4,5,outline)
        shape(ctx, [p(-39,-29),p(-27,-36),p(-15,-29)], 0xce9438)
        ctx.restoreGState()
    }

    private func lotus(_ ctx: CGContext) {
        for (x,y,r): (CGFloat,CGFloat,CGFloat) in [(49,255,49),(97,229,37),(36,291,62),(120,305,54),(260,290,42),(317,249,39)] {
            line(ctx, [p(x,y),p(x-12,363)], outline, 2.2)
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: sin(x) * 0.25)
            oval(ctx,0,0,r,r*0.41,mountain)
            for i in 0..<14 {
                let a = CGFloat(i) * .pi / 7
                line(ctx,[.zero,p(cos(a)*r,sin(a)*r*0.4)],0xf7dc98,0.75,0.48)
            }
            ctx.restoreGState()
        }
    }

    private func blossoms(_ ctx: CGContext) {
        for (x,y): (CGFloat,CGFloat) in [(111,193),(209,252)] {
            line(ctx, [p(x,y),p(x-13,365)], outline, 2.2)
            for i in -3...3 {
                ctx.saveGState()
                ctx.translateBy(x: x, y: y)
                ctx.rotate(by: CGFloat(i) * 0.41)
                oval(ctx,0,-17,9,19,i.isMultiple(of: 2) ? 0xe07c81 : 0xfab6a7)
                line(ctx,[.zero,p(0,-32)],vermilion,0.75,0.5)
                ctx.restoreGState()
            }
            oval(ctx,x,y,9,4,0xe2a142)
        }
    }

    private func dragonfly(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: 171, y: 142)
        ctx.rotate(by: 0.46)
        line(ctx, [p(0,-5),p(0,27)], vermilion, 3)
        oval(ctx,0,-8,4,4,outline)
        for a: CGFloat in [-0.26,0.26] {
            ctx.rotate(by: a)
            for x: CGFloat in [-17,17] {
                oval(ctx,x,0,17,4,snow,0.88)
                line(ctx, [.zero,p(x*1.9,0)], outline, 0.8)
            }
            ctx.rotate(by: -a)
        }
        ctx.restoreGState()
    }

    private func pine(_ ctx: CGContext) {
        var random = Variation(state: UInt64(page.seed))
        shape(ctx, [p(0,246),p(45,242),p(81,255),p(126,269),p(145,281),p(76,313),p(0,324)],snow,0.94)
        for (x,y,h): (CGFloat,CGFloat,CGFloat) in [(14,294,163),(42,288,214),(77,266,147),(98,255,90)] {
            line(ctx, [p(x,y),p(x,y-h)], outline, 3)
            for i in 1...10 {
                let tip = y-h + h * CGFloat(i-1) / 13
                let spread = h * CGFloat(i+3) / 65
                for sign: CGFloat in [-1,1] {
                    let end = p(x + sign * spread, tip + 12 + random.value * 14)
                    shape(ctx, [p(x,tip),end,p(x,tip+33)], outline)
                    line(ctx, [p(x,tip-1),end], snow, 1+random.value*2, 0.89)
                    for j in 1...6 {
                        let f = CGFloat(j)/7
                        let base = p(x + sign*spread*f, tip+(end.y-tip)*f)
                        line(ctx,[base, p(base.x+sign*6,base.y+10*random.value)],snow,1.6,0.62)
                    }
                }
            }
        }
    }

    private func weather(_ ctx: CGContext) {
        var random = Variation(state: UInt64(page.seed))
        for _ in 0..<(page.season == .winter ? 230 : 63) {
            let x = random.value * 360, y = random.value * 360
            switch page.season {
            case .winter: oval(ctx,x,y,1.8,1.8,snow,random.value)
            case .autumn: oval(ctx,x,y,3,1.5,sun,random.value)
            case .spring, .summer:
                line(ctx, [p(x,y),p(x-6,y+17)], dark ? snow : water, 0.92,0.47)
            }
        }
    }

    private func seal(_ ctx: CGContext) {
        ctx.saveGState()
        ctx.translateBy(x: page.year.isMultiple(of: 2) ? 120 : 240, y: 246)
        ctx.rotate(by: -0.065)
        ctx.setFillColor(color(vermilion))
        ctx.addPath(CGPath(roundedRect: CGRect(x:-14,y:-24,width:28,height:48),
                           cornerWidth: 3,cornerHeight: 3,transform: nil))
        ctx.fillPath()
        ctx.setStrokeColor(color(0xfff1d2))
        ctx.setLineWidth(0.9)
        ctx.stroke(CGRect(x:-11.5,y:-21.5,width:23,height:43))
        ctx.scaleBy(x: 1, y: -1)
        let font = CTFontCreateWithName("Songti-SC-Bold" as CFString, 19, nil)
        for (word, y) in [("知",3),("时",-17)] {
            let text = NSAttributedString(string: word, attributes: [.font:font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String):color(0xfff1d2)])
            ctx.textMatrix = .identity
            ctx.textPosition = p(-9.5,CGFloat(y))
            CTLineDraw(CTLineCreateWithAttributedString(text), ctx)
        }
        let yearText = NSAttributedString(string: String(page.year), attributes: [
            .font: CTFontCreateWithName("Georgia" as CFString, 10, nil),
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color(dark ? snow : outline)
        ])
        ctx.textPosition = p(-12, -36)
        CTLineDraw(CTLineCreateWithAttributedString(yearText), ctx)
        ctx.restoreGState()
    }

    private func grain(_ ctx: CGContext, in rect: CGRect) {
        guard let texture = Self.texture else { return }
        ctx.saveGState()
        ctx.setBlendMode(.softLight)
        ctx.setAlpha(0.19)
        ctx.interpolationQuality = .none
        ctx.clip(to: rect)
        let tile = rect.width > 360 ? CGFloat(620) : 132
        ctx.draw(texture, in: CGRect(x: 0, y: 0, width: tile, height: tile), byTiling: true)
        ctx.restoreGState()
    }

    private static let texture: CGImage? = {
        var random = Variation(state: 173)
        let data = Data((0..<(256*256)).map { _ in UInt8(random.value * 255) })
        guard let provider = CGDataProvider(data: data as CFData) else { return nil }
        return CGImage(width: 256, height: 256, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 256,
                       space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: provider,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)
    }()

    private struct Variation {
        var state: UInt64
        var value: CGFloat {
            mutating get {
                state = state &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat(state >> 32) / CGFloat(UInt32.max)
            }
        }
    }
}
