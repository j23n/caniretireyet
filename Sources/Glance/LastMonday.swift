import Foundation
import Model

/// The answer to "can I retire yet?" said as a date: your last Monday at
/// work, the Monday on or before the day the earliest age is reached
/// (UI.md, "Empty states and first launch"). First launch says it so.
public struct LastMonday: Hashable, Sendable {
    /// The Monday on or before the answer's earliest date.
    public var date: CalendarDate
    /// The earliest age.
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
        self.init(date: earliest.mondayOnOrBefore, age: age, confidence: answer.confidence)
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
