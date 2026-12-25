// Offline material bake. Run from the repository root:
// swiftc -O Kairos/UI/DesignMetrics.swift scripts/RenderMaterials.swift -o /tmp/kairos-materials && /tmp/kairos-materials
import AppKit
import simd

private typealias RGB = SIMD3<Double>
private func clamp(_ x: Double) -> Double { min(1, max(0, x)) }
private func smooth(_ x: Double) -> Double { let t = clamp(x); return t * t * (3 - 2 * t) }
private func bell(_ x: Double) -> Double { exp(-x * x) }

private struct Random {
    var seed: UInt64 = 91
    mutating func next() -> Double {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Double(seed >> 32) / 4294967296.0
    }
}

private struct Raster {
    let width: Int
    let height: Int
    var bytes: [UInt8]
    init(_ w: Int, _ h: Int) {
        width = w
        height = h
        bytes = Array(repeating: 0, count: w * h * 4)
    }

    mutating func put(_ x: Int, _ y: Int, _ rgb: RGB, alpha: Double = 1) {
        let i = (y * width + x) * 4
        for channel in 0...2 {
            bytes[i + channel] = UInt8(clamping: Int((rgb[channel] * alpha).rounded()))
        }
        bytes[i + 3] = UInt8((255 * alpha).rounded())
    }

    func save(_ name: String) throws {
        let image = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: 4 * width, space: CGColorSpace(name: CGColorSpace.sRGB)!,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
            provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil,
            shouldInterpolate: true, intent: .defaultIntent)!
        let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
        try png.write(to: URL(fileURLWithPath: "Kairos/Resources/\(name).png"), options: .atomic)
    }
}

// Orthographic, swept round wire. Intersect the view ray with overlapping spheres along
// the loop and keep the nearest surface normal. The back and front get separate depth passes.
private enum Steel {
    static let scale = 4
    static let samples = 3
    static let density = scale * samples
    static let radius = 2.24
    static let rowHeight = Int(DesignMetrics.bindingHeight) * scale

    static func reflection(_ n: RGB, y: Double, position: Double, rear: Bool) -> RGB {
        let v = 2 * n.z * n - RGB(0, 0, 1)
        // Broad cool ceiling, warm floor, a dark studio flag and two narrow softboxes.
        let a = atan2(v.x, v.z) + 0.24 * position + 0.22 * v.y
        let sky = smooth(0.5 - v.y * 3.7)
        var color = RGB(190, 186, 179) * (1 - sky) + RGB(167, 178, 189) * sky
        color *= 0.67 + 0.33 * smooth((-v.y + 0.53) * 2.6)
        color *= 1 - 0.81 * smooth((a + 0.21) * 6) * smooth((1.32 - a) * 4)
        color *= 1 - 0.79 * bell((a + 1.87) / 0.36)
        color += RGB(135, 137, 140) * bell((a + 0.64) / 0.43)
        color += RGB(125, 133, 148) * bell((a - 1.59) / 0.29)
        color += RGB(80, 81, 84) * bell((v.y + 0.69) / 0.18)
        color += RGB(119, 127, 135) * bell((v.y - 0.82) / 0.14)
        color *= 0.64 + 0.36 * smooth(n.z * 4)
        color *= 0.60 + 0.40 * smooth((16.6 - y) / 3.4)
        if rear { color *= 0.72 + 0.25 * smooth(-y / 20) }
        return simd_clamp(color, RGB(repeating: 10), RGB(repeating: 255))
    }

    static func bake() throws {
        var atlas = Raster(Int(DesignMetrics.paperWidth) * scale, 2 * rowHeight)
        let w = 26 * density, h = rowHeight * samples
        for (index, center) in DesignMetrics.ringCenters.enumerated() {
            let position = Double(index) / 5 - 0.5
            let startX = Int(((center - 13) * CGFloat(scale)).rounded())
            for rear in [false, true] {
                var depth = [Double](repeating: -.infinity, count: w * h)
                var normals = [RGB](repeating: .zero, count: w * h)
                for offset in DesignMetrics.wireOffsets {
                    // Overlap at the crown so the two depth passes never leave a hairline gap.
                    let first = rear ? -1.89 : -0.04
                    let last = rear ? 0.02 : Double.pi
                    for t in stride(from: first, through: last, by: 0.001) {
                        let cx = center - Double(startX) / Double(scale) + offset + 3.52 * sin(t) + 0.46 * (1 + cos(t))
                        let cy = DesignMetrics.bindingTop + DesignMetrics.holeY - 20.55 * (1 + cos(t))
                        let cz = 20.55 * sin(t)
                        let d = Double(density)
                        for y in max(0, Int((cy - radius) * d))...min(h - 1, Int((cy + radius) * d)) {
                            let dy = (Double(y) + 0.5) / d - cy
                            for x in max(0, Int((cx - radius) * d))...min(w - 1, Int((cx + radius) * d)) {
                                let dx = (Double(x) + 0.5) / d - cx
                                let q = radius * radius - dx * dx - dy * dy
                                if q <= 0 { continue }
                                let z = sqrt(q), i = y * w + x
                                if z + cz <= depth[i] { continue }
                                depth[i] = z + cz
                                normals[i] = RGB(dx, dy, z) / radius
                            }
                        }
                    }
                }
                for y in 0..<rowHeight {
                    for x in 0..<(w / samples) {
                        var color = RGB.zero
                        var count = 0.0
                        for sy in 0..<samples {
                            for sx in 0..<samples {
                                let i = (y * samples + sy) * w + x * samples + sx
                                guard depth[i].isFinite else { continue }
                                let height = Double(y) / Double(scale) - DesignMetrics.bindingTop
                                color += reflection(normals[i], y: height, position: position, rear: rear)
                                count += 1
                            }
                        }
                        if count > 0 {
                            atlas.put(startX + x, y + (rear ? rowHeight : 0), color / count, alpha: count / Double(samples * samples))
                        }
                    }
                }
            }
        }
        try atlas.save("ring")
    }
}

