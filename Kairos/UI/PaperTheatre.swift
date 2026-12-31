import AppKit

/// The first day of a week selects its story, including weeks crossing New Year.
struct PaperTheatre: Equatable {
    let month: Int
    let frame: Int
    let title: String
    let caption: String

    init(day: CivilDate, monday: Bool) {
        let first = day.startOfWeek(monday: monday)
        month = first.month
        frame = first.days(until: day)
        let story = Self.stories[month - 1]
        title = story.0
        caption = story.1[frame]
    }

    private static let stories: [(String, [String])] = [
        ("雪人", ["初雪落下", "滚起小雪球", "再添一颗", "戴上红围巾", "太阳出来了", "雪人变小了", "雪水流向春天"]),
        ("春风", ["风吹过山谷", "红鸢离地", "越过树梢", "在云间停一停", "风送一程", "慢慢收线", "落回掌心"]),
        ("纸船", ["山脚下放一只纸船", "顺流去找一盏灯", "风起，船头抬起", "云影在脚下", "过了浅滩", "灯塔亮了", "晚安，纸船靠岸了"]),
        ("花信", ["一颗种子", "绿芽破土", "长出新叶", "花苞初绽", "春风吹开花瓣", "开满枝头", "花落成诗"]),
        ("燕归", ["一只燕子", "掠过山脊", "穿过晨雾", "一声轻唤", "同伴来了", "并肩归去", "飞回故乡"]),
        ("流萤", ["林间微光", "再亮一盏灯", "山风轻轻", "星光落入草间", "抬头看", "微光汇成河", "漫山星火"]),
        ("夏雨", ["一滴雨", "雨落池塘", "水面泛起涟漪", "雨点密了", "风吹散云", "雨声渐小", "雨过天晴"]),
        ("远帆", ["帆起清晨", "海风正好", "驶向深蓝", "浪尖上的白帆", "远处有岛", "迎着夕阳", "归港"]),
        ("秋叶", ["叶尖初黄", "一阵风来", "翻了个身", "风托着它", "向下盘旋", "贴近水面", "随水远去"]),
        ("望月", ["一弯新月", "月上山头", "银光入水", "照亮归途", "云开月明", "只差一点", "月满人间"]),
        ("归雁", ["寒意初起", "南方来信", "结伴出发", "飞过长河", "越过群峰", "排成人字", "山海相逢"]),
        ("雪狐", ["踏出小径", "雪地留痕", "越过雪坡", "停下听风", "看见屋顶", "窗灯亮起", "到家了"]),
    ]

    func draw(_ c: CGContext, theme: PaperTheme, progress: CGFloat? = nil) {
        c.saveGState()
        defer { c.restoreGState() }
        c.translateBy(x: 0, y: PaperRegions.story.minY)
        c.clip(to: CGRect(x: 0, y: 0, width: 340, height: 94))
        c.setLineCap(.round)
        c.setLineJoin(.round)
        let scene = TheatreLandscape(month: month, dark: theme.kind != .ivory, c: c)
        scene.animate(at: min(1, max(0, progress ?? CGFloat(frame) / 6)))
    }
}

/// Ease once across the whole week and dissolve to the selected day during the end holds.
struct StoryTimeline {
    let opacity: CGFloat
    let progress: CGFloat
    let frame: Int

    init?(elapsed: TimeInterval, reduceMotion: Bool) {
        guard elapsed.isFinite, elapsed < (reduceMotion ? 7 : 7.8) else { return nil }
        if reduceMotion {
            opacity = 1
            frame = Int(max(0, elapsed))
            progress = CGFloat(frame) / 6
        } else {
            let mix = max(0, min(1, elapsed / 0.18, (7.8 - elapsed) / 0.32))
            opacity = mix * mix * (3 - 2 * mix)
            let t = min(1, max(0, (elapsed - 0.35) / 6.9))
            let ramp = 0.12
            let edge = min(t, 1 - t)
            let distance = (edge < ramp ? edge * edge / (2 * ramp) : edge - ramp / 2) / (1 - ramp)
            progress = t <= 0.5 ? distance : 1 - distance
            frame = Int((progress * 6).rounded())
        }
    }
}

extension TheatreLandscape {
    fileprivate func smooth(_ value: CGFloat) -> CGFloat {
        let x = min(1, max(0, value))
        return x * x * (3 - 2 * x)
    }

    fileprivate func animate(at t: CGFloat) {
        let travel = 0.62 * t + 0.38 * smooth(t)
        let x = 36 + 215 * travel
        let cycle = t * 2 * CGFloat.pi
        // Leave the centre clear on days when a kite, a flower or a snowman fills the sky.
        let skyX = (1...2).contains(month) || month == 4 ? 195 + 46 * travel : 75 + 149 * travel
        let skyY = (winter ? 35 : 32) - 13 * sin(.pi * t)
        plate(foreground: false)
        if month == 10 {
            glow(skyX, skyY, 34, cream, 0.52)
            oval(skyX, skyY, 14, 14, cream)
            if t < 1 {
                c.saveGState()
                c.addEllipse(in: CGRect(x: skyX - 14, y: skyY - 14, width: 28, height: 28))
                c.clip()
                oval(skyX + 3 + t * 25, skyY - 2, 14, 14, 0x315779)
                c.restoreGState()
            }
        } else if !night {
            let strength: CGFloat = month == 7 ? 0.18 + 0.82 * smooth(t * 5 - 4) : 1
            glow(skyX, skyY, 39, lamp, 0.64 * strength)
            oval(skyX, skyY, 11.5, 11.5, winter ? 0xffbd79 : 0xe77e4a, strength)
        }
        for i in 0..<4 {
            let offset = CGFloat(i)
            oval(
                skyX + 12 + offset * 4 - 42 * t, skyY + 5 + offset * 2.3, 20 + offset * 3, 0.48, cream,
                night ? 0.22 : 0.65)
        }
        plate(foreground: true)
        if water {
            for i in 0..<14 {
                let j = CGFloat(i)
                oval(
                    skyX + sin(j * 5 + cycle) * 5, 64 + j * 2.1, 7 + sin(j * 3 + cycle * 4) * 5, 0.52,
                    night ? cream : lamp, 0.8 - j * 0.04)
            }
        }
        if winter { flurries(t) }
        switch month {
        case 1: snowman(t)
        case 2: kite(t, x)
        case 3, 8: boat(t, x)
        case 4: meadow(t)
        case 5, 11: flight(t, x)
        case 6: fireflies(t)
        case 7: rain(t)
        case 9: leaf(t, x)
        case 10:
            for i in 0..<7 {
                let a = CGFloat(i)
                oval(60 + a * 9, 58 - sin(a) * 1.7, 1, 1, lamp, 0.5 + 0.4 * sin(a + cycle * 2))
            }
        default:
            // Pause for a beat to listen, with the tail and snow still moving.
            let stride = 0.5 * (smooth(t / 0.46) + smooth((t - 0.54) / 0.46))
            fox(t, 36 + 220 * stride, stride)
        }
        if month != 5 && month != 11 && !winter && !night {
            for i in 0..<3 {
                let j = CGFloat(i)
                bird(
                    x: 237 - j * 10 - 120 * travel, y: 22 + j * 4 + 3 * sin(j + cycle), spread: 0.43 - j * 0.07,
                    phase: cycle * 7 + j)
            }
        }
    }

