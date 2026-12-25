import Foundation

/// How the app and the CLI say how long something takes: how much longer you
/// work for it.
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
}
