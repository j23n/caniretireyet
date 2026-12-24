import Foundation
import Glance
import Model
import Tracker

/// Where the monthly check-in stands, for the tab bar accessory, the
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

    /// Whether a check-in is due or under way: the "+" has a dot.
    var isActive: Bool { isDue || isOpen }

    /// One line for VoiceOver on the "+": "Continue check-in · 31 Oct", "October
    /// check-in · due in 3 days", "Last check-in 30 Sep · next 31 Oct".
    func summary(locale: Locale = .current) -> String {
        if let openDate {
            return "Continue check-in · " + AmountFormat.shortDate(openDate, locale: locale)
        }
        let month = AmountFormat.monthName(nextCheckIn, locale: locale)
        guard let lastCheckIn else { return "Start your first check-in" }
        if isDue {
            switch daysUntilDue {
            case 1...: return "\(month) check-in · due in \(Wording.count(daysUntilDue, "day"))"
            case 0: return "\(month) check-in · due today"
            default: return "\(month) check-in · ready to start"
            }
        }
        return "Last check-in \(AmountFormat.shortDate(lastCheckIn, locale: locale)) · next "
            + AmountFormat.shortDate(nextCheckIn, locale: locale)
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