    fileprivate func flurries(_ t: CGFloat) {
        for i in 0..<57 {
            let a = CGFloat(i)
            let y = (a * 31.47 + t * (94 + CGFloat(i % 3) * 42)).truncatingRemainder(dividingBy: 94)
            let r = 0.46 + CGFloat(i % 4) * 0.21
            oval(
                (a * 103.47).truncatingRemainder(dividingBy: 340) + 5 * cos(t * 9 + a), y, r, r, snow, min(0.94, y / 18)
            )
        }
    }

    fileprivate func snowman(_ t: CGFloat) {
        let size = (0.23 + 0.77 * smooth(t * 3)) * (1 - smooth((t - 0.64) / 0.36))
        let x = 151 + 18 * smooth(t * 5)
        let melt = smooth((t - 0.65) / 0.35)
        oval(x, 77, 29, 4, 0x63a9bc, melt * 0.8)
        line(cream, melt, 0.9, p(x - 19, 76), p(x + 8, 76))
        line(accent, melt, 2, p(x + 6, 73), p(x + 14, 74), p(x + 27, 70))
        oval(x, 77, 13 + 12 * size, 3.2, shore, 0.3)
        local(x, 76, scale: size) {
            oval(0, -14, 15, 15, tint)
            oval(0, -14, 14.4, 14.4, 0xfffdf7)
            for y: CGFloat in [-10, -16, -22] { oval(2, y, 1.25, 1.25, shore) }
            local(0, -27, scale: smooth(t * 7 - 1.2)) {
                oval(0, -9, 11, 11, 0xfffdf7)
                for dx: CGFloat in [-3, 5] { oval(dx, -10, 1.3, 1.3, 0x213d46) }
                shape(accent, 1, p(1, -8), p(11, -6), p(1, -5))
                line(shore, 1, 4, p(-12, -18), p(12, -18))
                shape(shore, 1, p(-7, -18), p(-7, -27), p(7, -27), p(7, -18))
                let a = smooth(t * 8 - 3)
                line(accent, a, 4, p(-9, -1), p(3, 1), p(10, -1), p(21, 3 + 3 * sin(t * 24)))
            }
        }
    }

    fileprivate func kite(_ t: CGFloat, _ x: CGFloat) {
        let y = 55 - 35 * sin(t * .pi)
        c.move(to: p(155, 81))
        c.addQuadCurve(to: p(x, y), control: p(145 + t * 70, 60))
        c.setStrokeColor(color(shore, 0.85))
        c.setLineWidth(0.75)
        c.strokePath()
        local(x, y, angle: 0.28 * sin(16 * t)) {
            shape(accent, 1, p(0, -12), p(12, -2), p(0, 15), p(-12, -2))
            shape(lamp, 1, p(0, -12), p(12, -2), p(0, 15))
            line(cream, 0.9, 0.7, p(-12, -2), p(12, -2))
            for i in 0..<3 {
                let dx = 3 * sin(t * 30 + CGFloat(i))
                let dy = CGFloat(17 + i * 5)
                shape(accent, 1, p(dx - 3, dy - 2), p(dx + 3, dy + 2), p(dx + 3, dy - 2), p(dx - 3, dy + 2))
            }
        }
    }

    fileprivate func boat(_ t: CGFloat, _ x: CGFloat) {
        let light = smooth(t * 6 - 4)
        if light > 0 {
            glow(293, 28, 23, lamp, light * 0.9)
            shape(lamp, light * 0.38, p(293, 28), p(213, 37), p(215, 56))
        }
        oval(293, 28, 1.9, 2.8, lamp, 0.5 + light * 0.5)
        let y = 78 - 4 * travelTowardHarbour(t) + 1.35 * sin(t * 27)
        for i in 0...6 {
            let j = CGFloat(i)
            oval(x - 14 - 6 * j, y + 2 + sin(t * 23 + j) * 1.9, 10 - j, 0.55, cream, 0.8 - j * 0.12)
            oval(x + cos(j * 8 + t * 15) * 3, y + 2 + j * 1.65, 17 - 2 * j, 0.74, 0xb43a1c, 0.46 - j * 0.06)
        }
        local(x, y, angle: 0.075 * sin(t * 23) - 0.045) {
            if month == 8 {
                line(shore, 1, 1, p(0, -4), p(0, -43))
                shape(0xfffdf2, 1, p(-16, -10), p(-2, -39), p(-2, -10))
                shape(accent, 1, p(2, -34), p(15, -10), p(2, -10))
                shape(accent, 1, p(0, -43), p(-10, -40), p(0, -38))
                shape(0x173c49, 1, p(-21, -8), p(22, -8), p(13, 0), p(-12, 0))
                line(cream, 1, 1, p(-21, -8), p(22, -8))
            } else {
                shape(0xffc055, 1, p(-17, -10), p(-1, -26), p(17, -10))
                shape(0xfff9e4, 1, p(-1, -26), p(17, -10), p(-1, -5))
                shape(0xd04120, 1, p(-24, -15), p(0, -8), p(25, -15), p(10, 0), p(-10, 0))
                shape(0xf47738, 1, p(-24, -15), p(10, 0), p(-10, 0))
                shape(0x8a281a, 0.72, p(-1, -8), p(25, -15), p(10, 0))
                line(cream, 0.82, 0.8, p(-24, -15), p(0, -8), p(25, -15))
            }
        }
        oval(x, y + 0.4, 21, 0.75, cream, 0.9)
    }

    fileprivate func travelTowardHarbour(_ t: CGFloat) -> CGFloat { smooth((t - 0.60) / 0.40) }

