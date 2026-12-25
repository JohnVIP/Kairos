// Offline macOS AppIcon bake (Option A: Heritage Pine & Tactile Ivory Curl).
// Run from the repository root:
// swiftc -O scripts/RenderAppIcon.swift -o /tmp/kairos-icon && /tmp/kairos-icon
import AppKit
import CoreGraphics
import Foundation
import simd

private typealias RGB = SIMD3<Double>
private func clamp01(_ x: Double) -> Double { min(1, max(0, x)) }
private func smooth(_ x: Double) -> Double { let t = clamp01(x); return t * t * (3 - 2 * t) }
private func bell(_ x: Double) -> Double { exp(-x * x) }

private struct Random {
    var seed: UInt64 = 137
    mutating func next() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed >> 32) / 4294967296.0
    }
}

private func makeCottonRelief(size: Int) -> [Double] {
    var rng = Random()
    var relief = [Double](repeating: 0, count: size * size)
    for step in [2, 4, 8, 16, 32, 64] {
        let cols = size / step + 2
        let grid = (0..<(cols * cols)).map { _ in rng.next() - 0.5 }
        for y in 0..<size {
            let gy = y / step
            let v = smooth(Double(y % step) / Double(step))
            for x in 0..<size {
                let gx = x / step
                let u = smooth(Double(x % step) / Double(step))
                let i = gy * cols + gx
                let top = grid[i] + (grid[i + 1] - grid[i]) * u
                let bot = grid[i + cols] + (grid[i + cols + 1] - grid[i + cols]) * u
                relief[y * size + x] += (top + (bot - top) * v) * (step >= 16 ? 0.55 : 0.35)
            }
        }
    }
    for _ in 0..<18000 {
        let x0 = rng.next() * Double(size)
        let y0 = rng.next() * Double(size)
        let len = 4 + 26 * pow(rng.next(), 2.8)
        let angle = rng.next() * .pi
        let bend = (rng.next() - 0.5) * 0.9
        let intensity = 0.28 + 0.9 * rng.next()
        var pt = SIMD2(x0, y0)
        for s in 0...Int(len) {
            let t = Double(s) / len
            let a = angle + t * bend
            pt += SIMD2(cos(a), sin(a) * 0.85)
            let ix = Int(pt.x), iy = Int(pt.y)
            if ix < 1 || iy < 1 || ix >= size - 2 || iy >= size - 2 { break }
            let amount = sin(t * .pi) * intensity * 0.5
            relief[iy * size + ix] += amount
        }
    }
    return relief
}

private func paperTextureImage(size: Int, base: RGB, strength: Double, relief: [Double]) -> CGImage {
    var bytes = [UInt8](repeating: 0, count: size * size * 4)
    for y in 0..<size {
        for x in 0..<size {
            let i = y * size + x
            let dx = relief[i] - relief[y * size + max(x - 1, 0)]
            let dy = relief[i] - relief[max(y - 1, 0) * size + x]
            let grain = min(14, max(-14, 3.8 * dx + 5.2 * dy + 1.4 * relief[i]))
            let u = Double(x) / Double(size), v = Double(y) / Double(size)
            let studioLight = 11.0 * bell((u - 0.25) / 0.72) * bell((v - 0.18) / 0.78) - 8.0 * v
            let col = simd_clamp(base + (RGB(1.0, 0.99, 0.94) * studioLight + RGB(repeating: grain)) * strength,
                                 RGB(repeating: 0), RGB(repeating: 255))
            let o = i * 4
            bytes[o] = UInt8(col.x.rounded())
            bytes[o + 1] = UInt8(col.y.rounded())
            bytes[o + 2] = UInt8(col.z.rounded())
            bytes[o + 3] = 255
        }
    }
    return CGImage(
        width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: size * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: CGDataProvider(data: Data(bytes) as CFData)!,
        decode: nil, shouldInterpolate: true, intent: .defaultIntent
    )!
}

