import AppKit

enum PaperKind: String {
    case ivory
    case forest
    case graphite
}

struct PaperTheme {
    var kind: PaperKind
    var paper: NSColor
    var edge: NSColor
    var light: NSColor
    var ink: NSColor
    var muted: NSColor
    var accent: NSColor
    var number: NSColor
    var cardFill: NSColor
    var festive: Bool
    var newYear: Bool
    var festivalLabel: String?

    static func resolve(day: CivilDate, dark: Bool, festivalEnabled: Bool = true) -> PaperTheme {
        if festivalEnabled, day.month == 12, day.day == 25 {
            return PaperTheme(
                kind: .forest,
                paper: NSColor(hex: 0x124332),
                edge: NSColor(hex: 0x0d3128),
                light: NSColor(hex: 0x205b43),
                ink: NSColor(hex: 0xf3f3df),
                muted: NSColor(hex: 0xc2d2b8),
                accent: NSColor(hex: 0xead29a),
                number: NSColor(hex: 0xfffbed),
                cardFill: NSColor(hex: 0x214c3e),
                festive: true,
                newYear: false,
                festivalLabel: "圣诞节"
            )
        }
        if festivalEnabled, day.month == 1, day.day == 1 {
            return PaperTheme(
                kind: .ivory,
                paper: NSColor(hex: 0xf7f7ed),
                edge: NSColor(hex: 0xe1e8df),
                light: NSColor(hex: 0xfffefd),
                ink: NSColor(hex: 0x151f22),
                muted: NSColor(hex: 0x6d7469),
                accent: NSColor(hex: 0x9d7441),
                number: NSColor(hex: 0x152328),
                cardFill: NSColor(hex: 0xe9ebe4),
                festive: false,
                newYear: true,
                festivalLabel: "元旦"
            )
        }
        if dark {
            return PaperTheme(
                kind: .graphite,
                paper: NSColor(hex: 0x313934),
                edge: NSColor(hex: 0x252a26),
                light: NSColor(hex: 0x404941),
                ink: NSColor(hex: 0xedf1e6),
                muted: NSColor(hex: 0xb7c0b4),
                accent: NSColor(hex: 0xb3cb99),
                number: NSColor(hex: 0xf4f6ea),
                cardFill: NSColor(hex: 0x414b42),
                festive: false,
                newYear: false,
                festivalLabel: festivalEnabled && day.month == 12 && day.day == 31 ? "岁末" : nil
            )
        }
        return PaperTheme(
            kind: .ivory,
            paper: NSColor(hex: 0xfaf9f5),
            edge: NSColor(hex: 0xe7e4d9),
            light: NSColor(hex: 0xfffefa),
            ink: NSColor(hex: 0x222b29),
            muted: NSColor(hex: 0x73796e),
            accent: NSColor(hex: 0x4d6c57),
            number: NSColor(hex: 0x17201e),
            cardFill: NSColor(hex: 0xebece7),
            festive: false,
            newYear: false,
            festivalLabel: festivalEnabled && day.month == 12 && day.day == 31 ? "岁末" : nil
        )
    }
}

extension NSColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(
            calibratedRed: CGFloat((hex >> 16) & 0xff) / 255,
            green: CGFloat((hex >> 8) & 0xff) / 255,
            blue: CGFloat(hex & 0xff) / 255,
            alpha: alpha
        )
    }
}
