import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// The words of So far's *In and out* (UI.md, "In and out") and its bars.
/// The money is Tracker's, tested in `TrackerTests`.
struct PlanMoneyInOutTests {
    private let locale = Locale(identifier: "en_US")
    private let latest = PreviewLibrary.latestCheckIn

    /// What came in, was taxed and was spent between `from` (exclusive) and
    /// `through`.
    private func savings(from: CalendarDate, through: CalendarDate, moneyIn: Decimal, taxes: Decimal = 0,
                         spent: Decimal) -> SavingsRate {
        let money = MoneyInOutSummary(from: from.adding(days: 1), through: through, currency: .eur,
                                      moneyIn: moneyIn, taxes: taxes, months: [through.yearMonth],
                                      measuredFrom: from, lastCounted: through)
        return SavingsRate(moneyInOut: money, from: from, through: through,
                           savedByAccount: ["bank": moneyIn - taxes - spent])
    }

    private func month(_ month: YearMonth, moneyIn: Decimal, taxes: Decimal = 0,
                       spent: Decimal) -> MoneyInOutPeriod {
        MoneyInOutPeriod(from: month.firstDay, through: month.lastDay,
                         savings: savings(from: month.firstDay.adding(days: -1), through: month.lastDay,
                                          moneyIn: moneyIn, taxes: taxes, spent: spent))
    }

    private func series(_ periods: [MoneyInOutPeriod]) -> PlanMoneyInOut {
        let through = periods.last?.through ?? latest
        let recorded = MoneyInOutSummary(from: periods.first?.from ?? latest, through: through, currency: .eur,
                                         months: periods.map(\.from.yearMonth),
                                         measuredFrom: periods.first?.from.adding(days: -1))
        return PlanMoneyInOut(MoneyInOutSeries(currency: .eur, grain: .months, periods: periods, recorded: recorded),
                              from: nil, firstRecord: nil, through: through)
    }

    /// So far's year says where money in and out starts in it: months
    /// "so far" while the year runs, months "recorded" once it has ended,
    /// and nothing for a year that starts after it.
    @Test func aYearSaysWhereItsMoneyStarts() {
        let running = series([month("2026-11", moneyIn: 3_000, spent: 2_100)]).year(2026)
        #expect(running.whereItStarts(locale: locale)?.hasSuffix(": 1 month so far.") == true)

        let money = series([month("2026-11", moneyIn: 3_000, spent: 2_100),
                            month("2026-12", moneyIn: 3_000, spent: 2_100),
                            month("2027-01", moneyIn: 3_000, spent: 2_100)])
        #expect(money.year(2026).whereItStarts(locale: locale)?.hasSuffix(": 2 months recorded.") == true)
        #expect(money.year(2027).whereItStarts(locale: locale) == nil)
    }

    /// The chart's summary names the months without a rate, each with why.
    @Test func theSummaryNamesTheMonthsWithoutARate() {
        let money = series([month("2026-07", moneyIn: 3_000, spent: 2_100),
                            month("2026-08", moneyIn: 0, spent: 2_000)])
        #expect(money.withoutRateWords(locale: locale) == "No rate in Aug 2026 (nothing came in).")

        // Every month of the example library has a rate.
        let example = PlanMoneyInOut(PreviewLibrary.valuator.moneyInOutSeries(.months, through: latest), from: nil,
                                     firstRecord: nil, through: latest)
        #expect(example.withoutRateWords(locale: locale) == nil)
    }

    @Test func theSummaryNamesTheMonthsBelowZero() {
        let money = series([month("2026-07", moneyIn: 3_000, spent: 2_100),
                            month("2026-08", moneyIn: 3_000, spent: 4_000),
                            month("2026-09", moneyIn: 1_000, spent: 1_500)])
        #expect(money.belowZeroWords(locale: locale) == "In Aug 2026 and Sep 2026 more was spent than came in.")
        #expect(money.withoutRateWords(locale: locale) == nil)
        #expect(series([month("2026-07", moneyIn: 3_000, spent: 2_100)]).belowZeroWords(locale: locale) == nil)
    }

    /// A year has twelve bars: the recorded months', none before them, and
    /// outlines for those to come. A bar shows the share saved, none below zero.
    @Test func aYearHasABarForEachMonth() {
        let money = series([month("2026-07", moneyIn: 3_000, spent: 2_100),
                            month("2026-08", moneyIn: 3_000, spent: 4_000)])
        let bars = InAndOutBar.months(money.year(2026), year: 2026, locale: locale)
        #expect(bars.map(\.label) == ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"])
        #expect(bars.map { $0.period != nil } == (1...12).map { $0 == 7 || $0 == 8 })
        #expect(bars.map(\.isToCome) == (1...12).map { $0 > 8 })
        #expect(abs(bars[6].saved - 0.3) < 0.001)
        #expect(bars[7].saved == 0)
    }
}