    fileprivate func meadow(_ t: CGFloat) {
        for i in -2...2 {
            let f = CGFloat(i)
            let age = smooth((t - abs(f) * 0.08) * 2.1)
            let x = 170 + f * 31
            let y = 77 - (52 - abs(f) * 11) * age
            let dx = sin(10 * t + f) * 5
            line(shore, 1, 1.8, p(x, 78), p(x + dx, y))
            let growth = smooth(t * 5 - 1)
            shape(shore, growth, p(x, 63), p(x - 16, 52), p(x - 7, 53), p(x, 59))
            shape(tint, growth, p(x, 59), p(x + 18, 45), p(x + 6, 49))
            let size = 0.16 + smooth(3 * t - 1 - abs(f) * 0.33)
            local(x + dx, y, angle: dx * 0.04, scale: size) {
                for j in 0...7 {
                    let a = CGFloat(j) * .pi / 4
                    let fall = i == 0 && j > 3 ? smooth(6 * t - 5) * CGFloat(j) : 0
                    local(sin(a) * 8 - fall * 5, cos(a) * 8 + fall * 4, angle: -a) {
                        oval(0, 0, 3.6, 6, i == 0 ? 0xe66c52 : 0xfff9e6)
                    }
                }
                oval(0, 0, 4, 4, lamp)
            }
        }
    }

    fileprivate func bird(x: CGFloat, y: CGFloat, spread: CGFloat, phase: CGFloat) {
        let high = 6 * sin(phase) + 2
        local(x, y, angle: cos(phase) * 0.15, scale: spread) {
            shape(
                0x183b47, 1, p(-13, -high), p(-6, -high * 0.82 - 2), p(0, 0), p(6, -high * 0.86 - 2), p(13, -high),
                p(5, -high * 0.56 + 1), p(1, 3), p(-4, 6), p(-2, 2), p(-6, -high * 0.51 + 1))
            oval(1, 1, 3.5, 1.4, 0x183b47)
        }
    }

    fileprivate func flight(_ t: CGFloat, _ x: CGFloat) {
        for i in 0..<(month == 5 ? 2 : 7) {
            let j = CGFloat(i)
            let arrive = i == 0 ? 1 : smooth(t * 6 - (month == 5 ? 3 : j - 1))
            let dx = x - j * (month == 5 ? 29 : 16)
            let y = 29 + 6 * sin(t * 7 + j * 0.6) + (month == 5 ? j * 11 : abs(j - 3) * 4)
            bird(x: dx, y: y, spread: (month == 5 ? 1 : 0.64) * arrive, phase: 38 * t + j)
        }
    }

    fileprivate func fireflies(_ t: CGFloat) {
        for i in 0..<40 {
            let j = CGFloat(i)
            let x = 23 + (j * 113).truncatingRemainder(dividingBy: 289) + 12 * sin(t * 8 + j)
            let y = 23 + 52 * abs(sin(3 * j + t * 2.3))
            let strength = smooth(1 + t * 39 - j) * (0.76 + 0.24 * sin(t * 22 + j))
            glow(x, y, 9, lamp, 0.96 * strength)
            oval(x, y, 1.35, 1.35, 0xfff9aa, strength)
        }
    }

    fileprivate func rain(_ t: CGFloat) {
        for i in 0...55 {
            let a = CGFloat(i)
            let amount = smooth(1 + 56 * pow(sin(t * .pi), 2) - a) * (1 - smooth(t * 8 - 7))
            let x = (155 + a * 127.1).truncatingRemainder(dividingBy: 340)
            let phase = (0.38 + t * 17 + a * 0.61).truncatingRemainder(dividingBy: 1)
            let y = phase * (103 + sin(a) * 14)
            if phase < 0.7 {
                line(dark ? cream : shore, amount * 0.66, 0.8, p(x + 4, y - 10), p(x, y))
            } else {
                let r = (phase - 0.7) * 28
                c.setStrokeColor(color(snow, amount * (1 - r / 9)))
                c.setLineWidth(0.9)
                c.strokeEllipse(in: CGRect(x: x - r, y: 69 + sin(a) * 9, width: r * 2, height: r * 0.6))
            }
        }
    }

    fileprivate func leaf(_ t: CGFloat, _ x: CGFloat) {
        let dx = x + 15 * sin(t * 19)
        let y = 16 + 59 * smooth(t * 1.2)
        oval(dx, 80, 12, 1.6, accent, t * 0.45)
        local(dx, y, angle: 0.52 * sin(t * 22) + t * CGFloat.pi) {
            shape(accent, 1, p(-16, 0), p(-8, -6), p(4, -7), p(16, 0), p(5, 7), p(-6, 6))
            shape(0xffad42, 1, p(-16, 0), p(-8, -6), p(4, -7), p(16, 0))
            line(shore, 0.8, 0.8, p(-19, 0), p(15, 0))
            for i in -1...1 {
                let u = CGFloat(i * 6)
                line(cream, 0.75, 0.7, p(u - 4, 0), p(u, 5))
            }
        }
    }

    fileprivate func fox(_ t: CGFloat, _ x: CGFloat, _ stride: CGFloat) {
        let lit = smooth(t * 6 - 4)
        glow(284, 54, 21, lamp, lit * 0.94)
        for dx: CGFloat in [282, 286] { line(lamp, 0.5 + 0.5 * lit, 3, p(dx, 51), p(dx, 57)) }
        for i in 0...5 {
            let age = (t * 3 + CGFloat(i) / 6).truncatingRemainder(dividingBy: 1)
            oval(300 - 14 * age, 33 - 24 * age, 2 + 3 * age, 2 + 3 * age, snow, 0.6 * (1 - age))
        }
        let run = stride * CGFloat.pi * 16
        for i in 0..<25 {
            let a = CGFloat(21 + i * 9)
            if a + 6 < x { oval(a, 78 + CGFloat(i % 2) * 2, 1.6, 0.82, shore, 0.46) }
        }
        oval(x, 78, 22, 2, shore, 0.26)
        local(x, 73 - abs(sin(run)) * 3) {
            let fur: Ink = 0xdd5923
            for sign: CGFloat in [-1, 1] {
                let offset = 4 * cos(run) * sign
                line(0x683e33, 1, 2.7, p(-7 * sign, -4), p(-8 * sign + offset, 3 + offset * 0.4))
            }
            local(-8, -5, angle: 0.25 * sin(run) + 0.12 * sin(t * 21)) {
                shape(fur, 1, p(0, 0), p(-11, 1), p(-20, -4), p(-25, -14), p(-10, -10), p(3, -5))
                shape(snow, 1, p(-25, -14), p(-16, -12), p(-16, -8), p(-20, -5))
            }
            oval(0, -6, 13, 6.8, fur)
            shape(fur, 1, p(4, -4), p(6, -22), p(12, -17), p(18, -22), p(20, -14), p(25, -10), p(12, -3))
            shape(snow, 1, p(9, -9), p(16, -11), p(24, -10), p(12, -3))
            oval(16, -13, 1.35, 1.4, 0x193438)
            oval(24, -10, 1.6, 1.45, 0x193438)
        }
    }
}

