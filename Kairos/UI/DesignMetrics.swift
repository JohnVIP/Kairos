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

// Interactive hit regions on the paper sheet, in unscaled paper coordinates (340 x 476).
enum PaperRegions {
    static let monthButton = CGRect(x: 18, y: 34, width: 112, height: 32)
    static let playButton = CGRect(x: 131, y: 34, width: 78, height: 32)
    static let todayButton = CGRect(x: 232, y: 46, width: 92, height: 22)
    static let replayButton = CGRect(x: 18, y: 257, width: 304, height: 29)
    static let story = CGRect(x: 0, y: 163, width: DesignMetrics.paperWidth, height: 122)
    static let almanacWeather = CGRect(x: 18, y: 286, width: DesignMetrics.paperWidth - 36, height: 68)
    static let bottomCard = CGRect(x: 18, y: 366, width: DesignMetrics.paperWidth - 36, height: 88)
    static let aiCard = bottomCard

    static let todoListTop: CGFloat = 392
    static let todoRowHeight: CGFloat = 18.5
    static let todoCheckboxSize: CGFloat = 11

    static func todoRowRect(at index: Int) -> CGRect {
        CGRect(
            x: 26,
            y: todoListTop + CGFloat(index) * todoRowHeight,
            width: DesignMetrics.paperWidth - 52,
            height: todoRowHeight
        )
    }

    static func todoCheckboxVisualRect(at index: Int) -> CGRect {
        let row = todoRowRect(at: index)
        return CGRect(
            x: 30,
            y: row.midY - todoCheckboxSize / 2,
            width: todoCheckboxSize,
            height: todoCheckboxSize
        )
    }

    static func todoCheckboxHitRect(at index: Int) -> CGRect {
        let row = todoRowRect(at: index)
        return CGRect(x: 22, y: row.minY, width: 28, height: row.height)
    }
}