/// Apple macOS continuous-curvature squircle matching native Dock icon silhouettes.
private func squirclePath(in rect: CGRect) -> CGPath {
    let path = CGMutablePath()
    let cx = rect.midX
    let cy = rect.midY
    let rx = rect.width / 2
    let ry = rect.height / 2
    let n: Double = 5.15
    let steps = 480
    for i in 0...steps {
        let theta = Double(i) / Double(steps) * 2.0 * .pi
        let ct = cos(theta), st = sin(theta)
        let px = cx + rx * CGFloat(copysign(pow(abs(ct), 2.0 / n), ct))
        let py = cy + ry * CGFloat(copysign(pow(abs(st), 2.0 / n), st))
        if i == 0 { path.move(to: CGPoint(x: px, y: py)) }
        else { path.addLine(to: CGPoint(x: px, y: py)) }
    }
    path.closeSubpath()
    return path
}

private func renderBindingRings(canvasSize: Int, centers: [Double], wireOffsets: [Double],
                                holeY: Double, loopRadiusY: Double, wireRadius: Double,
                                rear: Bool) -> CGImage {
    let w = canvasSize, h = canvasSize
    var depth = [Double](repeating: -.infinity, count: w * h)
    var normals = [RGB](repeating: .zero, count: w * h)
    var posX = [Double](repeating: 0, count: w * h)

    for (idx, center) in centers.enumerated() {
        let posNorm = centers.count > 1 ? Double(idx) / Double(centers.count - 1) - 0.5 : 0
        for offset in wireOffsets {
            let tStart = rear ? -1.92 : -0.05
            let tEnd = rear ? 0.04 : Double.pi
            for t in stride(from: tStart, through: tEnd, by: 0.0018) {
                let cx = center + offset + (wireRadius * 1.45) * sin(t) + 0.18 * wireRadius * (1 + cos(t))
                let cy = holeY - loopRadiusY * (1 + cos(t))
                let cz = loopRadiusY * sin(t)
                let minY = max(0, Int(floor(cy - wireRadius)))
                let maxY = min(h - 1, Int(ceil(cy + wireRadius)))
                let minX = max(0, Int(floor(cx - wireRadius)))
                let maxX = min(w - 1, Int(ceil(cx + wireRadius)))
                if minY > maxY || minX > maxX { continue }
                for y in minY...maxY {
                    let dy = (Double(y) + 0.5) - cy
                    let dy2 = dy * dy
                    for x in minX...maxX {
                        let dx = (Double(x) + 0.5) - cx
                        let q = wireRadius * wireRadius - dx * dx - dy2
                        if q <= 0 { continue }
                        let z = sqrt(q)
                        let i = y * w + x
                        if z + cz <= depth[i] { continue }
                        depth[i] = z + cz
                        normals[i] = RGB(dx, dy, z) / wireRadius
                        posX[i] = posNorm
                    }
                }
            }
        }
    }

    var bytes = [UInt8](repeating: 0, count: w * h * 4)
    for y in 0..<h {
        for x in 0..<w {
            let i = y * w + x
            guard depth[i].isFinite else { continue }
            let n = normals[i]
            let v = 2 * n.z * n - RGB(0, 0, 1)
            let a = atan2(v.x, v.z) + 0.26 * posX[i] + 0.20 * v.y
            let sky = smooth(0.5 - v.y * 3.5)
            var color = RGB(196, 192, 185) * (1 - sky) + RGB(172, 184, 196) * sky
            color *= 0.68 + 0.32 * smooth((-v.y + 0.52) * 2.5)
            color *= 1 - 0.80 * smooth((a + 0.22) * 5.8) * smooth((1.30 - a) * 4.0)
            color *= 1 - 0.78 * bell((a + 1.85) / 0.36)
            color += RGB(142, 144, 148) * bell((a + 0.62) / 0.42)
            color += RGB(130, 138, 152) * bell((a - 1.56) / 0.28)
            color += RGB(86, 88, 92) * bell((v.y + 0.68) / 0.18)
            color += RGB(126, 134, 142) * bell((v.y - 0.82) / 0.14)
            color *= 0.65 + 0.35 * smooth(n.z * 4.0)
            let fadeAtHole = smooth((holeY + wireRadius * 0.45 - Double(y)) / (wireRadius * 1.4))
            color *= 0.62 + 0.38 * fadeAtHole
            if rear { color *= 0.72 + 0.24 * smooth((holeY - Double(y)) / (loopRadiusY * 1.4)) }
            color = simd_clamp(color, RGB(repeating: 14), RGB(repeating: 255))
            let o = i * 4
            bytes[o] = UInt8(color.x.rounded())
            bytes[o + 1] = UInt8(color.y.rounded())
            bytes[o + 2] = UInt8(color.z.rounded())
            bytes[o + 3] = 255
        }
    }

    return CGImage(
        width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
        bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
        provider: CGDataProvider(data: Data(bytes) as CFData)!,
        decode: nil, shouldInterpolate: true, intent: .defaultIntent
    )!
}

