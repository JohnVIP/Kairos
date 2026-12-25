import CoreGraphics
import Foundation

struct PaperVertex {
    var x: Float
    var y: Float
    var depth: Float
    var u: Float
    var v: Float
    var facing: Float
    var distanceToLip: Float = 0
}

enum PageGeometry {
    static let rows = 112
    static let columns = 24
    static let vertexCount = (rows + 1) * (columns + 1)
    static let shadowCount = (columns + 1) * 2
    static let indices: [UInt16] = {
        var result = [UInt16]()
        for row in 0..<rows {
            for col in 0..<columns {
                let a = UInt16(row * (columns + 1) + col)
                let b = a + UInt16(columns + 1)
                result.append(contentsOf: [a, b, a + 1, a + 1, b, b + 1])
            }
        }
        return result
    }()

    static func smooth01(_ value: CGFloat) -> CGFloat {
        let v = min(1, max(0, value))
        return v * v * (3 - 2 * v)
    }

    static func resistantProgress(displacement: CGFloat, travel: CGFloat) -> CGFloat {
        let u = min(1, max(0, displacement / max(travel, 1)))
        return min(0.92, pow(u, 1.30) * 0.92)
    }

    // Measure distance along the sheet, so the printed face follows the bend without stretching.
    // The two tangents meet a circular arc. Subtracting the hinge position pins every column.
    private static func profile(_ s: CGFloat, radius: CGFloat) -> (y: CGFloat, z: CGFloat, facing: CGFloat) {
        if s <= 0 { return (s, 0, 1) }
        if s >= .pi * radius { return (.pi * radius - s, 2 * radius, -1) }
        let angle = s / radius
        let facing = cos(angle)
        return (radius * sin(angle), radius * (1 - facing), facing)
    }

    static func writeMesh(progress: CGFloat, bias: CGFloat = 0.78,
                          into vertices: UnsafeMutableBufferPointer<PaperVertex>,
                          shadow: UnsafeMutableBufferPointer<PaperVertex>? = nil) {
        let center = DesignMetrics.sceneWidth / 2
        let hinge = DesignMetrics.paperOriginY
        let height = DesignMetrics.sheetHeight
        let wave = sin(.pi * progress)
        for column in 0...columns {
            let u = CGFloat(column) / CGFloat(columns)
            let side = 2 * u - 1
            let offset = 0.064 * side * bias + 0.022 * (side * side - 0.5)
            let p = progress + wave * offset
            let lift = sin(.pi * p)
            let radius = 0.08 + 0.10 * lift
            let start = 1 - (1 + .pi * 0.08) * p + 0.065 * lift * p * p
            let anchor = profile(-start, radius: radius)
            let tip = profile(1 - start, radius: radius)
            let tipY = height * (tip.y - anchor.y - 0.075 * (tip.z - anchor.z))
            let clearance = (23 - 13 * smooth01((p - 0.63) / 0.20)) * (1 - smooth01((p - 0.86) / 0.14))
            let halfWidth = DesignMetrics.paperWidth / 2
            var edge: CGFloat = 0
            for row in 0...rows {
                let v = CGFloat(row) / CGFloat(rows)
                let point = profile(v - start, radius: radius)
                let z = (point.z - anchor.z) * height
                let y = (point.y - anchor.y) * height - 0.075 * z
                edge = max(edge, y)
                // Foreshorten only the part travelling behind the binding, inside the ring clearance.
                let projected = y >= 0 ? y : -clearance * (1 - exp(y / 24))
                let x = center + side * halfWidth * (1 + 0.00019 * z)
                vertices[row * (columns + 1) + column] = PaperVertex(
                    x: Float(x / center - 1), y: Float(1 - 2 * (hinge + projected) / DesignMetrics.sceneHeight),
                    depth: Float(0.95 - z / 400), u: Float(u), v: Float(v), facing: Float(point.facing),
                    distanceToLip: Float(tipY - y))
            }
            // Carry the actual curved silhouette to the shadow pass, in paper coordinates.
            for i in 0...1 {
                let y = i == 0 ? edge : height
                shadow?[column * 2 + i] = PaperVertex(
                    x: Float(side * halfWidth / center), y: Float(1 - 2 * (hinge + y) / DesignMetrics.sceneHeight),
                    depth: 0.99, u: Float(u), v: Float(y / height), facing: Float(y - edge))
            }
        }
    }
}

enum PageMotion {
    static func duration(distance: CGFloat, cancelling: Bool, pending: Int) -> TimeInterval {
        let travel = pow(Double(distance), 0.82)
        if cancelling { return 0.22 + 0.53 * travel }
        let fullTurn = pending == 0 ? 1.32 : (pending == 1 ? 0.89 : 0.66)
        return 0.18 + (fullTurn - 0.18) * travel
    }

    // Keep a burst of trackpad events from skipping the curl in one display refresh.
    static func follow(from: CGFloat, to: CGFloat, elapsed: TimeInterval) -> CGFloat {
        let dt = min(1.0 / 30, max(0, elapsed))
        let step = (to - from) * (1 - exp(-dt / 0.036))
        let limit = 1.85 * dt
        return from + min(limit, max(-limit, step))
    }

    // A short acceleration, steady sweep and soft landing. The velocity contribution
    // dies away smoothly and is bounded so even a hard flick stays monotone.
    static func fraction(time: CGFloat, initialSpeed: CGFloat) -> CGFloat {
        let t = min(1, max(0, time))
        let s = t * (1 - t)
        let ease = t * t * (3 - 2 * t) + 1.6 * s * s * (1 - 2 * t)
        return ease + min(1.6, max(0, initialSpeed)) * s * (1 - t) * (1 - t)
    }
}
