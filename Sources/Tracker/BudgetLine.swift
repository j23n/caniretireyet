import Foundation
import Model

/// A bank line as its month's budget counts it (``BudgetMonth/lines``).
public struct BudgetLine: Hashable, Sendable, Identifiable {
    /// What the line is to the budget, which its class alone doesn't say: a
    /// transfer to a mortgage is spent, and one to a tax pot is tax.
    public enum Kind: Hashable, Sendable {
        /// Spent, or paid back, on a category; `nil` for one not sorted. A
        /// line split over categories names the one with the most.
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
    /// What it's split into, for spending split over categories; those of
    /// the category alone in a list for one (``BudgetMonth/lines(_:)``).
    /// Empty for a line that isn't split.
    public var parts: [LinePart] = []

    /// In the account's currency, money in positive: the line's, or its
    /// ``parts``' in a list for a category.
    public var amount: Decimal { parts.isEmpty ? line.amount : parts.reduce(0) { $0 + $1.amount } }

    /// Whether it's only a part of its line, in a list for a category.
    public var isPart: Bool { amount != line.amount }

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
    /// The month's lines that `filter` shows, newest first. A list for a
    /// category has only what a split line spent on it.
    public func lines(_ filter: BudgetLineFilter) -> [BudgetLine] {
        let shown = lines.filter { shows($0, filter) }
        guard case .category(let id) = filter else { return shown }
        return shown.map { line in
            let parts = line.parts.filter { isCategory($0.category, in: id) }
            guard let largest = LinePart.largest(of: parts), parts.count < line.parts.count else { return line }
            var part = line
            part.parts = parts
            part.kind = .spent(largest.category)
            part.spent = line.spent * part.amount / line.line.amount
            return part
        }
    }

    private func isCategory(_ category: CategoryID, in id: CategoryID) -> Bool {
        category == id || spending.group(of: category) == id
    }

    private func shows(_ line: BudgetLine, _ filter: BudgetLineFilter) -> Bool {
        switch (filter, line.kind) {
        case (.all, let kind): kind != .removed
        case (.toCheck, _): line.isToCheck
        case (.notSorted, .spent(nil)), (.cameIn, .cameIn), (.cameIn, .oneOff), (.tax, .tax), (.moved, .moved),
             (.notCounted, .notCounted), (.removed, .removed): true
        case (.category(let id), .spent(let category?)):
            isCategory(category, in: id) || line.parts.contains { isCategory($0.category, in: id) }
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