private func drawCGImage(_ image: CGImage, in rect: CGRect, ctx: CGContext) {
    ctx.saveGState()
    ctx.translateBy(x: rect.minX, y: rect.maxY)
    ctx.scaleBy(x: 1, y: -1)
    ctx.draw(image, in: CGRect(origin: .zero, size: rect.size))
    ctx.restoreGState()
}

private func drawPunchedHoles(in ctx: CGContext, centers: [CGFloat], wireOffsets: [CGFloat], holeY: CGFloat, radius: CGFloat) {
    for c in centers {
        for off in wireOffsets {
            let x = c + off
            let rect = CGRect(x: x - radius, y: holeY - radius * 1.12, width: radius * 2, height: radius * 2.24)
            ctx.setFillColor(CGColor(gray: 0, alpha: 0.30))
            ctx.fillEllipse(in: rect.insetBy(dx: -2.2, dy: -2.2).offsetBy(dx: -0.8, dy: -1.4))
            ctx.setFillColor(CGColor(gray: 1, alpha: 0.55))
            ctx.fillEllipse(in: rect.insetBy(dx: -1.5, dy: -1.5).offsetBy(dx: 0.8, dy: 1.6))
            ctx.setFillColor(CGColor(srgbRed: 0.04, green: 0.06, blue: 0.05, alpha: 0.96))
            ctx.fillEllipse(in: rect)
        }
    }
}

