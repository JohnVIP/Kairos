import Foundation

/// A volume runs from 立春 through the following January's 大寒.
struct SeasonPrint: Equatable {
    enum Season: String, CaseIterable {
        case spring = "春", summer = "夏", autumn = "秋", winter = "冬"

        var firstMonth: Int {
            switch self {
            case .spring: return 2
            case .summer: return 5
            case .autumn: return 8
            case .winter: return 11
            }
        }

        var title: String {
            switch self {
            case .spring: return "春山入画"
            case .summer: return "荷塘听雨"
            case .autumn: return "枫渡归雁"
            case .winter: return "寒江落雪"
            }
        }

        var captions: [String] {
            switch self {
            case .spring: return ["远山初醒", "春水漫过沙洲", "桃花开在旧枝上", "双燕归来", "一叶轻舟", "春雨落款"]
            case .summer: return ["青山叠翠", "一池新涨", "荷叶初圆", "并蒂花开", "蜻蜓点水", "骤雨入池"]
            case .autumn: return ["山色初染", "秋水澄明", "一枝枫红", "雁过长空", "渔舟归晚", "霜落汀洲"]
            case .winter: return ["群峰入冬", "薄冰初结", "松枝覆雪", "寒江独钓", "红梅破雪", "雪满人间"]
            }
        }
    }

    struct Impression: Equatable {
        let day: CivilDate
        let name: String
        let caption: String
    }

    let year: Int
    let season: Season
    let impressions: [Impression]

    init(year: Int, season: Season) {
        self.year = year
        self.season = season
        var entries: [Impression] = []
        for month in season.firstMonth..<(season.firstMonth + 3) {
            // The same Beijing civil dates and longitude crossings as the paper face.
            let y = year + (month > 12 ? 1 : 0)
            let m = month > 12 ? 1 : month
            for d in 1...31 {
                let day = CivilDate(year: y, month: m, day: d)
                guard let name = LunarCalendar.solarTerm(for: day) else { continue }
                guard entries.count < season.captions.count else { break }
                entries.append(Impression(day: day, name: name, caption: season.captions[entries.count]))
                if entries.count.isMultiple(of: 2) { break }
            }
        }
        impressions = entries
    }

    init(containing day: CivilDate) {
        for season in Season.allCases.reversed() where season.firstMonth <= day.month {
            let print = SeasonPrint(year: day.year, season: season)
            if let first = print.impressions.first, first.day <= day {
                self = print
                return
            }
        }
        self.init(year: day.year - 1, season: .winter)
    }

    // Stable composition within a volume, including exported and re-opened prints.
    var seed: Int { abs(year % 10_000) * 31 + season.firstMonth * 7 }
}

struct PrintCollection {
    private let defaults: UserDefaults
    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    private func key(_ page: SeasonPrint) -> String {
        key(year: page.year, season: page.season)
    }

    private func key(year: Int, season: SeasonPrint.Season) -> String {
        "seasonPrint.v1.\(year).\(season.firstMonth)"
    }

    func count(year: Int, season: SeasonPrint.Season) -> Int {
        min(6, max(0, defaults.integer(forKey: key(year: year, season: season))))
    }

    func count(_ page: SeasonPrint) -> Int {
        min(page.impressions.count, count(year: page.year, season: page.season))
    }

    /// Apply only the next available impression, rejecting stale or repeated indices.
    @discardableResult
    func stamp(_ page: SeasonPrint, index: Int, today: CivilDate) -> Bool {
        guard page.impressions.indices.contains(index), count(page) == index,
              page.impressions[index].day <= today else { return false }
        defaults.set(index + 1, forKey: key(page))
        return true
    }
}
