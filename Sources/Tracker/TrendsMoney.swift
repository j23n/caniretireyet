import Foundation
import Model

// What Trends draws from money in and out and from where your money came
// from (UI.md, "In and out"; PROGRESS.md, "Trends"), over its time span. Money
// in and out is the library's, the same under every plan; the plan only
// adds reference lines (the Planner's `PlanMoneyReference`).

/// What markets did in a year, as context and not a grade: "strong" when
/// they added 8% or more of what you had going in, "hard" when they took 5%
/// or more, else "average".
public enum MarketYear: Hashable, Sendable {
    case strong
    case average
    case hard

    /// - Parameters:
    ///   - markets: what markets added over the year; negative when they took.
    ///   - start: what you had going in. `nil` when it's nothing or less.
    public init?(markets: Decimal, start: Decimal) {
        guard start > 0 else { return nil }
        let share = markets / start
        if share >= Decimal(8) / 100 {
            self = .strong
        } else if share <= -Decimal(5) / 100 {
            self = .hard
        } else {
            self = .average
        }
    }
}

/// Money in and out by month or year over Trends' span
/// (``Valuator/moneyInOutSeries(_:through:)``): what *In and out* and
/// the import's charts draw.
public struct PlanMoneyInOut: Hashable, Sendable {
    public let currency: CurrencyCode
    public let grain: PeriodGrain
    /// The periods in the span, oldest first.
    public let periods: [MoneyInOutPeriod]
    /// Where money in and out starts: the date the first value counted is
    /// measured from; `nil` without any recorded.
    public let recordedSince: CalendarDate?
    /// The months with a value counted, through the end.
    public let recordedMonths: Int
    /// Whether the span, or the history when it's all of it, reaches back
    /// before money in and out starts: the cards then say where it starts.
    public let startsInSpan: Bool
    /// The latest check-in: the last period ends there.
    public let end: CalendarDate

    /// - Parameters:
    ///   - start: where the span starts; `nil` for all of it.
    ///   - firstRecord: the first record of a plan asset, where the history
    ///     starts.
    public init(_ series: MoneyInOutSeries, from start: CalendarDate?, firstRecord: CalendarDate?,
                through end: CalendarDate) {
        currency = series.currency
        grain = series.grain
        periods = series.periods.filter { period in start.map { period.through >= $0 } ?? true }
        recordedSince = series.recorded.measuredFrom
        recordedMonths = series.recorded.months.count
        if let since = recordedSince, let reach = start ?? firstRecord {
            startsInSpan = reach < since
        } else {
            startsInSpan = false
        }
        self.end = end
    }

    private init(currency: CurrencyCode, grain: PeriodGrain, periods: [MoneyInOutPeriod],
                 recordedSince: CalendarDate?, recordedMonths: Int, startsInSpan: Bool, end: CalendarDate) {
        self.currency = currency
        self.grain = grain
        self.periods = periods
        self.recordedSince = recordedSince
        self.recordedMonths = recordedMonths
        self.startsInSpan = startsInSpan
        self.end = end
    }

    /// The periods of calendar `year` alone, as So far shows its chosen
    /// year (UI.md, "So far"): without the rates over 12 months, which reach
    /// outside it, ending at the year's last day or at ``end``, whichever
    /// comes first. It starts in the span when the year has months recorded
    /// and money in and out is recorded from later than its first day, and
    /// its months recorded are the year's.
    public func year(_ year: Int) -> PlanMoneyInOut {
        let periods = self.periods.filter { $0.from.year == year }.map { period in
            MoneyInOutPeriod(from: period.from, through: period.through, savings: period.savings)
        }
        let first = CalendarDate(year: year, month: 1, day: 1)
        let last = CalendarDate(year: year, month: 12, day: 31)
        let months = Set(periods.compactMap { $0.savings?.moneyInOut.months }.joined().filter { $0.year == year })
        let startsInSpan = !months.isEmpty && (recordedSince.flatMap { since in first.map { $0 < since } } ?? false)
        return PlanMoneyInOut(currency: currency, grain: grain, periods: periods, recordedSince: recordedSince,
                              recordedMonths: months.count, startsInSpan: startsInSpan,
                              end: last.map { min($0, end) } ?? end)
    }

