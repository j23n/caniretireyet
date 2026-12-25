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

/// How your last Monday moved since the check-in before the latest: what
/// Today and the check-in's end say under the date ("2 weeks sooner since
/// September"). In weeks when both check-ins say a Monday, else in years
/// of the earliest age.
public struct LastMondayMove: Hashable, Sendable {
    /// The check-in compared with: the last one before the latest that
    /// recorded an age.
    public var since: CalendarDate
    /// How many years later the answer is now; negative when sooner, 0
    /// when it didn't move.
    public var years: Int
    /// How many weeks later the Monday is now, negative when sooner; `nil`
    /// when either answer has only an age.
    public var weeks: Int?

    public init(since: CalendarDate, years: Int, weeks: Int? = nil) {
        self.since = since
        self.years = years
        self.weeks = weeks
    }

    /// The move of `answer` against the Monday or the age recorded at the last check-in
    /// in `history` before `latestCheckIn`. `nil` when the answer has no
    /// age (or you could stop today), or no earlier check-in recorded one.
    public init?(answer: RetirementAnswer, history: [AnswerPoint], latestCheckIn: CalendarDate) {
        guard !answer.canRetireNow, let now = answer.earliestAge,
              let previous = history.last(where: { $0.date < latestCheckIn && $0.earliestAge != nil }),
              let then = previous.earliestAge
        else { return nil }
        let weeks = answer.earliestMonday.flatMap { monday in
            previous.earliestMonday.map { $0.days(to: monday) / 7 }
        }
        self.init(since: previous.date, years: now - then, weeks: weeks)
    }

    public var isSooner: Bool { (weeks ?? years) < 0 }

    /// Whether the date stayed where it was.
    public var isSame: Bool { (weeks ?? years) == 0 }

    /// How far it moved: "2 weeks", "10 months", or with ages alone "a
    /// year", "2 years".
    public func length(locale: Locale = .current) -> String {
        if let weeks { return StopWords.length(ofWeeks: abs(weeks), locale: locale) }
        return abs(years) == 1 ? "a year" : "\(abs(years)) years"
    }
}

extension GlanceText {
    /// "27 March 2051", the last Monday as Today says it.
    public static func lastMonday(_ date: CalendarDate, locale: Locale = .current) -> String {
        date.dateValue.formatted(Date.FormatStyle.dateTime.day().month(.wide).year().locale(locale))
    }

    /// "27 Mar 2051", for a widget or a chart's callout.
    public static func shortLastMonday(_ date: CalendarDate, locale: Locale = .current) -> String {
        date.dateValue.formatted(Date.FormatStyle.dateTime.day().month(.abbreviated).year().locale(locale))
    }

    /// "At 63, in 9 of 10 futures."
    public static func lastMondayLine(_ lastMonday: LastMonday) -> String {
        "At \(lastMonday.age), in \(futures(lastMonday.confidence)) futures."
    }

    /// "2 weeks sooner since September", "2 years later since September
    /// 2025", "The same as in September": with the year for a check-in not
    /// in `today`'s.
    public static func move(_ move: LastMondayMove, relativeTo today: CalendarDate,
                            locale: Locale = .current) -> String {
        let when = month(move.since, relativeTo: today, locale: locale)
        guard !move.isSame else { return "The same as in \(when)" }
        return "\(move.length(locale: locale).capitalizedFirst) \(move.isSooner ? "sooner" : "later") since \(when)"
    }
}
