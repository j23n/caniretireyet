import Foundation
import Glance
import Model
import Tracker

// The words of *In and out* (UI.md, "In and out"; PROGRESS.md, "Trends"):
// what each month or year holds, what has no rate and why. What it draws is
// Tracker's `PlanMoneyInOut`.

extension PlanMoneyInOut {
    /// What a period that covers more holds: "covers Sep – Oct", "covers
    /// Nov 2025 – Jan 2026", "covers 2024 – 2025"; `nil` for one that
    /// doesn't.
    func coverWords(_ period: MoneyInOutPeriod, locale: Locale = .current) -> String? {
        guard coversMore(period), let covers = period.covers else { return nil }
        let first = covers.lowerBound
        let last = covers.upperBound
        switch grain {
        case .months:
            let sameYear = first.year == last.year
            let from = sameYear ? GlanceText.shortMonth(first, locale: locale)
                : GlanceText.shortMonthAndYear(first, locale: locale)
            let to = sameYear ? GlanceText.shortMonth(last, locale: locale)
                : GlanceText.shortMonthAndYear(last, locale: locale)
            return "covers \(from) – \(to)"
        case .years:
            return "covers \(first.year) – \(last.year)"
        }
    }

    /// What a callout says after a period's last day: "so far", "covers Sep
    /// – Oct", or both; `nil` for neither.
    func calloutDetail(_ period: MoneyInOutPeriod, locale: Locale = .current) -> String? {
        let parts = [isSoFar(period) ? "so far" : nil, coverWords(period, locale: locale)].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// The periods that spent more than came in, for the summary: "In Aug
    /// 2026 more was spent than came in."; `nil` without any.
    func belowZeroWords(locale: Locale = .current) -> String? {
        let periods = belowZero
        guard !periods.isEmpty else { return nil }
        return "In \(Wording.list(periods.map { name($0, locale: locale) })) more was spent than came in."
    }

    /// The periods without a savings rate, for the summary, each with why:
    /// "No rate in Aug 2026 (nothing came in)."; `nil` without any.
    func withoutRateWords(locale: Locale = .current) -> String? {
        let periods = countedWithoutRate
        guard !periods.isEmpty else { return nil }
        let names = periods.map { period in
            period.noRate.map { "\(name(period, locale: locale)) (\($0.words.lowercased()))" }
                ?? name(period, locale: locale)
        }
        return "No rate in \(Wording.list(names))."
    }

    /// "Aug 2026", "2026".
    func name(_ period: MoneyInOutPeriod, locale: Locale = .current) -> String {
        switch grain {
        case .months: GlanceText.shortMonthAndYear(period.from, locale: locale)
        case .years: String(period.from.year)
        }
    }

    /// "Money in and out is recorded since 30 Jun 2026: 3 months so far.",
    /// "… 6 months recorded." for a span that ends on a year's last day;
    /// `nil` when it was recorded before the span, or not at all.
    func whereItStarts(locale: Locale = .current) -> String? {
        guard startsInSpan, let since = recordedSince else { return nil }
        let ended = end.month == 12 && end.day == 31
        return "Money in and out is recorded since \(AmountFormat.mediumDate(since, locale: locale)): "
            + "\(Wording.count(recordedMonths, "month")) \(ended ? "recorded" : "so far")."
    }
}

extension SavingsRate.NoRate {
    /// Why there's no savings rate, as the callout says it:
    /// "Nothing came in", "Less than nothing came in", "More tax than came
    /// in".
    var words: String {
        switch self {
        case .nothingCameIn: "Nothing came in"
        case .lessThanNothingCameIn: "Less than nothing came in"
        case .moreTaxThanCameIn: "More tax than came in"
        }
    }
}
