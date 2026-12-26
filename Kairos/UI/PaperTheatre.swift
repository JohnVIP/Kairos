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