// Cotton stock. Build a height field from pulp of several sizes plus tapered, curved
// strands, then rake light across the surface. A fixed seed keeps the fibres still.
private enum Paper {
    static let width = Int(DesignMetrics.paperWidth * 2)
    static let height = Int((DesignMetrics.sheetHeight * 2).rounded())

    static func bake() throws {
        var random = Random()
        var relief = [Double](repeating: 0, count: width * height)
        for size in [1, 2, 4, 8, 16, 32, 64] {
            let columns = width / size + 2
            let grid = (0..<(columns * (height / size + 2))).map { _ in random.next() - 0.5 }
            for y in 0..<height {
                for x in 0..<width {
                    let i = y / size * columns + x / size
                    let u = smooth(Double(x % size) / Double(size))
                    let v = smooth(Double(y % size) / Double(size))
                    let top = grid[i] + (grid[i + 1] - grid[i]) * u
                    let bottom = grid[i + columns] + (grid[i + columns + 1] - grid[i + columns]) * u
                    relief[y * width + x] += top + (bottom - top) * v
                }
            }
        }
        for _ in 0..<27000 {
            let x0 = random.next() * Double(width), y0 = random.next() * Double(height)
            let length = 3 + 21 * pow(random.next(), 3)
            let angle = random.next() * .pi, bend = random.next() - 0.5
            let intensity = 0.35 + 1.25 * random.next()
            var point = SIMD2(x0, y0)
            for step in 0...Int(length) {
                let t = Double(step) / length
                let a = angle + t * bend
                point += SIMD2(cos(a), sin(a) * 0.78)
                let x = Int(point.x), y = Int(point.y)
                if x < 0 || y < 0 || x >= width - 1 || y >= height - 1 { break }
                let fx = point.x - Double(x), fy = point.y - Double(y)
                let amount = sin(t * .pi) * intensity
                let i = y * width + x
                relief[i] += amount * (1 - fx) * (1 - fy)
                relief[i + 1] += amount * fx * (1 - fy)
                relief[i + width] += amount * (1 - fx) * fy
                relief[i + width + 1] += amount * fx * fy
            }
        }

        let stocks: [(String, RGB, Double)] = [
            ("forest", RGB(31, 92, 67), 1.0),
            ("ivory", RGB(246, 243, 234), 0.82),
            ("graphite", RGB(66, 75, 71), 0.94)
        ]
        for (kind, base, strength) in stocks {
            var image = Raster(width, height)
            for y in 0..<height {
                for x in 0..<width {
                    let u = Double(x) / Double(width), v = Double(y) / Double(height)
                    let i = y * width + x
                    let dx = relief[i] - relief[y * width + max(x - 1, 0)]
                    let dy = relief[i] - relief[max(y - 1, 0) * width + x]
                    let texture = 3.6 * dx + 5.6 * dy + 1.65 * relief[i]
                    let sky = 10 * bell((u - 0.19) / 0.76) * bell(v / 0.86) - 6 * v
                    let edge = 3.8 * bell(Double(y) / 8) - 6.0 * bell(Double(height - y) / 26)
                    let light = RGB(1.0, 1.0, 0.91) * (sky + edge)
                    let grain = min(16, max(-16, texture))
                    let value = base + (light + RGB(repeating: grain)) * strength
                    image.put(x, y, value)
                }
            }
            try image.save(kind)
        }
    }
}

@main
private enum RenderMaterials {
    static func main() throws {
        try Steel.bake()
        try Paper.bake()
    }
}
