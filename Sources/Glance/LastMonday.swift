import Foundation
import Model

/// The answer to "can I retire yet?" said as a date: the first Monday you
/// could stop on (``Model/RetirementAnswer/earliestMonday``), the day every
/// screen shows. An answer without one, such as a quick run's, has the
/// Monday on or before the birthday of the earliest age instead, which can
/// be months later.
public struct LastMonday: Hashable, Sendable {
    /// The first Monday you could stop on.
    public var date: CalendarDate
    /// Your age on that day: the earliest age, or a year less when the
    /// Monday comes before its birthday.
    public var age: Int
    /// The share of futures the age works in, e.g. 0.9.
    public var confidence: Double

    public init(date: CalendarDate, age: Int, confidence: Double) {
        self.date = date
        self.age = age
        self.confidence = confidence
    }

    /// `nil` when you could stop today, no age works out, or the answer
    /// has no date (an answer recorded without a birth date).
    public init?(_ answer: RetirementAnswer) {
        guard !answer.canRetireNow, let age = answer.earliestAge, let earliest = answer.earliestDate else { return nil }
        guard let monday = answer.earliestMonday else {
            self.init(date: earliest.mondayOnOrBefore, age: age, confidence: answer.confidence)
            return
        }
        // Birthdays are counted from the one the earliest age is reached on.
        var years = 0
        while monday < earliest.adding(years: years) { years -= 1 }
        while monday >= earliest.adding(years: years + 1) { years += 1 }
        self.init(date: monday, age: age + years, confidence: answer.confidence)
    }
}

extension GlanceText {
    /// "27 March 2051", the last Monday.
    public static func lastMonday(_ date: CalendarDate, locale: Locale = .current) -> String {
        date.dateValue.formatted(Date.FormatStyle.dateTime.day().month(.wide).year().locale(locale))
    }

    /// "27 Mar 2051", for a widget or a chart's callout.
    public static func shortLastMonday(_ date: CalendarDate, locale: Locale = .current) -> String {
        date.dateValue.formatted(Date.FormatStyle.dateTime.day().month(.abbreviated).year().locale(locale))
    }
}
