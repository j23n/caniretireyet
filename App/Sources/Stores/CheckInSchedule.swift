import Foundation
import Glance
import Model
import Tracker

/// Where the monthly check-in stands, for the to-do cards, the
/// sidebar's dot and reminders (UI.md, "Navigation").
struct CheckInStatus: Hashable, Sendable {
    /// The date of the latest check-in, if any.
    var lastCheckIn: CalendarDate?
    /// The day the next check-in is for: a month's end, today before the
    /// first one, and once the month's end has passed, the day a check-in
    /// begun now starts on (`CheckInGlance.day(on:)`).
    var nextCheckIn: CalendarDate
    /// Days from today to the month's end the next check-in was due on;
    /// negative when that has passed.
    var daysUntilDue: Int
    /// Whether it's time to check in: the next check-in is within a few days,
    /// or has passed, or there hasn't been one.
    var isDue: Bool
    /// The date of the check-in open on this device, if any.
    var openDate: CalendarDate?

    var isOpen: Bool { openDate != nil }

    /// Whether one is due or under way, after the first: Today's tab has a
    /// badge, and the first thing to do there and on Accounts opens it.
    var needsYou: Bool { isOpen || isDue && lastCheckIn != nil }
}

extension CheckInStatus {
    /// Among the things to do: "December check-in" and "Due in 3 days, about
    /// 5 minutes", "Due today, about 5 minutes", "Ready, about 5 minutes"
    /// once its day has passed, or while one is open how many accounts have
    /// no number yet: "2 of 5 accounts to go".
    func toDoWords(toGo: (left: Int, of: Int)? = nil, locale: Locale = .current) -> (title: String, detail: String) {
        let title = "\(AmountFormat.monthName(openDate ?? nextCheckIn, locale: locale)) check-in"
        if isOpen { return (title, toGo.map { CheckInWording.toGo($0.left, of: $0.of) } ?? "Under way") }
        let when = daysUntilDue > 0 ? "Due in \(Wording.count(daysUntilDue, "day"))" : daysUntilDue == 0 ? "Due today" : "Ready"
        return (title, "\(when), about 5 minutes")
    }

    /// Today's check-in tile: "31 Oct" and "in 6 days, for October",
    /// "today", "ready to start" once it has passed; "Under way" and
    /// "Continue" while one is open.
    func tileWords(locale: Locale = .current) -> (figure: String, caption: String) {
        if openDate != nil { return ("Under way", "Continue") }
        let date = AmountFormat.shortDate(nextCheckIn, locale: locale)
        let month = AmountFormat.monthName(nextCheckIn, locale: locale)
        switch daysUntilDue {
        case 2...: return (date, "in \(Wording.count(daysUntilDue, "day")), for \(month)")
        case 1: return (date, "tomorrow")
        case 0: return (date, "today")
        default: return (date, "ready to start")
        }
    }
}

/// When check-ins are due: once a month, at the month's end, as the widgets
/// have it (Glance's `CheckInGlance`).
enum CheckInSchedule {
    /// The status on `today`, given the latest check-in and the date of a
    /// check-in open on this device.
    static func status(today: CalendarDate, lastCheckIn: CalendarDate?, openOn open: CalendarDate? = nil)
        -> CheckInStatus {
        let schedule = CheckInGlance(last: lastCheckIn, today: today)
        return CheckInStatus(
            lastCheckIn: lastCheckIn, nextCheckIn: schedule.day(on: today), daysUntilDue: schedule.daysUntilDue(on: today),
            isDue: schedule.isDue(on: today), openDate: open)
    }
}
