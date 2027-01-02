import Foundation
import Model
import Tracker

/// Splitting a transaction over two categories or more, as ``SplitScreen``
/// edits it: each part's amount is typed, and the last one takes the rest.
struct SplitDraft: Hashable, Sendable {
    /// A part whose amount is typed.
    struct Part: Hashable, Identifiable, Sendable {
        let id: Int
        var category: CategoryID
        /// Without a sign; `nil` until an amount is typed.
        var amount: Decimal?
    }

    /// The bank's amount, with its sign.
    let total: Decimal
    /// All parts but the last; at least one.
    var typed: [Part]
    /// What the rest is for.
    var restCategory: CategoryID

    /// `line`'s parts, or for one that isn't split an empty part for
    /// `category`, else its own or what `month` spent the most on, and the
    /// rest for the next one in another group.
    init(_ line: BankLine, category: CategoryID? = nil, month: SpendingMonth, settings: LibrarySettings) {
        total = line.amount
        let parts = line.countedParts
        if let last = parts.last, parts.count > 1 {
            typed = parts.dropLast().enumerated().map {
                Part(id: $0.offset, category: $0.element.category, amount: abs($0.element.amount))
            }
            restCategory = last.category
        } else {
            let offered = month.spending.entries.map(\.category) + settings.visibleGroups.map(\.id)
            let first = category ?? line.category ?? offered.first ?? "shopping"
            typed = [Part(id: 0, category: first)]
            restCategory = Self.next(after: [first], offered: offered, settings: settings) ?? "health"
        }
    }

    /// The first of `offered` in a group that `used` has nothing in.
    private static func next(after used: [CategoryID], offered: [CategoryID], settings: LibrarySettings)
        -> CategoryID? {
        let groups = Set(used.map(settings.group(of:)))
        return offered.first { !groups.contains(settings.group(of: $0)) }
    }

    /// How many parts there are, the rest among them.
    var ways: Int { typed.count + 1 }

    /// What the parts typed leave, without a sign: below zero once they
    /// come to more than the payment.
    var rest: Decimal { typed.reduce(abs(total)) { $0 - ($1.amount ?? 0) } }

    mutating func add(_ settings: LibrarySettings) {
        let used = typed.map(\.category) + [restCategory]
        let category = Self.next(after: used, offered: settings.visibleGroups.map(\.id), settings: settings)
        typed.append(Part(id: (typed.map(\.id).max() ?? 0) + 1, category: category ?? used[0]))
    }

    /// Takes a part away, whose amount goes to the rest. One always stays.
    mutating func remove(_ id: Part.ID) {
        if typed.count > 1 { typed.removeAll { $0.id == id } }
    }

    /// The parts to save, the rest last; `nil` while one has nothing, or two
    /// are for the same.
    var parts: [LinePart]? {
        guard rest > 0, !isDoubled, typed.allSatisfy({ ($0.amount ?? 0) > 0 }) else { return nil }
        let sign: Decimal = total < 0 ? -1 : 1
        return typed.map { LinePart(amount: ($0.amount ?? 0) * sign, category: $0.category) }
            + [LinePart(amount: rest * sign, category: restCategory)]
    }

    private var isDoubled: Bool { Set(typed.map(\.category) + [restCategory]).count < ways }

    /// What keeps it from being split, if anything needs saying.
    var problem: String? {
        if typed.contains(where: { ($0.amount ?? 1) <= 0 }) { return "Each part needs an amount above zero." }
        if rest < 0 { return "The parts come to more than the payment." }
        if rest == 0 { return "Nothing is left for the last part." }
        return isDoubled ? "Two parts are for the same category." : nil
    }
}
