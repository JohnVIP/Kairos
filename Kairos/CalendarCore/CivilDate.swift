import Foundation

struct CivilDate: Hashable, Comparable, Codable, CustomStringConvertible {
    var year: Int
    var month: Int
    var day: Int

    var description: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    static func < (lhs: CivilDate, rhs: CivilDate) -> Bool {
        if lhs.year != rhs.year { return lhs.year < rhs.year }
        if lhs.month != rhs.month { return lhs.month < rhs.month }
        return lhs.day < rhs.day
    }

    static func today(calendar: Calendar = .kairos, now: Date = Date()) -> CivilDate {
        let parts = calendar.dateComponents([.year, .month, .day], from: now)
        return CivilDate(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    var firstOfMonth: CivilDate {
        CivilDate(year: year, month: month, day: 1)
    }

    func adding(days: Int, calendar: Calendar = .kairos) -> CivilDate {
        let start = noonDate(calendar: calendar)
        let next = calendar.date(byAdding: .day, value: days, to: start) ?? start
        return CivilDate.today(calendar: calendar, now: next)
    }

    func adding(months: Int, calendar: Calendar = .kairos) -> CivilDate {
        let start = noonDate(calendar: calendar)
        let next = calendar.date(byAdding: .month, value: months, to: start) ?? start
        return CivilDate.today(calendar: calendar, now: next)
    }

    func monthGridDays(monday: Bool, calendar: Calendar = .kairos) -> [CivilDate] {
        let first = firstOfMonth
        let gridStart = first.startOfWeek(monday: monday, calendar: calendar)
        let nextMonthFirst = first.adding(months: 1, calendar: calendar)
        let lastOfMonth = nextMonthFirst.adding(days: -1, calendar: calendar)
        let lastWeekStart = lastOfMonth.startOfWeek(monday: monday, calendar: calendar)
        let lastCell = lastWeekStart.adding(days: 6, calendar: calendar)
        let total = max(28, gridStart.days(until: lastCell, calendar: calendar) + 1)
        return (0..<total).map { gridStart.adding(days: $0, calendar: calendar) }
    }

    func days(until other: CivilDate, calendar: Calendar = .kairos) -> Int {
        calendar.dateComponents([.day], from: noonDate(calendar: calendar), to: other.noonDate(calendar: calendar)).day ?? 0
    }

    func noonDate(calendar: Calendar = .kairos) -> Date {
        var parts = DateComponents()
        parts.year = year
        parts.month = month
        parts.day = day
        parts.hour = 12
        return calendar.date(from: parts) ?? Date()
    }

    func weekday(calendar: Calendar = .kairos) -> Int {
        calendar.component(.weekday, from: noonDate(calendar: calendar))
    }

    func startOfWeekMonday(calendar: Calendar = .kairos) -> CivilDate {
        startOfWeek(monday: true, calendar: calendar)
    }

    func startOfWeek(monday: Bool, calendar: Calendar = .kairos) -> CivilDate {
        let weekday = weekday(calendar: calendar)
        if monday {
            let offset = (weekday + 5) % 7
            return adding(days: -offset, calendar: calendar)
        }
        return adding(days: -(weekday - 1), calendar: calendar)
    }
}

extension Calendar {
    static var kairos: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        calendar.locale = Locale(identifier: "zh_CN")
        calendar.firstWeekday = 2
        return calendar
    }
}

protocol Clock {
    var now: Date { get }
    var calendar: Calendar { get }
}

struct SystemClock: Clock {
    var now: Date { Date() }
    var calendar: Calendar { .kairos }
}

struct FixedClock: Clock {
    var now: Date
    var calendar: Calendar
}

final class MutableClock: Clock {
    var now: Date
    var calendar: Calendar

    init(now: Date, calendar: Calendar = .kairos) {
        self.now = now
        self.calendar = calendar
    }
}