    /// Whether no money in and out has been recorded: one card says how
    /// it's recorded instead.
    public var isEmpty: Bool { recordedSince == nil }

    /// The periods with money in and out counted.
    public var counted: [MoneyInOutPeriod] { periods.filter { !$0.isEmpty } }

    /// Whether `period` is the current month or year, not over yet: "so far".
    public func isSoFar(_ period: MoneyInOutPeriod) -> Bool {
        guard period == periods.last else { return false }
        switch grain {
        case .months: return !period.through.isEndOfMonth
        case .years: return !(period.through.month == 12 && period.through.day == 31)
        }
    }

    /// Whether `period`'s values cover more than it, after a skipped
    /// check-in.
    public func coversMore(_ period: MoneyInOutPeriod) -> Bool {
        period.coversMore(grain)
    }

    /// The periods with money in and out counted but no savings rate
    /// (``MoneyInOutPeriod/noRate`` says why).
    public var countedWithoutRate: [MoneyInOutPeriod] {
        periods.filter { !$0.isEmpty && $0.rate == nil }
    }

    /// The periods whose savings rate is below zero: more was spent than
    /// came in.
    public var belowZero: [MoneyInOutPeriod] {
        periods.filter { $0.rate.map { $0 < 0 } ?? false }
    }
}

/// *Where your money came from* over the span: its points, and what was put
/// in and what markets added over it.
public struct PlanMoneySources: Hashable, Sendable {
    public let currency: CurrencyCode
    public let grain: PeriodGrain
    /// The points in the span, oldest first.
    public let points: [MoneySourcesPoint]
    /// Saved over the span: from the point before it, or from nothing.
    public let saved: Decimal
    /// What markets added over the span (negative when they took).
    public let markets: Decimal
    /// The first year markets added more than you saved, when it's in the span.
    public let firstYearMarketsAddedMore: Int?
    /// Plan assets' check-ins through the end: the card needs two.
    public let checkIns: Int

    /// - Parameter start: where the span starts; `nil` for all of it.
    public init(_ sources: MoneySources, grain: PeriodGrain, from start: CalendarDate?, checkIns: Int) {
        currency = sources.currency
        self.grain = grain
        let inSpan = sources.points.filter { point in start.map { point.date >= $0 } ?? true }
        let before = start.flatMap { start in sources.points.last { $0.date < start } }
        points = inSpan
        saved = (inSpan.last?.saved ?? 0) - (before?.saved ?? 0)
        markets = (inSpan.last?.markets ?? 0) - (before?.markets ?? 0)
        if let year = sources.firstYearMarketsAddedMore, let first = inSpan.first, year >= first.date.year {
            firstYearMarketsAddedMore = year
        } else {
            firstYearMarketsAddedMore = nil
        }
        self.checkIns = checkIns
    }

    /// Whether there's enough to draw: two check-ins.
    public var hasEnoughData: Bool { checkIns >= 2 && !points.isEmpty }

    /// Whether markets ever took away more than they added: the orange gap shows.
    public var hasLoss: Bool { points.contains { $0.markets < 0 } }

    /// Today's plan assets: the 1× of the value axis while amounts are hidden.
    public var relativeBase: Double? {
        points.last(where: \.isPriced).map(\.total.doubleValue).flatMap { $0 > 0 ? $0 : nil }
    }

    /// Whether `point` is the current month or year, not over yet: "so far".
    public func isSoFar(_ point: MoneySourcesPoint) -> Bool {
        guard point == points.last else { return false }
        switch grain {
        case .months: return !point.date.isEndOfMonth
        case .years: return !(point.date.month == 12 && point.date.day == 31)
        }
    }
}