// MARK: - Chinese Festival Page-Turn Celebrations

enum FestivalAnimationKind: Equatable {
    case fireworks       // 元旦、国庆节
    case springFestival  // 除夕、春节
    case lanterns        // 元宵节
    case qingmingRain    // 清明节
    case dragonBoat      // 端午节
    case qixiStars       // 七夕节
    case midAutumn       // 中秋节
    case doubleNinth     // 重阳节
    case snowfall        // 冬至、腊八、圣诞

    static func resolve(for day: CivilDate) -> FestivalAnimationKind? {
        let lunar = LunarCalendar.lunarDate(for: day)
        if let festival = lunar.festival {
            switch festival {
            case "除夕", "春节": return .springFestival
            case "元宵": return .lanterns
            case "端午": return .dragonBoat
            case "七夕": return .qixiStars
            case "中秋": return .midAutumn
            case "重阳": return .doubleNinth
            case "腊八": return .snowfall
            default: break
            }
        }
        if let term = lunar.solarTerm {
            switch term {
            case "清明": return .qingmingRain
            case "冬至": return .snowfall
            default: break
            }
        }
        if day.month == 1 && day.day == 1 { return .fireworks }
        if day.month == 10 && day.day == 1 { return .fireworks }
        if day.month == 12 && day.day == 25 { return .snowfall }
        return nil
    }

    var duration: TimeInterval {
        switch self {
        case .fireworks, .springFestival: return 3.6
        case .lanterns, .midAutumn, .qixiStars: return 3.5
        case .qingmingRain, .dragonBoat, .doubleNinth, .snowfall: return 3.3
        }
    }
}

/// Non-intrusive, paper-clipped festival celebration overlay that self-terminates cleanly (0% CPU at rest).
final class FestivalCelebrationView: NSView {
    private(set) var activeKind: FestivalAnimationKind?
    private var activeTheme: PaperTheme?
    private var startTime: CFTimeInterval = 0
    private var elapsed: TimeInterval = 0
    private var timer: Timer?

