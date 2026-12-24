import Foundation
import Model
import Tracker

/// Splitting a transaction over two categories, as ``SplitScreen`` edits
/// it: the first part's amount, and the second is the rest.
struct SplitDraft: Hashable, Sendable {
    /// The bank's amount, with its sign.
    let total: Decimal
    var first: CategoryID
    var second: CategoryID
    /// How many parts the line has now: a file can have more than the two
    /// this page makes.
    let count: Int
    /// The first part, without a sign; `nil` for something that isn't an
    /// amount.
    var amount: Decimal?

    /// The first two of `line`'s parts, or half of it for each category:
    /// its own first, and what `month` spent the most on in another group.
    init(_ line: BankLine, month: BudgetMonth, settings: LibrarySettings) {
        total = line.amount
        let parts = line.countedParts
        count = parts.count
        if parts.count > 1 {
            (first, second, amount) = (parts[0].category, parts[1].category, abs(parts[0].amount))
        } else {
            let offered = month.spending.entries.map(\.category) + settings.visibleGroups.map(\.id)
            let first = line.category ?? offered.first ?? "shopping"
            let group = settings.group(of: first)
            self.first = first
            second = offered.first { settings.group(of: $0) != group } ?? "health"
            let dial = SplitDial(total: total)
            amount = dial.amount(at: abs(total).doubleValue / 2)
        }
    }

    /// The second part, without a sign.
    var rest: Decimal? { amount.map { abs(total) - $0 } }

    /// The two parts; `nil` while they aren't both something, or are for
    /// the same.
    var parts: [LinePart]? {
        guard let amount, let rest, amount > 0, rest > 0, first != second else { return nil }
        let sign: Decimal = total < 0 ? -1 : 1
        return [LinePart(amount: amount * sign, category: first), LinePart(amount: rest * sign, category: second)]
    }

    /// What keeps it from being split, if anything needs saying.
    var problem: String? {
        guard let amount else { return nil }
        if first == second { return "Both parts are for the same category." }
        return amount <= 0 || amount >= abs(total) ? "Each part needs some of it." : nil
    }

    /// What becomes of the parts beyond two.
    var note: String? {
        count > 2 ? "It has \(count) parts now. This page makes two, so all but the first go to the second part." : nil
    }

    /// How much of the width the first part's block has: never so little
    /// that its name has no room.
    var share: Double {
        guard let amount, total != 0 else { return 0.5 }
        return min(max(amount.doubleValue / abs(total).doubleValue, 0.3), 0.7)
    }
}

/// Where the split's slider goes: round amounts between the two parts. Any
/// other is typed.
struct SplitDial: Hashable, Sendable {
    let total: Double
    let step: Decimal

    init(total: Decimal) {
        let total = abs(total)
        self.total = total.doubleValue
        step = total < 10 ? Decimal(sign: .plus, exponent: -1, significand: 1) : total < 1_000 ? 1 : 10
    }

    var range: ClosedRange<Double> { 0...max(total, 0.01) }

    func position(of amount: Decimal?) -> Double {
        min(max(amount?.doubleValue ?? 0, 0), range.upperBound)
    }

    /// The round amount nearest to `position`.
    func amount(at position: Double) -> Decimal {
        step * Decimal(Int((position / step.doubleValue).rounded()))
    }
}
