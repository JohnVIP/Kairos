import Foundation

struct LunarDate: Equatable {
    var yearGanzhi: String
    var zodiac: String
    var monthName: String
    var dayName: String
    var isLeapMonth: Bool
    var lunarMonth: Int
    var lunarDay: Int
    var solarTerm: String?
    var festival: String?

    var shortDate: String {
        "\(monthName)\(dayName)"
    }

    var yearCaption: String {
        "\(yearGanzhi)\(zodiac)年"
    }

    var highlightBadge: String? {
        festival ?? solarTerm
    }

    var fullDescription: String {
        var parts = ["\(yearCaption) 农历\(shortDate)"]
        if let festival { parts.append(festival) }
        if let solarTerm, solarTerm != festival { parts.append("节气 · \(solarTerm)") }
        return parts.joined(separator: " · ")
    }
}

enum LunarCalendar {
    private static let heavenlyStems = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
    private static let earthlyBranches = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
    private static let zodiacs = ["鼠", "牛", "虎", "兔", "龙", "蛇", "马", "羊", "猴", "鸡", "狗", "猪"]
    private static let monthNames = ["正", "二", "三", "四", "五", "六", "七", "八", "九", "十", "冬", "腊"]
    private static let dayNames = [
        "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]

    // Ordered by ecliptic longitude every 15 degrees starting from 0° (春分).
    private static let solarTermsByLongitude: [(longitude: Double, name: String)] = [
        (0, "春分"), (15, "清明"), (30, "谷雨"), (45, "立夏"), (60, "小满"), (75, "芒种"),
        (90, "夏至"), (105, "小暑"), (120, "大暑"), (135, "立秋"), (150, "处暑"), (165, "白露"),
        (180, "秋分"), (195, "寒露"), (210, "霜降"), (225, "立冬"), (240, "小雪"), (255, "大雪"),
        (270, "冬至"), (285, "小寒"), (300, "大寒"), (315, "立春"), (330, "雨水"), (345, "惊蛰")
    ]

    private static var chineseCalendar: Calendar = {
        var calendar = Calendar(identifier: .chinese)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600) ?? .current
        return calendar
    }()

    private static var beijingGregorian: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 8 * 3600) ?? .current
        return calendar
    }()

    static func lunarDate(for day: CivilDate) -> LunarDate {
        let noon = day.noonDate(calendar: beijingGregorian)
        let components = chineseCalendar.dateComponents([.year, .month, .day, .isLeapMonth], from: noon)
        let cycleYear = max(1, components.year ?? 1)
        let month = max(1, min(12, components.month ?? 1))
        let lunarDay = max(1, min(30, components.day ?? 1))
        let isLeap = components.isLeapMonth ?? false

        let stemIndex = (cycleYear - 1) % 10
        let branchIndex = (cycleYear - 1) % 12
        let ganzhi = "\(heavenlyStems[stemIndex])\(earthlyBranches[branchIndex])"
        let zodiac = zodiacs[branchIndex]
        let monthName = "\(isLeap ? "闰" : "")\(monthNames[month - 1])月"
        let dayName = dayNames[lunarDay - 1]
        let term = solarTerm(for: day)
        let fest = traditionalFestival(day: day, month: month, lunarDay: lunarDay, isLeap: isLeap)

        return LunarDate(
            yearGanzhi: ganzhi,
            zodiac: zodiac,
            monthName: monthName,
            dayName: dayName,
            isLeapMonth: isLeap,
            lunarMonth: month,
            lunarDay: lunarDay,
            solarTerm: term,
            festival: fest
        )
    }

    private static func traditionalFestival(day: CivilDate, month: Int, lunarDay: Int, isLeap: Bool) -> String? {
        if !isLeap {
            switch (month, lunarDay) {
            case (1, 1): return "春节"
            case (1, 15): return "元宵"
            case (2, 2): return "龙抬头"
            case (5, 5): return "端午"
            case (7, 7): return "七夕"
            case (7, 15): return "中元"
            case (8, 15): return "中秋"
            case (9, 9): return "重阳"
            case (12, 8): return "腊八"
            default: break
            }
        }
        // Check Lunar New Year's Eve (除夕): the day immediately preceding 正月初一.
        let tomorrow = day.adding(days: 1, calendar: beijingGregorian)
        let tomorrowNoon = tomorrow.noonDate(calendar: beijingGregorian)
        let nextParts = chineseCalendar.dateComponents([.month, .day, .isLeapMonth], from: tomorrowNoon)
        if nextParts.month == 1, nextParts.day == 1, !(nextParts.isLeapMonth ?? false) {
            return "除夕"
        }
        return nil
    }

    /// Computes whether the civil date (in UTC+8, standard Chinese almanac convention)
    /// contains one of the 24 Solar Terms, using Meeus apparent solar ecliptic longitude.
    static func solarTerm(for day: CivilDate) -> String? {
        // Start and end of civil day in Beijing time (UTC+8), converted to Julian Day (UTC).
        let jdStart = julianDayUTC(year: day.year, month: day.month, day: day.day, hourUTC: -8.0)
        let jdEnd = jdStart + 1.0
        let lonStart = apparentSolarLongitude(jd: jdStart)
        let lonEnd = apparentSolarLongitude(jd: jdEnd)

        for entry in solarTermsByLongitude {
            if crosses(target: entry.longitude, from: lonStart, to: lonEnd) {
                return entry.name
            }
        }
        return nil
    }

    private static func crosses(target: Double, from start: Double, to end: Double) -> Bool {
        // Solar longitude increases monotonically by ~0.95°–1.02° per day (wrapping 360 -> 0).
        let span = normalizedDegrees(end - start)
        let offset = normalizedDegrees(target - start)
        return offset < span
    }

    private static func normalizedDegrees(_ value: Double) -> Double {
        let mod = value.truncatingRemainder(dividingBy: 360.0)
        return mod < 0 ? mod + 360.0 : mod
    }

    private static func julianDayUTC(year: Int, month: Int, day: Int, hourUTC: Double) -> Double {
        var y = year
        var m = month
        if m <= 2 {
            y -= 1
            m += 12
        }
        let a = y / 100
        let b = 2 - a + a / 4
        let dayFraction = Double(day) + hourUTC / 24.0
        return floor(365.25 * Double(y + 4716))
            + floor(30.6001 * Double(m + 1))
            + dayFraction + Double(b) - 1524.5
    }

    /// Jean Meeus, Astronomical Algorithms (Ch. 25): apparent geocentric solar longitude in degrees [0, 360).
    private static func apparentSolarLongitude(jd: Double) -> Double {
        // Approximate TT - UT (~69s in 2020s) for sub-minute term boundary accuracy.
        let jdTT = jd + 69.0 / 86400.0
        let t = (jdTT - 2451545.0) / 36525.0
        let l0 = normalizedDegrees(280.46646 + 36000.76983 * t + 0.0003032 * t * t)
        let mDeg = normalizedDegrees(357.52911 + 35999.05029 * t - 0.0001537 * t * t)
        let m = mDeg * .pi / 180.0
        let c = (1.914602 - 0.004817 * t - 0.000014 * t * t) * sin(m)
            + (0.019993 - 0.000101 * t) * sin(2 * m)
            + 0.000289 * sin(3 * m)
        let trueLongitude = l0 + c
        let omega = (125.04 - 1934.136 * t) * .pi / 180.0
        let apparent = trueLongitude - 0.00569 - 0.00478 * sin(omega)
        return normalizedDegrees(apparent)
    }
}