    var isPlaying: Bool { activeKind != nil && timer != nil }

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        isHidden = true
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func play(kind: FestivalAnimationKind, theme: PaperTheme) {
        stop()
        activeKind = kind
        activeTheme = theme
        startTime = CACurrentMediaTime()
        elapsed = 0
        isHidden = false
        needsDisplay = true

        let t = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            self?.tick()
        }
        timer = t
        RunLoop.main.add(t, forMode: .common)
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        activeKind = nil
        activeTheme = nil
        elapsed = 0
        if !isHidden {
            isHidden = true
            needsDisplay = true
        }
    }

    /// Renders a specific timestamp synchronously (useful for deterministic previews and tests).
    func setPreviewFrame(kind: FestivalAnimationKind, theme: PaperTheme, elapsed: TimeInterval) {
        timer?.invalidate()
        timer = nil
        activeKind = kind
        activeTheme = theme
        self.elapsed = elapsed
        isHidden = false
        needsDisplay = true
    }

    private func tick() {
        guard let kind = activeKind else { stop(); return }
        elapsed = CACurrentMediaTime() - startTime
        if elapsed >= kind.duration {
            stop()
            return
        }
        needsDisplay = true
    }

    private var paperRect: CGRect {
        let sx = bounds.width / DesignMetrics.sceneWidth
        let sy = bounds.height / DesignMetrics.sceneHeight
        return CGRect(
            x: DesignMetrics.paperOriginX * sx,
            y: DesignMetrics.paperOriginY * sy,
            width: DesignMetrics.paperWidth * sx,
            height: DesignMetrics.paperHeight * sy
        )
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let kind = activeKind, let theme = activeTheme,
              let ctx = NSGraphicsContext.current?.cgContext else { return }
        let paper = paperRect
        guard paper.width > 1, paper.height > 1 else { return }

        let total = kind.duration
        let fadeIn = smoothstep(CGFloat(elapsed / 0.22))
        let fadeOut = smoothstep(CGFloat((total - elapsed) / 0.75))
        let masterAlpha = fadeIn * fadeOut
        guard masterAlpha > 0.002 else { return }

        let scale = paper.width / DesignMetrics.paperWidth
        ctx.saveGState()
        let clipPath = CGPath(
            roundedRect: paper,
            cornerWidth: DesignMetrics.paperCorner * scale,
            cornerHeight: DesignMetrics.paperCorner * scale,
            transform: nil
        )
        ctx.addPath(clipPath)
        ctx.clip()

        ctx.translateBy(x: paper.minX, y: paper.minY)
        ctx.scaleBy(x: scale, y: paper.height / DesignMetrics.paperHeight)
        ctx.setLineCap(.round)
        ctx.setLineJoin(.round)

        let dark = theme.kind != .ivory
        let t = CGFloat(elapsed)
        switch kind {
        case .fireworks:
            drawFireworks(ctx, t: t, alpha: masterAlpha, dark: dark)
        case .springFestival:
            drawSpringFestival(ctx, t: t, alpha: masterAlpha, dark: dark)
        case .lanterns:
            drawLanterns(ctx, t: t, alpha: masterAlpha, dark: dark)
        case .qingmingRain:
            drawQingmingRain(ctx, t: t, alpha: masterAlpha, dark: dark)
        case .dragonBoat:
            drawDragonBoat(ctx, t: t, alpha: masterAlpha, dark: dark)
        case .qixiStars:
            drawQixiStars(ctx, t: t, alpha: masterAlpha, dark: dark)
        case .midAutumn:
            drawMidAutumn(ctx, t: t, alpha: masterAlpha, dark: dark)
        case .doubleNinth:
            drawDoubleNinth(ctx, t: t, alpha: masterAlpha, dark: dark)
        case .snowfall:
            drawSnowfall(ctx, t: t, alpha: masterAlpha, dark: dark)
        }
        ctx.restoreGState()
    }

    // MARK: - Math & Color Helpers

    private func smoothstep(_ value: CGFloat) -> CGFloat {
        let x = min(1, max(0, value))
        return x * x * (3 - 2 * x)
    }

    private func hash(_ n: Int) -> CGFloat {
        let s = sin(Double(n) * 127.1 + 311.7) * 43758.5453123
        return CGFloat(s - floor(s))
    }

    private func rgb(_ hex: UInt32, _ alpha: CGFloat) -> CGColor {
        let r = CGFloat((hex >> 16) & 0xFF) / 255
        let g = CGFloat((hex >> 8) & 0xFF) / 255
        let b = CGFloat(hex & 0xFF) / 255
        return CGColor(srgbRed: r, green: g, blue: b, alpha: max(0, min(1, alpha)))
    }

    private func drawRadialGlow(_ ctx: CGContext, center: CGPoint, radius: CGFloat, hex: UInt32, alpha: CGFloat) {
        guard alpha > 0.005, radius > 0.5 else { return }
        let colors = [rgb(hex, alpha), rgb(hex, 0)] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 1]) else { return }
        ctx.drawRadialGradient(gradient, startCenter: center, startRadius: 0, endCenter: center, endRadius: radius, options: [])
    }

    // MARK: - 1. Fireworks (元旦 / 国庆)

    private struct FireworkBurst {
        let cx: CGFloat
        let cy: CGFloat
        let launchX: CGFloat
        let start: CGFloat
        let radius: CGFloat
        let rays: Int
        let seed: Int
        let primaryLight: UInt32
        let secondaryLight: UInt32
        let primaryDark: UInt32
        let secondaryDark: UInt32
    }

    private func drawFireworkBurst(_ ctx: CGContext, burst: FireworkBurst, t: CGFloat, alpha: CGFloat, dark: Bool) {
        let primary = dark ? burst.primaryDark : burst.primaryLight
        let secondary = dark ? burst.secondaryDark : burst.secondaryLight
        let riseDuration: CGFloat = 0.28
        let burstStart = burst.start + riseDuration

        // Hairline rising ascent trail before bloom.
        if t >= burst.start && t < burstStart {
            let p = (t - burst.start) / riseDuration
            let eased = 1 - pow(1 - p, 2.2)
            let startY = burst.cy + 88
            let headX = burst.launchX + (burst.cx - burst.launchX) * eased
            let headY = startY + (burst.cy - startY) * eased
            let tailP = max(0, eased - 0.34)
            let tailX = burst.launchX + (burst.cx - burst.launchX) * tailP
            let tailY = startY + (burst.cy - startY) * tailP

            ctx.setStrokeColor(rgb(primary, alpha * (0.45 * (1 - 0.25 * p))))
            ctx.setLineWidth(1.3)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: tailX, y: tailY))
            ctx.addLine(to: CGPoint(x: headX, y: headY))
            ctx.strokePath()
            drawRadialGlow(ctx, center: CGPoint(x: headX, y: headY), radius: 7, hex: primary, alpha: alpha * 0.45)
            return
        }

        let dt = t - burstStart
        let life: CGFloat = 1.95
        guard dt >= 0, dt < life else { return }

        let u = dt / life
        // Soft central flash at burst ignition.
        if dt < 0.38 {
            let flash = sin((dt / 0.38) * .pi)
            drawRadialGlow(ctx, center: CGPoint(x: burst.cx, y: burst.cy),
                           radius: burst.radius * (0.55 + 0.35 * flash),
                           hex: primary, alpha: alpha * (dark ? 0.32 : 0.20) * flash)
        }

        // Exponential drag + gentle willow gravity.
        let drag: CGFloat = 2.65
        let expand = (1 - exp(-drag * dt)) / (1 - exp(-drag * life))
        let tailDt = max(0, dt - 0.14)
        let tailExpand = (1 - exp(-drag * tailDt)) / (1 - exp(-drag * life))
        let gravity: CGFloat = 26
        let sparkFade = pow(1 - u, 1.35) * smoothstep(dt / 0.08)

        for i in 0..<burst.rays {
            let baseAngle = (CGFloat(i) / CGFloat(burst.rays)) * 2 * .pi
            let jitterA = (hash(burst.seed + i * 7) - 0.5) * 0.16
            let angle = baseAngle + jitterA
            let speedScale = 0.68 + 0.42 * hash(burst.seed + i * 13 + 3)
            let dist = burst.radius * speedScale * expand
            let tailDist = burst.radius * speedScale * tailExpand

            let x = burst.cx + cos(angle) * dist
            let y = burst.cy + sin(angle) * dist + gravity * dt * dt * 0.52
            let tx = burst.cx + cos(angle) * tailDist
            let ty = burst.cy + sin(angle) * tailDist + gravity * tailDt * tailDt * 0.52

            let useSecondary = (i % 3 == 0)
            let hex = useSecondary ? secondary : primary
            let twinkle = u > 0.55 ? (0.55 + 0.45 * sin(t * 28 + CGFloat(i) * 2.1)) : 1.0
            let rayAlpha = alpha * sparkFade * twinkle * (dark ? 0.88 : 0.72)

            ctx.setStrokeColor(rgb(hex, rayAlpha * 0.72))
            ctx.setLineWidth(1.0 + 0.55 * (1 - u))
            ctx.beginPath()
            ctx.move(to: CGPoint(x: tx, y: ty))
            ctx.addLine(to: CGPoint(x: x, y: y))
            ctx.strokePath()

            let tipR: CGFloat = (1.15 + 0.55 * (1 - u))
            ctx.setFillColor(rgb(dark ? 0xFFF7E2 : hex, rayAlpha))
            ctx.fillEllipse(in: CGRect(x: x - tipR, y: y - tipR, width: tipR * 2, height: tipR * 2))
        }

        // Inner delicate pistil ring.
        let innerCount = 12
        for i in 0..<innerCount {
            let angle = (CGFloat(i) / CGFloat(innerCount)) * 2 * .pi + 0.15
            let dist = burst.radius * 0.42 * expand
            let x = burst.cx + cos(angle) * dist
            let y = burst.cy + sin(angle) * dist + gravity * dt * dt * 0.35
            let r: CGFloat = 0.95 * (1 - 0.4 * u)
            ctx.setFillColor(rgb(secondary, alpha * sparkFade * (dark ? 0.82 : 0.62)))
            ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
        }
    }

    private func drawFireworks(_ ctx: CGContext, t: CGFloat, alpha: CGFloat, dark: Bool) {
        let bursts: [FireworkBurst] = [
            FireworkBurst(cx: 76, cy: 96, launchX: 90, start: 0.05, radius: 52, rays: 26, seed: 11,
                          primaryLight: 0xC4452B, secondaryLight: 0xC69232,
                          primaryDark: 0xF2B857, secondaryDark: 0xF0755A),
            FireworkBurst(cx: 266, cy: 114, launchX: 252, start: 0.52, radius: 48, rays: 24, seed: 53,
                          primaryLight: 0xBA882D, secondaryLight: 0xD2653E,
                          primaryDark: 0xF8DDA1, secondaryDark: 0xE68A5C),
            FireworkBurst(cx: 170, cy: 76, launchX: 170, start: 1.05, radius: 58, rays: 30, seed: 97,
                          primaryLight: 0xBD3E27, secondaryLight: 0xC9983A,
                          primaryDark: 0xF6C768, secondaryDark: 0xF5896B),
        ]
        for burst in bursts {
            drawFireworkBurst(ctx, burst: burst, t: t, alpha: alpha, dark: dark)
        }
    }

    // MARK: - 2. Spring Festival (除夕 / 春节)

    private func drawSpringFestival(_ ctx: CGContext, t: CGFloat, alpha: CGFloat, dark: Bool) {
        // Two warm vermilion-gold fireworks in upper sky.
        let bursts: [FireworkBurst] = [
            FireworkBurst(cx: 96, cy: 94, launchX: 108, start: 0.12, radius: 48, rays: 24, seed: 201,
                          primaryLight: 0xC53B24, secondaryLight: 0xCC952E,
                          primaryDark: 0xF5C25C, secondaryDark: 0xEE6648),
            FireworkBurst(cx: 246, cy: 104, launchX: 234, start: 0.72, radius: 52, rays: 26, seed: 241,
                          primaryLight: 0xC8912B, secondaryLight: 0xBF3722,
                          primaryDark: 0xF8D98A, secondaryDark: 0xF27052),
        ]
        for burst in bursts {
            drawFireworkBurst(ctx, burst: burst, t: t, alpha: alpha, dark: dark)
        }

        // Two delicate silk lanterns gently swaying at the upper left & right margins.
        let drop = smoothstep(t / 0.45)
        let lanterns: [(CGFloat, CGFloat, CGFloat)] = [(36, 42, 0.0), (304, 48, 1.3)]
        for (lx, cordLen, phase) in lanterns {
            let sway = sin(t * 2.4 + phase) * 0.10
            let yTop: CGFloat = 10
            let curCord = cordLen * drop
            ctx.saveGState()
            ctx.translateBy(x: lx, y: yTop)
            ctx.rotate(by: sway)

            ctx.setStrokeColor(rgb(dark ? 0xEBC06B : 0xA87628, alpha * 0.7))
            ctx.setLineWidth(1.0)
            ctx.beginPath()
            ctx.move(to: .zero)
            ctx.addLine(to: CGPoint(x: 0, y: curCord))
            ctx.strokePath()

            let cy = curCord + 12
            drawRadialGlow(ctx, center: CGPoint(x: 0, y: cy), radius: 24, hex: 0xF4B44E, alpha: alpha * (dark ? 0.34 : 0.22))

            // Silk lantern body
            let body = CGRect(x: -10.5, y: curCord + 2, width: 21, height: 20)
            ctx.setFillColor(rgb(dark ? 0xD9472B : 0xC53B24, alpha * 0.88))
            ctx.fillEllipse(in: body)
            // Gold ribs
            ctx.setStrokeColor(rgb(0xF3CA73, alpha * 0.55))
            ctx.setLineWidth(0.7)
            ctx.strokeEllipse(in: body.insetBy(dx: 4, dy: 0.5))
            // Top & bottom gold caps
            ctx.setFillColor(rgb(0xD9A441, alpha * 0.92))
            ctx.fill(CGRect(x: -4.5, y: curCord + 0.5, width: 9, height: 2.5))
            ctx.fill(CGRect(x: -4, y: curCord + 21, width: 8, height: 2.2))
            // Tassel
            ctx.setStrokeColor(rgb(dark ? 0xF2B954 : 0xC9472C, alpha * 0.8))
            ctx.setLineWidth(1.1)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: 0, y: curCord + 23.2))
            ctx.addLine(to: CGPoint(x: sin(t * 3.8 + phase) * 2.5, y: curCord + 34))
            ctx.strokePath()
            ctx.restoreGState()
        }

        // Drifting fine gold-leaf specks.
        for i in 0..<20 {
            let x0 = 24 + hash(310 + i * 5) * 292
            let y0 = 26 + hash(310 + i * 9) * 140
            let driftY = t * (16 + hash(310 + i * 11) * 18)
            let x = x0 + sin(t * 2.2 + CGFloat(i)) * 9
            let y = y0 + driftY
            let shimmer = 0.45 + 0.55 * sin(t * 7 + CGFloat(i) * 1.9)
            let size: CGFloat = 1.6 + hash(310 + i * 3) * 1.6
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: t * 1.6 + CGFloat(i))
            ctx.setFillColor(rgb(dark ? 0xF7D37A : 0xC7922E, alpha * shimmer * 0.65))
            ctx.fill(CGRect(x: -size * 0.5, y: -size * 0.3, width: size, height: size * 0.6))
            ctx.restoreGState()
        }
    }

    // MARK: - 3. Lantern Festival (元宵)

    private func drawLanterns(_ ctx: CGContext, t: CGFloat, alpha: CGFloat, dark: Bool) {
        let specs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (62, 240, 0.85, 0.0),
            (132, 265, 1.02, 0.9),
            (218, 250, 0.92, 1.8),
            (278, 232, 0.78, 2.6),
            (176, 290, 0.72, 3.4),
        ]
        for (idx, spec) in specs.enumerated() {
            let (baseX, startY, scale, phase) = spec
            let y = startY - t * (48 + CGFloat(idx % 3) * 10)
            let x = baseX + sin(t * 1.5 + phase) * 11
            let sway = cos(t * 1.5 + phase) * 0.07

            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: sway)
            ctx.scaleBy(x: scale, y: scale)

            drawRadialGlow(ctx, center: CGPoint(x: 0, y: 2), radius: 28,
                           hex: 0xF5B959, alpha: alpha * (dark ? 0.36 : 0.24))

            // Kongming sky lantern silhouette (tapered dome)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -9, y: -12))
            path.addQuadCurve(to: CGPoint(x: 9, y: -12), control: CGPoint(x: 0, y: -19))
            path.addLine(to: CGPoint(x: 6.5, y: 10))
            path.addLine(to: CGPoint(x: -6.5, y: 10))
            path.closeSubpath()

            ctx.addPath(path)
            ctx.setFillColor(rgb(dark ? 0xF2A649 : 0xD97D2E, alpha * (dark ? 0.74 : 0.58)))
            ctx.fillPath()

            // Inner warm candlelight
            drawRadialGlow(ctx, center: CGPoint(x: 0, y: 7), radius: 9,
                           hex: 0xFFF2C2, alpha: alpha * (dark ? 0.85 : 0.72))
            ctx.setFillColor(rgb(0xFFF6D6, alpha * 0.9))
            ctx.fillEllipse(in: CGRect(x: -1.8, y: 6.5, width: 3.6, height: 3.6))
            ctx.restoreGState()
        }
    }

    // MARK: - 4. Qingming Spring Rain & Willow (清明)

    private func drawQingmingRain(_ ctx: CGContext, t: CGFloat, alpha: CGFloat, dark: Bool) {
        let rainHex: UInt32 = dark ? 0xB8D4CE : 0x5B857B
        for i in 0..<28 {
            let phase = (t * (0.95 + hash(400 + i) * 0.45) + hash(450 + i)).truncatingRemainder(dividingBy: 1)
            let x = 18 + hash(500 + i) * 304 - phase * 26
            let y = 16 + phase * 240
            let len: CGFloat = 14 + hash(550 + i) * 12
            let lineAlpha = alpha * sin(phase * .pi) * (dark ? 0.34 : 0.28)
            ctx.setStrokeColor(rgb(rainHex, lineAlpha))
            ctx.setLineWidth(0.85)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x + 3.2, y: y - len))
            ctx.addLine(to: CGPoint(x: x, y: y))
            ctx.strokePath()
        }

        // Delicate pale willow leaves & spring petals drifting
        for i in 0..<9 {
            let x0 = 26 + hash(600 + i * 7) * 288
            let y = 18 + t * (28 + hash(600 + i * 11) * 22) + hash(600 + i * 3) * 80
            let x = x0 + sin(t * 2.1 + CGFloat(i)) * 16 - t * 8
            let angle = 0.45 + 0.35 * sin(t * 2.8 + CGFloat(i))
            let isPetal = (i % 3 == 0)
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: angle)
            if isPetal {
                ctx.setFillColor(rgb(dark ? 0xF5E6E4 : 0xDFABA5, alpha * 0.68))
                ctx.fillEllipse(in: CGRect(x: -3.2, y: -1.9, width: 6.4, height: 3.8))
            } else {
                let path = CGMutablePath()
                path.move(to: CGPoint(x: -7, y: 0))
                path.addQuadCurve(to: CGPoint(x: 7, y: 0), control: CGPoint(x: 0, y: -3.4))
                path.addQuadCurve(to: CGPoint(x: -7, y: 0), control: CGPoint(x: 0, y: 3.4))
                ctx.addPath(path)
                ctx.setFillColor(rgb(dark ? 0x8EC3A7 : 0x5E8F75, alpha * 0.62))
                ctx.fillPath()
            }
            ctx.restoreGState()
        }
    }

    // MARK: - 5. Dragon Boat (端午)

    private func drawDragonBoat(_ ctx: CGContext, t: CGFloat, alpha: CGFloat, dark: Bool) {
        // Subtle expanding ink-water ripples
        let ripples: [(CGFloat, CGFloat, CGFloat)] = [(82, 138, 0.1), (254, 152, 0.65), (170, 108, 1.25)]
        let rippleHex: UInt32 = dark ? 0x93C9B6 : 0x3F7A67
        for (rx, ry, start) in ripples {
            let dt = t - start
            guard dt > 0, dt < 1.9 else { continue }
            let u = dt / 1.9
            let rad = 8 + u * 44
            let a = alpha * (1 - u) * (1 - u) * (dark ? 0.36 : 0.28)
            ctx.setStrokeColor(rgb(rippleHex, a))
            ctx.setLineWidth(1.0)
            ctx.strokeEllipse(in: CGRect(x: rx - rad, y: ry - rad * 0.34, width: rad * 2, height: rad * 0.68))
        }

        // Gliding fresh bamboo / mugwort leaves
        for i in 0..<10 {
            let x = 22 + hash(700 + i * 5) * 296 + sin(t * 2.0 + CGFloat(i)) * 18
            let y = 16 + t * (32 + hash(700 + i * 11) * 18) + hash(700 + i * 3) * 90
            let angle = -0.3 + 0.55 * sin(t * 2.6 + CGFloat(i) * 1.4)
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: angle)
            let path = CGMutablePath()
            path.move(to: CGPoint(x: -10, y: 0))
            path.addQuadCurve(to: CGPoint(x: 10, y: 0), control: CGPoint(x: 0, y: -4.2))
            path.addQuadCurve(to: CGPoint(x: -10, y: 0), control: CGPoint(x: 0, y: 4.2))
            ctx.addPath(path)
            ctx.setFillColor(rgb(dark ? 0x7EC29E : 0x3C7A5C, alpha * (dark ? 0.68 : 0.58)))
            ctx.fillPath()
            ctx.restoreGState()
        }
    }

    // MARK: - 6. Qixi Starlight (七夕)

    private func drawQixiStars(_ ctx: CGContext, t: CGFloat, alpha: CGFloat, dark: Bool) {
        let starHex: UInt32 = dark ? 0xF7DF9C : 0xB8893A
        let silverHex: UInt32 = dark ? 0xDCE8FF : 0x7C8DB3
        for i in 0..<24 {
            let x = 24 + hash(800 + i * 7) * 292
            let y = 24 + hash(800 + i * 13) * 155
            let twinkle = 0.25 + 0.75 * pow(0.5 + 0.5 * sin(t * (3.2 + hash(800 + i) * 3) + CGFloat(i) * 1.7), 2)
            let r: CGFloat = 2.0 + hash(800 + i * 5) * 2.2
            let hex = (i % 3 == 0) ? silverHex : starHex
            let a = alpha * twinkle * (dark ? 0.85 : 0.68)

            ctx.setStrokeColor(rgb(hex, a))
            ctx.setLineWidth(0.9)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: x - r, y: y))
            ctx.addLine(to: CGPoint(x: x + r, y: y))
            ctx.move(to: CGPoint(x: x, y: y - r))
            ctx.addLine(to: CGPoint(x: x, y: y + r))
            ctx.strokePath()
        }

        // Two graceful shooting stars arcing across the upper paper sky
        let meteors: [(CGFloat, CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (0.35, 290, 48, 84, 126),
            (1.45, 260, 34, 62, 108),
        ]
        for (start, x0, y0, x1, y1) in meteors {
            let dt = t - start
            guard dt >= 0, dt <= 0.85 else { continue }
            let p = dt / 0.85
            let eased = 1 - pow(1 - p, 2)
            let hx = x0 + (x1 - x0) * eased
            let hy = y0 + (y1 - y0) * eased
            let tailP = max(0, eased - 0.28)
            let tx = x0 + (x1 - x0) * tailP
            let ty = y0 + (y1 - y0) * tailP
            let mAlpha = alpha * sin(p * .pi) * (dark ? 0.92 : 0.72)

            ctx.setStrokeColor(rgb(starHex, mAlpha * 0.75))
            ctx.setLineWidth(1.5)
            ctx.beginPath()
            ctx.move(to: CGPoint(x: tx, y: ty))
            ctx.addLine(to: CGPoint(x: hx, y: hy))
            ctx.strokePath()
            drawRadialGlow(ctx, center: CGPoint(x: hx, y: hy), radius: 8, hex: starHex, alpha: mAlpha * 0.6)
        }
    }

    // MARK: - 7. Mid-Autumn Moon & Osmanthus (中秋)

    private func drawMidAutumn(_ ctx: CGContext, t: CGFloat, alpha: CGFloat, dark: Bool) {
        let moonCenter = CGPoint(x: 274, y: 80)
        let pulse = 1.0 + 0.04 * sin(t * 2.2)
        drawRadialGlow(ctx, center: moonCenter, radius: 54 * pulse,
                       hex: dark ? 0xF8DF9B : 0xE2AE4B, alpha: alpha * (dark ? 0.34 : 0.22))
        ctx.setFillColor(rgb(dark ? 0xFFF3CE : 0xF2C66D, alpha * (dark ? 0.58 : 0.36)))
        ctx.fillEllipse(in: CGRect(x: moonCenter.x - 16, y: moonCenter.y - 16, width: 32, height: 32))

        // Gently swirling golden osmanthus blossoms (桂花)
        for i in 0..<18 {
            let x0 = 28 + hash(900 + i * 7) * 284
            let y = 20 + t * (26 + hash(900 + i * 11) * 20) + hash(900 + i * 3) * 110
            let x = x0 + sin(t * 2.2 + CGFloat(i) * 1.1) * 14
            let rot = t * 1.8 + CGFloat(i)
            let s: CGFloat = 2.4 + hash(900 + i * 5) * 1.4
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: rot)
            ctx.setFillColor(rgb(dark ? 0xF7D070 : 0xC88A24, alpha * (dark ? 0.78 : 0.66)))
            for p in 0..<4 {
                ctx.saveGState()
                ctx.rotate(by: CGFloat(p) * .pi / 2)
                ctx.fillEllipse(in: CGRect(x: -s * 0.45, y: 0.4, width: s * 0.9, height: s * 1.3))
                ctx.restoreGState()
            }
            ctx.restoreGState()
        }
    }

    // MARK: - 8. Double Ninth Autumn Leaves (重阳)

    private func drawDoubleNinth(_ ctx: CGContext, t: CGFloat, alpha: CGFloat, dark: Bool) {
        let paletteLight: [UInt32] = [0xC14B2D, 0xCC8A2C, 0xB55E34]
        let paletteDark: [UInt32] = [0xE67752, 0xF2BA5A, 0xD98B5F]
        for i in 0..<12 {
            let x0 = 24 + hash(1000 + i * 7) * 292
            let y = 14 + t * (34 + hash(1000 + i * 11) * 20) + hash(1000 + i * 3) * 95
            let x = x0 + sin(t * 2.3 + CGFloat(i) * 1.3) * 18
            let rot = 0.6 * sin(t * 2.8 + CGFloat(i)) + t * 0.5
            let hex = (dark ? paletteDark : paletteLight)[i % 3]
            ctx.saveGState()
            ctx.translateBy(x: x, y: y)
            ctx.rotate(by: rot)
            // Fan-shaped ginkgo / autumn leaf
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: 5))
            path.addLine(to: CGPoint(x: -6.5, y: -2.5))
            path.addQuadCurve(to: CGPoint(x: 0, y: -4.2), control: CGPoint(x: -3.5, y: -6.5))
            path.addQuadCurve(to: CGPoint(x: 6.5, y: -2.5), control: CGPoint(x: 3.5, y: -6.5))
            path.closeSubpath()
            ctx.addPath(path)
            ctx.setFillColor(rgb(hex, alpha * (dark ? 0.72 : 0.62)))
            ctx.fillPath()
            ctx.restoreGState()
        }
    }

    // MARK: - 9. Winter Snowfall (冬至 / 腊八 / 圣诞)

    private func drawSnowfall(_ ctx: CGContext, t: CGFloat, alpha: CGFloat, dark: Bool) {
        let snowHex: UInt32 = dark ? 0xEDF4FA : 0x7A93A8
        for i in 0..<24 {
            let x0 = 20 + hash(1100 + i * 7) * 300
            let y = 14 + (t * (28 + hash(1100 + i * 11) * 22) + hash(1100 + i * 3) * 160)
                .truncatingRemainder(dividingBy: 290)
            let x = x0 + sin(t * 1.9 + CGFloat(i) * 1.2) * 12
            let isCrystal = (i % 3 == 0)
            let a = alpha * (dark ? 0.76 : 0.48)
            if isCrystal {
                let r: CGFloat = 3.2 + hash(1100 + i * 5) * 1.8
                ctx.saveGState()
                ctx.translateBy(x: x, y: y)
                ctx.rotate(by: t * 0.7 + CGFloat(i))
                ctx.setStrokeColor(rgb(snowHex, a))
                ctx.setLineWidth(0.85)
                for spoke in 0..<3 {
                    let ang = CGFloat(spoke) * .pi / 3
                    ctx.beginPath()
                    ctx.move(to: CGPoint(x: -cos(ang) * r, y: -sin(ang) * r))
                    ctx.addLine(to: CGPoint(x: cos(ang) * r, y: sin(ang) * r))
                    ctx.strokePath()
                }
                ctx.restoreGState()
            } else {
                let r: CGFloat = 1.4 + hash(1100 + i * 9) * 1.6
                ctx.setFillColor(rgb(snowHex, a * 0.85))
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
            }
        }
    }
}
