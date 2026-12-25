import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// Trends' money in and out (UI.md, "Look Back"), on the example library:
/// money in and out from July to September 2026, measured from 30 June;
/// the last 12 months against the plan; what markets did in a year.
struct PlanMoneyInOutTests {
    let library: Library
    let valuator: Valuator
    private let latest: CalendarDate = "2026-09-30"

    init() throws {
        library = try Fixtures.exampleLibrary()
        valuator = Valuator(library: library)
    }

    private func money(_ grain: PeriodGrain = .months, from start: CalendarDate? = nil,
                       through end: CalendarDate = "2026-09-30") -> PlanMoneyInOut {
        PlanMoneyInOut(valuator.moneyInOutSeries(grain, through: end), from: start,
                       firstRecord: valuator.firstValuationDate(in: .planAssets), through: end)
    }

    // MARK: Where it starts

    @Test func startsAtTheFirstRecordOfMoneyInAndOut() {
        let money = self.money()
        #expect(!money.isEmpty)
        #expect(money.periods.map(\.from) == ["2026-07-01", "2026-08-01", "2026-09-01"])
        #expect(money.recordedSince == "2026-06-30")
        #expect(money.recordedMonths == 3)
        #expect(money.startsInSpan)
        // A span that starts after it doesn't.
        #expect(!self.money(from: "2026-07-15").startsInSpan)
    }

    @Test func isEmptyWithoutMoneyInAndOut() {
        let money = self.money(through: "2026-06-30")
        #expect(money.isEmpty)
        #expect(money.periods.isEmpty)
    }

    @Test func theCurrentPeriodIsSoFar() throws {
        let months = money(through: "2026-10-10")
        let october = try #require(months.periods.last)
        let july = try #require(months.periods.first)
        #expect(months.isSoFar(october))
        #expect(!months.isSoFar(july))
        let years = money(.years)
        let thisYear = try #require(years.periods.last)
        #expect(years.isSoFar(thisYear))
        // September ends on its last day.
        let throughSeptember = money()
        let september = try #require(throughSeptember.periods.last)
        #expect(!throughSeptember.isSoFar(september))
    }

    @Test func aYearHoldsItsOwnMonthsAlone() throws {
        let all = money(through: "2026-10-10")
        let year = all.year(2026)
        #expect(year.periods.map(\.from) == ["2026-07-01", "2026-08-01", "2026-09-01", "2026-10-01"])
        #expect(year.periods.allSatisfy { $0.lastTwelveMonths == nil })
        #expect(year.periods.map(\.savings) == all.periods.map(\.savings))
        #expect(year.end == "2026-10-10")
        #expect(year.isSoFar(try #require(year.periods.last)))
        // Recorded from 30 June, so the year starts before it.
        #expect(year.startsInSpan)
        #expect(year.recordedMonths == all.recordedMonths)
        // A year before any money in and out has no periods, and ends on its last day.
        let before = all.year(2025)
        #expect(before.periods.isEmpty)
        #expect(before.counted.isEmpty)
        #expect(before.end == "2025-12-31")
        #expect(before.recordedMonths == 0)
        #expect(!before.startsInSpan)
    }

    @Test func aMonthAfterASkippedCheckInCoversMore() throws {
        var library = self.library
        library.months["2026-08"]?.valuations.removeAll { ["conto-fineco", "conto-deposito"].contains($0.account) }
        let valuator = Valuator(library: library)
        let money = PlanMoneyInOut(valuator.moneyInOutSeries(.months, through: latest), from: nil,
                                   firstRecord: valuator.firstValuationDate(in: .planAssets), through: latest)
        let september = try #require(money.periods.last)
        #expect(money.coversMore(september))
        let july = try #require(money.periods.first)
        #expect(!money.coversMore(july))
    }

    // MARK: Rates

    /// A month of what came in and was spent, as the series counts it.
    private func period(_ month: YearMonth, moneyIn: Decimal, spent: Decimal) -> MoneyInOutPeriod {
        let first = month.firstDay
        let money = MoneyInOutSummary(from: first, through: month.lastDay, currency: .eur, moneyIn: moneyIn,
                                      months: [month], measuredFrom: first.adding(days: -1),
                                      lastCounted: month.lastDay)
        return MoneyInOutPeriod(from: month.firstDay, through: month.lastDay,
                                savings: SavingsRate(moneyInOut: money, from: first.adding(days: -1),
                                                     through: month.lastDay, savedByAccount: ["bank": moneyIn - spent]))
    }

