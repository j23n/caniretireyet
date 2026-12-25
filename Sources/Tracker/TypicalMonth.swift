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

extension Valuator {
    /// The typical month of `library`'s bank lines. A file often starts or
    /// ends within a month, so the first month counts when its lines start
    /// in its first days, and the last once they reach its last ones.
    /// `nil` without a whole month that spent something.
    public func typicalMonth(in library: Library) -> TypicalMonth? {
        let dates = library.months.values.flatMap(\.lines).filter { !$0.isRemoved }.map(\.date)
        guard let first = dates.min(), let last = dates.max() else { return nil }
        let start = first.day <= 5 ? first.yearMonth : first.yearMonth.next
        let end = last.adding(days: 5).yearMonth > last.yearMonth ? last.yearMonth : last.yearMonth.adding(months: -1)
        guard start <= end else { return nil }
        var months: [YearMonth] = []
        var month = end
        while month >= start, months.count < TypicalMonth.window {
            months.append(month)
            month = month.adding(months: -1)
        }
        let counted = budgetMonths(months, in: library).filter { $0.recordedSpent > 0 }
        guard !counted.isEmpty else { return nil }
        return TypicalMonth(months: counted.map(\.month).sorted(),
                            cameIn: SavingPace.median(counted.map(\.recordedIn)),
                            spent: SavingPace.median(counted.map(\.recordedSpent)))
    }
}
