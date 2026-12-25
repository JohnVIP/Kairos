import CoreGraphics
import Foundation

enum DesignMetrics {
    static let paperWidth: CGFloat = 340
    static let paperHeight: CGFloat = 479.24
    static let sceneWidth: CGFloat = 356
    static let sceneHeight: CGFloat = 520
    static let paperOriginX: CGFloat = 8
    static let paperOriginY: CGFloat = 34
    static let sheetHeight = (paperHeight - 3).rounded()
    static let bindingTop: CGFloat = 32
    static let bindingHeight: CGFloat = 52
    static let wireOffsets: [CGFloat] = [-5.5, 4.5]
    static let holeY: CGFloat = 14.8
    static let paperCorner: CGFloat = 22
    static let ringCenters: [CGFloat] = [47, 96.2, 145.4, 194.6, 243.8, 293.0]
    static let defaultPaperWidth: CGFloat = 340
}