    private func series(_ periods: [MoneyInOutPeriod]) -> PlanMoneyInOut {
        let recorded = MoneyInOutSummary(from: "2026-07-01", through: "2026-09-30", currency: .eur,
                                         months: periods.map(\.from.yearMonth), measuredFrom: "2026-06-30")
        let series = MoneyInOutSeries(currency: .eur, grain: .months, periods: periods, recorded: recorded)
        return PlanMoneyInOut(series, from: nil, firstRecord: nil, through: "2026-09-30")
    }

    @Test func aRateBelowZeroIsntAMonthWithoutOne() throws {
        // July saves 30%, August 25%, September 5 € in and 2.000 € spent: −39.900%.
        let money = series([period("2026-07", moneyIn: 3_000, spent: 2_100),
                            period("2026-08", moneyIn: 4_000, spent: 3_000),
                            period("2026-09", moneyIn: 5, spent: 2_000)])
        let september = try #require(money.periods.last)
        #expect(money.belowZero == [september])
        // It has a rate, so it isn't a period without one.
        #expect(money.countedWithoutRate.isEmpty)
    }

    @Test func aMonthWithSpendingButNothingInHasNoRate() {
        let empty = MoneyInOutPeriod(from: "2026-07-01", through: "2026-07-31", savings: nil)
        let money = series([empty,
                            period("2026-08", moneyIn: 0, spent: 2_000),
                            period("2026-09", moneyIn: 3_000, spent: 2_100)])
        // July has nothing counted, so nothing to show; August spent with nothing in.
        #expect(money.countedWithoutRate.map(\.from) == ["2026-08-01"])
        #expect(self.money().countedWithoutRate.isEmpty)
    }

    @Test func aPeriodWithoutARateSaysWhy() {
        func savings(moneyIn: Decimal, taxes: Decimal = 0, pension: Decimal = 0) -> SavingsRate {
            let money = MoneyInOutSummary(from: "2026-08-01", through: "2026-08-31", currency: .eur,
                                          moneyIn: moneyIn, taxes: taxes, months: ["2026-08"],
                                          measuredFrom: "2026-07-31")
            return SavingsRate(moneyInOut: money, from: "2026-07-31", through: "2026-08-31",
                               pensionContributions: pension, savedByAccount: ["bank": -2_000])
        }
        #expect(savings(moneyIn: 0).noRate == .nothingCameIn)
        #expect(savings(moneyIn: -500).noRate == .lessThanNothingCameIn)
        // Pension contributions count as came in.
        #expect(savings(moneyIn: -500, pension: 400).noRate == .lessThanNothingCameIn)
        #expect(savings(moneyIn: -500, pension: 500).noRate == .nothingCameIn)
        #expect(savings(moneyIn: 3_000, taxes: 4_000).noRate == .moreTaxThanCameIn)
        #expect(savings(moneyIn: 0, taxes: 100).noRate == .moreTaxThanCameIn)
        #expect(savings(moneyIn: 3_000, taxes: 3_000).noRate == .moreTaxThanCameIn)
        // With a rate, no reason.
        #expect(savings(moneyIn: 3_000, taxes: 1_000).noRate == nil)
        #expect(MoneyInOutPeriod(from: "2026-08-01", through: "2026-08-31", savings: nil).noRate == nil)
    }

    // MARK: Markets

    @Test func marketsAreStrongFromEightPercentAndHardFromMinusFive() {
        #expect(MarketYear(markets: 8_000, start: 100_000) == .strong)
        #expect(MarketYear(markets: 7_999, start: 100_000) == .average)
        #expect(MarketYear(markets: -4_999, start: 100_000) == .average)
        #expect(MarketYear(markets: -5_000, start: 100_000) == .hard)
        #expect(MarketYear(markets: 1_000, start: 0) == nil)
    }
}
