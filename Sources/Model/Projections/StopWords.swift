import Foundation

/// How the app, its widgets and the CLI say how long something takes: how much longer you
/// work for it, and how far away the day you could stop is.
public enum StopWords {
    /// Weeks as "6 weeks", "14 months" or "4.8 years"; short, for a block, as
    /// "6 wk", "14 mo" or "4.8 yr".
    public static func length(ofWeeks weeks: Int, short: Bool = false, locale: Locale = .current) -> String {
        func words(_ count: Int, _ noun: String, _ unit: String) -> String {
            short ? "\(count)\u{a0}\(unit)" : Wording.count(count, noun)
        }
        if weeks < 9 { return words(weeks, "week", "wk") }
        let months = Int((Double(weeks) * 7 / 30.44).rounded())
        if months < 24 { return words(months, "month", "mo") }
        let tenths = Int((Double(weeks) * 7 / 36.525).rounded())
        let years = tenths % 10 == 0 ? "\(tenths / 10)"
            : "\(tenths / 10)\(locale.decimalSeparator ?? ".")\(tenths % 10)"
        return short ? "\(years)\u{a0}yr" : "\(years) years"
    }

    /// How far `day` is from `today`, and how old you'll be: "In 17 years,
    /// at 55", "In 8 months, at 38". `nil` once it has come.
    public static func wait(until day: CalendarDate, from today: CalendarDate, birthDate: CalendarDate?) -> String? {
        guard day > today else { return nil }
        let years = today.wholeYears(to: day)
        let months = Int((Double(today.days(to: day)) / 30.44).rounded(.down))
        let wait = years > 0 ? Wording.count(years, "year")
            : months > 0 ? Wording.count(months, "month")
            : Wording.count(max(1, today.days(to: day) / 7), "week")
        guard let birthDate else { return "In \(wait)" }
        return "In \(wait), at \(birthDate.wholeYears(to: day))"
    }
}
