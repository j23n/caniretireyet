import Foundation
import Model

/// A bank line as its month's budget counts it (``BudgetMonth/lines``).
public struct BudgetLine: Hashable, Sendable, Identifiable {
    /// What the line is to the budget, which its class alone doesn't say: a
    /// transfer to a mortgage is spent, and one to a tax pot is tax.
    public enum Kind: Hashable, Sendable {
        /// Spent, or paid back, on a category; `nil` for one not sorted.
        case spent(CategoryID?)
        case cameIn
        case tax
        /// Moved to or from another account of yours, when it's known.
        case moved(AccountID?)
        /// Money from outside that isn't income.
        case oneOff
        /// Left out: a line you don't count, one that couldn't be converted,
        /// or a card's in a month that counts what was paid to the card.
        case notCounted
        /// Removed by you, such as a duplicate.
        case removed
    }

    public var line: BankLine
    public var kind: Kind
    /// What it adds to what was spent, in the base currency: below zero for
    /// money paid back, zero for what isn't spending.
    public var spent: Decimal

    public var id: BankLineKey { line.key }

    /// Whether it's spending that no category explains.
    public var isNotSorted: Bool { kind == .spent(nil) }
    /// Whether what it is comes from the import, and nobody has checked it.
    public var isToCheck: Bool { !line.isConfirmed && kind != .removed }
}

/// Which of a month's lines a list shows.
public enum BudgetLineFilter: Hashable, Sendable {
    /// Every line but the removed ones.
    case all
    /// What the import suggested and nobody has checked.
    case toCheck
    case notSorted
    /// Income and one-offs.
    case cameIn
    case tax
    case moved
    /// A group with its categories, or one category.
    case category(CategoryID)
    case notCounted
    case removed
}

extension BudgetMonth {
    /// The month's lines that `filter` shows, newest first.
    public func lines(_ filter: BudgetLineFilter) -> [BudgetLine] {
        lines.filter { shows($0, filter) }
    }

    private func shows(_ line: BudgetLine, _ filter: BudgetLineFilter) -> Bool {
        switch (filter, line.kind) {
        case (.all, let kind): kind != .removed
        case (.toCheck, _): line.isToCheck
        case (.notSorted, .spent(nil)), (.cameIn, .cameIn), (.cameIn, .oneOff), (.tax, .tax), (.moved, .moved),
             (.notCounted, .notCounted), (.removed, .removed): true
        case (.category(let id), .spent(let category?)): category == id || spending.group(of: category) == id
        default: false
        }
    }

    /// The filters that show something in the month, but for its groups:
    /// ``CategorySpending/entries`` has those.
    public var filters: [BudgetLineFilter] {
        [.all, .toCheck, .notSorted, .cameIn, .tax, .moved, .notCounted, .removed]
            .filter { filter in filter == .all || lines.contains { shows($0, filter) } }
    }

    /// What was spent without a category that no line says: totals typed
    /// without lines, and what left without one.
    public var spentWithoutLine: Decimal {
        lines.filter(\.isNotSorted).reduce(notSorted) { $0 - $1.spent }
    }
}
