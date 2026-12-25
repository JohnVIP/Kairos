import Foundation

enum BrowseMode: String {
    case follow
    case browse
}

final class CalendarStore {
    private(set) var today: CivilDate
    private(set) var viewingDay: CivilDate
    private(set) var mode: BrowseMode
    private let clock: Clock

    init(clock: Clock = SystemClock()) {
        self.clock = clock
        let today = CivilDate.today(calendar: clock.calendar, now: clock.now)
        self.today = today
        self.viewingDay = today
        self.mode = .follow
    }

    @discardableResult
    func reconcileToday() -> Bool {
        let latest = CivilDate.today(calendar: clock.calendar, now: clock.now)
        let changed = latest != today
        today = latest
        return changed
    }

    func show(_ day: CivilDate) {
        viewingDay = day
        mode = day == today ? .follow : .browse
    }

    func turn(by days: Int) {
        show(viewingDay.adding(days: days, calendar: clock.calendar))
    }

    func goToday() {
        reconcileToday()
        viewingDay = today
        mode = .follow
    }
}