private func drawRingContactShadows(in ctx: CGContext, centers: [CGFloat], wireOffsets: [CGFloat], holeY: CGFloat) {
    let cs = CGColorSpaceCreateDeviceGray()
    let grad = CGGradient(colorSpace: cs, colorComponents: [0, 1, 0, 0.44, 0, 0], locations: [0, 0.45, 1], count: 3)!
    for c in centers {
        for off in wireOffsets {
            let x = c + off
            ctx.saveGState()
            ctx.translateBy(x: x + 18, y: holeY - 12)
            ctx.rotate(by: 0.42)
            ctx.scaleBy(x: 19, y: 34)
            ctx.setAlpha(0.24)
            ctx.drawRadialGradient(grad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
            ctx.restoreGState()

            ctx.saveGState()
            ctx.translateBy(x: x + 8, y: holeY - 2)
            ctx.rotate(by: 0.42)
            ctx.scaleBy(x: 13, y: 20)
            ctx.setAlpha(0.42)
            ctx.drawRadialGradient(grad, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
            ctx.restoreGState()
        }
    }
}

private func renderMasterIcon() -> CGImage {
    let S = 1024
    let relief = makeCottonRelief(size: 860)
    let ivory = paperTextureImage(size: 860, base: RGB(247, 244, 235), strength: 0.85, relief: relief)
    let pine = paperTextureImage(size: 860, base: RGB(20, 66, 50), strength: 0.95, relief: relief)

    // Apple HIG macOS icon grid: 824x824 squircle inside 1024x1024 transparent canvas
    // Shifted slightly down by 20px so top steel loops stay well inside the 1024 canvas with clean Dock shadow room.
    let iconRect = CGRect(x: 100, y: 120, width: 824, height: 824)
    let squircle = squirclePath(in: iconRect)
    let ringCenters: [Double] = [282, 512, 742]
    let wireOffsets: [Double] = [-20, 17]
    let holeY: Double = 192

    let rearRings = renderBindingRings(canvasSize: S, centers: ringCenters, wireOffsets: wireOffsets,
                                       holeY: holeY, loopRadiusY: 66, wireRadius: 9.2, rear: true)
    let frontRings = renderBindingRings(canvasSize: S, centers: ringCenters, wireOffsets: wireOffsets,
                                        holeY: holeY, loopRadiusY: 66, wireRadius: 9.2, rear: false)

    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: S * 4,
        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.interpolationQuality = .high
    // Flip to top-left origin
    ctx.translateBy(x: 0, y: CGFloat(S))
    ctx.scaleBy(x: 1, y: -1)

    // Rear steel loops
    drawCGImage(rearRings, in: CGRect(x: 0, y: 0, width: S, height: S), ctx: ctx)

    // Subtle macOS HIG ambient Dock shadow beneath the squircle
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -18), blur: 32, color: CGColor(gray: 0, alpha: 0.30))
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    ctx.addPath(squircle)
    ctx.fillPath()
    ctx.restoreGState()

    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -5), blur: 10, color: CGColor(gray: 0, alpha: 0.18))
    ctx.setFillColor(CGColor(gray: 0, alpha: 1))
    ctx.addPath(squircle)
    ctx.fillPath()
    ctx.restoreGState()

    // Main clipped squircle body
    ctx.saveGState()
    ctx.addPath(squircle)
    ctx.clip()

    // Deep heritage pine-green under-sheet
    drawCGImage(pine, in: iconRect, ctx: ctx)

    // Bottom-right diagonal curl geometry
    let foldStart = CGPoint(x: iconRect.maxX - 270, y: iconRect.maxY + 4)
    let foldEnd = CGPoint(x: iconRect.maxX + 4, y: iconRect.maxY - 270)

    let topSheetPoly = CGMutablePath()
    topSheetPoly.move(to: CGPoint(x: iconRect.minX, y: iconRect.minY))
    topSheetPoly.addLine(to: CGPoint(x: iconRect.maxX, y: iconRect.minY))
    topSheetPoly.addLine(to: foldEnd)
    topSheetPoly.addQuadCurve(to: foldStart, control: CGPoint(x: iconRect.maxX - 146, y: iconRect.maxY - 146))
    topSheetPoly.addLine(to: CGPoint(x: iconRect.minX, y: iconRect.maxY))
    topSheetPoly.closeSubpath()

    // Shadow cast by lifting ivory corner onto deep pine sheet
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 14, height: -18), blur: 34, color: CGColor(gray: 0, alpha: 0.56))
    ctx.setFillColor(CGColor(srgbRed: 0.96, green: 0.95, blue: 0.92, alpha: 1))
    ctx.addPath(topSheetPoly)
    ctx.fillPath()
    ctx.restoreGState()

    // Top ivory cotton paper sheet
    ctx.saveGState()
    ctx.addPath(topSheetPoly)
    ctx.clip()
    drawCGImage(ivory, in: iconRect, ctx: ctx)

    // Concentric Solar + Lunar Balance Emblem
    let cx = iconRect.midX - 10
    let cy = iconRect.midY + 34
    let sunR: CGFloat = 142
    let gap: CGFloat = 20

    let goldGrad = CGGradient(colorsSpace: cs, colors: [
        CGColor(srgbRed: 0.91, green: 0.78, blue: 0.48, alpha: 1),
        CGColor(srgbRed: 0.76, green: 0.60, blue: 0.30, alpha: 1),
        CGColor(srgbRed: 0.88, green: 0.74, blue: 0.43, alpha: 1)
    ] as CFArray, locations: [0, 0.52, 1])!

    let pineGrad = CGGradient(colorsSpace: cs, colors: [
        CGColor(srgbRed: 0.11, green: 0.33, blue: 0.25, alpha: 1),
        CGColor(srgbRed: 0.06, green: 0.22, blue: 0.16, alpha: 1)
    ] as CFArray, locations: [0, 1])!

    ctx.saveGState()
    let sunRect = CGRect(x: cx - sunR, y: cy - sunR, width: sunR * 2, height: sunR * 2)
    ctx.addEllipse(in: sunRect)
    ctx.clip()
    ctx.drawLinearGradient(pineGrad, start: CGPoint(x: sunRect.minX, y: sunRect.minY),
                           end: CGPoint(x: sunRect.maxX, y: sunRect.maxY),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    ctx.saveGState()
    let moonR: CGFloat = sunR + gap + 12
    let moonCenter = CGPoint(x: cx + 38, y: cy + 28)
    let moonRect = CGRect(x: moonCenter.x - moonR, y: moonCenter.y - moonR, width: moonR * 2, height: moonR * 2)
    ctx.addEllipse(in: moonRect)
    ctx.clip()
    let cutR = sunR + gap
    let cutMask = CGMutablePath()
    cutMask.addRect(CGRect(x: 0, y: 0, width: S, height: S))
    cutMask.addEllipse(in: CGRect(x: cx - cutR, y: cy - cutR, width: cutR * 2, height: cutR * 2))
    ctx.addPath(cutMask)
    ctx.clip(using: .evenOdd)
    ctx.drawLinearGradient(goldGrad, start: CGPoint(x: moonRect.minX, y: moonRect.minY),
                           end: CGPoint(x: moonRect.maxX, y: moonRect.maxY),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    // Punched holes + ring contact shadows
    drawPunchedHoles(in: ctx, centers: ringCenters.map { CGFloat($0) },
                     wireOffsets: wireOffsets.map { CGFloat($0) }, holeY: CGFloat(holeY), radius: 14.5)
    drawRingContactShadows(in: ctx, centers: ringCenters.map { CGFloat($0) },
                           wireOffsets: wireOffsets.map { CGFloat($0) }, holeY: CGFloat(holeY))
    ctx.restoreGState()

    // Curled paper underside flap
    ctx.saveGState()
    let flap = CGMutablePath()
    flap.move(to: foldStart)
    flap.addQuadCurve(to: foldEnd, control: CGPoint(x: iconRect.maxX - 146, y: iconRect.maxY - 146))
    flap.addCurve(to: CGPoint(x: iconRect.maxX - 240, y: iconRect.maxY - 220),
                  control1: CGPoint(x: iconRect.maxX - 96, y: iconRect.maxY - 260),
                  control2: CGPoint(x: iconRect.maxX - 216, y: iconRect.maxY - 248))
    flap.addCurve(to: foldStart,
                  control1: CGPoint(x: iconRect.maxX - 252, y: iconRect.maxY - 196),
                  control2: CGPoint(x: iconRect.maxX - 260, y: iconRect.maxY - 96))
    flap.closeSubpath()

    ctx.setShadow(offset: CGSize(width: -8, height: 10), blur: 24, color: CGColor(gray: 0, alpha: 0.22))
    ctx.addPath(flap)
    ctx.setFillColor(CGColor(srgbRed: 0.93, green: 0.91, blue: 0.86, alpha: 1))
    ctx.fillPath()

    ctx.addPath(flap)
    ctx.clip()
    let flapGrad = CGGradient(colorsSpace: cs, colors: [
        CGColor(srgbRed: 0.83, green: 0.80, blue: 0.74, alpha: 1),
        CGColor(srgbRed: 0.99, green: 0.98, blue: 0.95, alpha: 1),
        CGColor(srgbRed: 0.91, green: 0.89, blue: 0.84, alpha: 1)
    ] as CFArray, locations: [0, 0.45, 1])!
    ctx.drawLinearGradient(flapGrad, start: CGPoint(x: iconRect.maxX - 135, y: iconRect.maxY - 135),
                           end: CGPoint(x: iconRect.maxX - 240, y: iconRect.maxY - 220),
                           options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.restoreGState()

    // Subtle outer bevel highlight so icon edge reads cleanly on both light & dark macOS Docks
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 0.38))
    ctx.setLineWidth(3)
    ctx.addPath(squircle)
    ctx.strokePath()
    ctx.setStrokeColor(CGColor(gray: 0, alpha: 0.12))
    ctx.setLineWidth(1.5)
    ctx.addPath(squircle)
    ctx.strokePath()
    ctx.restoreGState()

    // Front brushed steel loops
    drawCGImage(frontRings, in: CGRect(x: 0, y: 0, width: S, height: S), ctx: ctx)

    return ctx.makeImage()!
}

