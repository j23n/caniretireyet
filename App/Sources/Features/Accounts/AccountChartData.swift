import Foundation
import Model
import Tracker

/// An account's chart over a span (UI.md, "Account detail"): its value, or
/// what's left of a debt, and under it what was put in, so what lies between
/// them is what it grew by.
struct AccountChartData: Hashable, Sendable {
    /// What the line under the value is.
    enum Comparison: Hashable, Sendable {
        /// The cost of what's held, with the cash: an account that records trades.
        case paid
        /// Where the span started, with what was put in since: a pension or
        /// another account whose values say it.
        case withoutMarkets
        /// The same for savings.
        case withoutInterest

        /// The line's label.
        var words: String {
            switch self {
            case .paid: "what you paid"
            case .withoutMarkets: "without markets"
            case .withoutInterest: "without interest"
            }
        }

        /// Whether its line starts where the value does, so the chart
        /// needn't start at zero.
        var startsAtTheValue: Bool { self != .paid }
    }

    /// Oldest first, in the account's currency. A point that couldn't be
    /// valued is incomplete: a gap, never a zero.
    var points: [ChartPoint]
    /// The line under the value, on the same dates; empty without one.
    var basis: [ChartPoint] = []
    var comparison: Comparison?
    /// Whether each point is a value of its own, few enough to mark.
    var marksPoints = false
    /// Where the chart ends: the day the page reports on for an account that
    /// needs a new value, so what's missing shows, else its last point.
    var end: Date
    /// The spans that show more than the one before them.
    var ranges: [HistoryRange]

    /// The spans the page offers.
    static let offered: [HistoryRange] = [.oneYear, .threeYears, .all]

    init(_ data: AccountDetailData, valuator: Valuator, range: HistoryRange) {
        let account = data.account
        // A balance is known on its values' days alone: a line between those reads truer than steps.
        let isOnItsValues = !account.recordsTrades && account.depreciation == nil
            && data.valuations.allSatisfy { $0.valuation.balance != nil }
        let all: [SeriesPoint] = isOnItsValues
            ? data.valuations.reversed().filter { $0.valuation.date <= data.date }.compactMap { row in
                row.amount.map { SeriesPoint(date: row.valuation.date, value: $0) }
            }
            : valuator.series(of: account.id, in: .account, through: data.date)
        let last = all.last?.date ?? data.date
        func start(_ range: HistoryRange) -> CalendarDate? { range.years.map { last.adding(years: -$0) } }

        var ranges: [HistoryRange] = []
        for option in Self.offered {
            // One that starts before the first point shows all there is: the ones after it add nothing.
            ranges.append(option)
            if let from = start(option), let first = all.first, first.date >= from { break }
        }
        self.ranges = ranges
        let shown = start(range).map { from in all.filter { $0.date >= from } } ?? all
        points = shown.map { point in
            ChartPoint(date: point.date.dateValue, value: (data.isOwed ? -point.value : point.value).doubleValue,
                       isComplete: point.isComplete)
        }
        marksPoints = isOnItsValues && shown.count <= 8
        end = max(last, data.stale == nil ? last : data.date).dateValue

        let line: [SeriesPoint]
        if account.recordsTrades {
            line = shown.compactMap { point in
                valuator.paid(for: account.id, on: point.date).map { SeriesPoint(date: point.date, value: $0) }
            }
            comparison = .paid
        } else if !data.isOwed, account.asksForSaved || account.kind.recordsInterest, account.kind != .property {
            line = valuator.worthWithoutGrowth(of: account.id, on: shown.map(\.date))
            comparison = account.kind.recordsInterest ? .withoutInterest : .withoutMarkets
        } else {
            line = []
        }
        // Half a line would read as a fall, and one on the value says nothing.
        if line.count == shown.count, line.count > 1, zip(line, shown).contains(where: { $0.value != $1.value }) {
            basis = line.chartPoints
        } else {
            comparison = nil
        }
    }

    /// What was paid, or the worth without markets, on a point's day.
    func basis(on date: Date) -> Double? { basis.first { $0.date == date }?.value }
}
