import Foundation
import Model

/// What a month looks like in the bank's lines, for a plan that still
/// stands on what was guessed (docs/UI.md, "Import", "After an import"):
/// the middle month of up to a year of whole ones, so one odd month doesn't
/// move it. In the base currency.
public struct TypicalMonth: Hashable, Sendable {
    /// The whole months it's from, oldest first.
    public var months: [YearMonth]
    public var cameIn: Decimal
    public var spent: Decimal

    public init(months: [YearMonth], cameIn: Decimal, spent: Decimal) {
        self.months = months
        self.cameIn = cameIn
        self.spent = spent
    }

    /// The most whole months read.
    static let window = 12
}

extension Library {
    /// The latest `count` whole months of the bank lines, the latest first.
    /// A file often starts or ends within a month, so the first month counts
    /// when its lines start in its first days, and the last once they reach
    /// its last ones. None without lines.
    public func wholeMonths(_ count: Int) -> [YearMonth] {
        let dates = months.values.flatMap(\.lines).filter { !$0.isRemoved }.map(\.date)
        guard let first = dates.min(), let last = dates.max() else { return [] }
        let start = first.day <= 5 ? first.yearMonth : first.yearMonth.next
        let end = last.adding(days: 5).yearMonth > last.yearMonth ? last.yearMonth : last.yearMonth.adding(months: -1)
        return (0..<count).map { end.adding(months: -$0) }.filter { $0 >= start }
    }

    /// The last month that's over and whole, to look back at: closed by a
    /// check-in, or with bank lines for all of it. Before there's one, the
    /// latest with something to show (``latestSpendingMonth(today:)``).
    public func lastWholeMonth(today: CalendarDate) -> YearMonth {
        let whole = wholeMonths(2).first { $0 < today.yearMonth }
        return [whole, latestClosedMonth].compactMap { $0 }.max() ?? latestSpendingMonth(today: today)
    }
}

extension Valuator {
    /// The typical month of `library`'s whole months
    /// (``Model/Library/wholeMonths(_:)``). `nil` without one that spent
    /// something.
    public func typicalMonth(in library: Library) -> TypicalMonth? {
        let months = library.wholeMonths(TypicalMonth.window)
        let counted = spendingMonths(months, in: library).filter { $0.recordedSpent > 0 }
        guard !counted.isEmpty else { return nil }
        return TypicalMonth(months: counted.map(\.month).sorted(),
                            cameIn: SavingPace.median(counted.map(\.recordedIn)),
                            spent: SavingPace.median(counted.map(\.recordedSpent)))
    }
}