private func writeScaled(_ master: CGImage, pixels: Int, to url: URL) throws {
    let cs = CGColorSpace(name: CGColorSpace.sRGB)!
    let ctx = CGContext(
        data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
        space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    )!
    ctx.interpolationQuality = .high
    ctx.draw(master, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
    let scaled = ctx.makeImage()!
    let rep = NSBitmapImageRep(cgImage: scaled)
    let data = rep.representation(using: .png, properties: [:])!
    try data.write(to: url, options: .atomic)
}

private enum RenderAppIcon {
    static func run() throws {
        let assetsDir = URL(fileURLWithPath: "Kairos/Assets.xcassets", isDirectory: true)
        let appIconDir = assetsDir.appendingPathComponent("AppIcon.appiconset", isDirectory: true)
        try FileManager.default.createDirectory(at: appIconDir, withIntermediateDirectories: true)

        let assetsContents = """
        {
          "info" : {
            "author" : "xcode",
            "version" : 1
          }
        }
        """
        try Data(assetsContents.utf8).write(to: assetsDir.appendingPathComponent("Contents.json"), options: .atomic)

        let master = renderMasterIcon()
        let slots: [(size: Int, scale: Int, filename: String)] = [
            (16, 1, "icon_16x16.png"),
            (16, 2, "icon_16x16@2x.png"),
            (32, 1, "icon_32x32.png"),
            (32, 2, "icon_32x32@2x.png"),
            (128, 1, "icon_128x128.png"),
            (128, 2, "icon_128x128@2x.png"),
            (256, 1, "icon_256x256.png"),
            (256, 2, "icon_256x256@2x.png"),
            (512, 1, "icon_512x512.png"),
            (512, 2, "icon_512x512@2x.png")
        ]

        var imageEntries: [String] = []
        for slot in slots {
            try writeScaled(master, pixels: slot.size * slot.scale,
                            to: appIconDir.appendingPathComponent(slot.filename))
            imageEntries.append("""
                {
                  "filename" : "\(slot.filename)",
                  "idiom" : "mac",
                  "scale" : "\(slot.scale)x",
                  "size" : "\(slot.size)x\(slot.size)"
                }
            """)
        }

        let iconContents = """
        {
          "images" : [
        \(imageEntries.joined(separator: ",\n"))
          ],
          "info" : {
            "author" : "xcode",
            "version" : 1
          }
        }
        """
        try Data(iconContents.utf8).write(to: appIconDir.appendingPathComponent("Contents.json"), options: .atomic)
        print("Generated Kairos/Assets.xcassets/AppIcon.appiconset (10 macOS icon sizes)")
    }
}

try RenderAppIcon.run()
