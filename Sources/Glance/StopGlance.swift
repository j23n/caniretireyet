import Foundation
import Model

/// The day you could stop, as the new design's widgets and notes say it. It
/// is the day the Plan screen shows (``Model/RetirementAnswer/earliestMonday``),
/// where ``LastMonday`` is worked out from the earliest age.
public struct StopGlance: Hashable, Sendable {
    /// "You can stop on", "You can stop", or "With this plan" without a day.
    public var lead: String
    /// "21 March 2044", "Today", "No date yet", or "At 55" for an answer
    /// recorded without a day.
    public var title: String
    /// "21 Mar 2044", or ``title`` when it isn't a date.
    public var shortTitle: String
    /// "In 17 years, at 55"; `nil` without a day.
    public var wait: String?

    public init(_ answer: RetirementAnswer, birthDate: CalendarDate?, today: CalendarDate, locale: Locale = .current) {
        if !answer.canRetireNow, let day = answer.earliestMonday {
            lead = "You can stop on"
            title = GlanceText.lastMonday(day, locale: locale)
            shortTitle = GlanceText.shortLastMonday(day, locale: locale)
            wait = StopWords.wait(until: day, from: today, birthDate: birthDate)
            return
        }
        if answer.canRetireNow {
            (lead, title) = ("You can stop", "Today")
        } else if let age = answer.earliestAge {
            (lead, title) = ("You can stop", "At \(age)")
        } else {
            (lead, title) = ("With this plan", "No date yet")
        }
        shortTitle = title
        wait = nil
    }
}

extension GlanceSnapshot {
    /// The day you could stop, seen on `today`; `nil` before the main plan
    /// has an answer.
    public func stop(on today: CalendarDate, locale: Locale = .current) -> StopGlance? {
        retirement.map { StopGlance($0.answer, birthDate: journey?.birthDate, today: today, locale: locale) }
    }
}
