import Foundation
import Model

/// What was spent in each group of spending categories over a period, and in
/// each group's categories, from the statement lines sorted into them
/// (PROGRESS.md, "Where your money went"), in the base currency. The lines counted are those the money in and out
/// of a period counts (``Valuator/moneyInOut(from:through:accounts:)``):
/// each value's lines, after the account's value before it through its
/// own date. Only spending lines with a category count
/// (``Model/BankLine/spendingCategory``), money in lowering their
/// category's spending, as a refund does.
public struct CategorySpending: Hashable, Sendable {
    /// One group's or category's spending.
    public struct Entry: Hashable, Sendable {
        public var category: CategoryID
        /// What was spent, less what came back, in the base currency.
        public var amount: Decimal
        /// How many lines it's added up from.
        public var lines: Int

        public init(category: CategoryID, amount: Decimal, lines: Int) {
            self.category = category
            self.amount = amount
            self.lines = lines
        }
    }

    /// A line counted, with its amount spent in the base currency (money
    /// out positive), converted at the date of the value it counts in.
    public struct Line: Hashable, Sendable {
        public var line: BankLine
        public var spent: Decimal
        /// The date of the value the line counts in, which is the month
        /// it's shown in, as money in and out is.
        public var countedOn: CalendarDate
        /// The category it counts in; `nil` for one not sorted.
        public var category: CategoryID?

        /// `countedOn` is the line's own date unless it's given, and
        /// `category` its own (``Model/BankLine/spendingCategory``).
        public init(line: BankLine, spent: Decimal, countedOn: CalendarDate? = nil, category: CategoryID? = nil) {
            self.line = line
            self.spent = spent
            self.countedOn = countedOn ?? line.date
            self.category = category ?? line.spendingCategory
        }

        /// `line` as one, or one for each category it was split over
        /// (``Model/BankLine/countedParts``), which add up to `spent`.
        static func parts(of line: BankLine, spent: Decimal, countedOn: CalendarDate? = nil,
                          category: CategoryID? = nil) -> [Line] {
            let parts = line.countedParts
            guard !parts.isEmpty else {
                return [Line(line: line, spent: spent, countedOn: countedOn, category: category)]
            }
            // The last one takes what the exchange rate's rounding leaves.
            var left = spent
            return parts.enumerated().map { index, part in
                let own = index < parts.count - 1 ? spent * part.amount / line.amount : left
                left -= own
                return Line(line: line, spent: own, countedOn: countedOn, category: part.category)
            }
        }
    }

    /// The groups with lines, their categories' lines with them, the most
    /// spent first, then by ID.
    public var entries: [Entry]
    /// Each line's own category, as ``entries`` lists the groups: what
    /// ``categories(in:)`` splits a group into.
    public var categories: [Entry]
    /// Every line counted, sorted by key; one split over categories is here
    /// for each of them.
    public var lines: [Line]
    /// The accounts with a value that couldn't be converted to the base
    /// currency (an FX rate is missing), whose lines are left out. Sorted.
    public var unconverted: [AccountID]
    /// The group of each category (``Model/LibrarySettings/categoryGroups``).
    private let groups: [CategoryID: CategoryID]

    /// `groups` says which group each category belongs to; one it doesn't
    /// have is a group.
    public init(lines: [Line], unconverted: [AccountID] = [], groups: [CategoryID: CategoryID] = [:]) {
        self.groups = groups
        self.lines = lines.sorted {
            ($0.line.key, $0.category?.rawValue ?? "") < ($1.line.key, $1.category?.rawValue ?? "")
        }
        self.unconverted = unconverted
        categories = Self.entries(lines) { $0 }
        entries = Self.entries(lines) { groups[$0] ?? $0 }
    }

    /// The lines with a category added up by what `key` makes of it, the
    /// most spent first, then by ID.
    private static func entries(_ lines: [Line], by key: (CategoryID) -> CategoryID) -> [Entry] {
        var byKey: [CategoryID: Entry] = [:]
        var keys: [CategoryID: Set<BankLineKey>] = [:]
        for counted in lines {
            guard let category = counted.category.map(key) else { continue }
            byKey[category, default: Entry(category: category, amount: 0, lines: 0)].amount += counted.spent
            // Two parts of a line are one line.
            if keys[category, default: []].insert(counted.line.key).inserted { byKey[category]?.lines += 1 }
        }
        return byKey.values.sorted { ($1.amount, $0.category) < ($0.amount, $1.category) }
    }

    /// The group `category` belongs to: itself for a group.
    public func group(of category: CategoryID) -> CategoryID { groups[category] ?? category }

    /// What `group`'s spending splits into: its categories with lines, and
    /// the group itself for the lines that name only the group. They add up
    /// to the group's entry.
    public func categories(in group: CategoryID) -> [Entry] {
        categories.filter { self.group(of: $0.category) == group }
    }

    /// What the lines sorted into a category add up to.
    public var sorted: Decimal {
        entries.reduce(Decimal(0)) { $0 + $1.amount }
    }

    /// What was spent in `category`, a group with its categories; zero
    /// without lines.
    public func amount(of category: CategoryID) -> Decimal {
        (group(of: category) == category ? entries : categories).first { $0.category == category }?.amount ?? 0
    }

    /// The lines sorted into `category`, a group with its categories,
    /// newest first. One split over categories has what it spent on this
    /// one.
    public func lines(in category: CategoryID) -> [Line] {
        var found: [Line] = []
        for counted in lines {
            guard let own = counted.category, own == category || group(of: own) == category else { continue }
            if found.last?.line.key == counted.line.key {
                found[found.count - 1].spent += counted.spent
            } else {
                found.append(counted)
            }
        }
        return found.reversed()
    }

    /// The spending lines without a category, newest first: what can still
    /// be sorted.
    public var unsortedLines: [Line] {
        lines.filter { $0.category == nil && !$0.line.isRemoved }.reversed()
    }

    /// Whether no line has a category.
    public var isEmpty: Bool { entries.isEmpty }
}

extension Valuator {
    /// The spending lines of `library` that the money in and out of the
    /// values dated from `from` through `through` counts, sorted into their
    /// categories (``CategorySpending``). `accounts` limits them to those
    /// accounts, as ``moneyInOut(from:through:accounts:)`` does.
    public func categorySpending(in library: Library, from: CalendarDate, through: CalendarDate,
                                 accounts only: Set<AccountID>? = nil) -> CategorySpending {
        let counted = countedLines(in: library, from: from, through: through, accounts: only) { line, _ in
            line.statementClass == .spending
        }
        return CategorySpending(lines: counted.lines.flatMap {
            CategorySpending.Line.parts(of: $0.line, spent: -$0.amount, countedOn: $0.countedOn)
        },
                                unconverted: counted.unconverted, groups: library.settings.categoryGroups)
    }

    /// The lines `isIncluded` accepts, for their account's kind, that the
    /// money in and out of the values dated from `from` through `through`
    /// counts, none removed, each with its amount in the base currency at
    /// its value's date, and that date; and the accounts whose lines couldn't be
    /// converted, sorted.
    func countedLines(in library: Library, from: CalendarDate, through: CalendarDate, accounts only: Set<AccountID>?,
                      where isIncluded: (BankLine, AccountKind) -> Bool)
        -> (lines: [(line: BankLine, amount: Decimal, countedOn: CalendarDate)], unconverted: [AccountID]) {
        var counted: [(line: BankLine, amount: Decimal, countedOn: CalendarDate)] = []
        var unconverted: Set<AccountID> = []
        for account in accounts.values.sorted(by: { $0.id < $1.id }) where account.kind.recordsMoneyInOut {
            if let only, !only.contains(account.id) { continue }
            let lines = library.lines(for: account.id).filter { !$0.isRemoved && isIncluded($0, account.kind) }
            guard !lines.isEmpty else { continue }
            let values = valuations(for: account.id)
            for (index, valuation) in values.enumerated() where valuation.date >= from && valuation.date <= through {
                guard index > 0, valuation.moneyInOut(on: account.kind).counted != nil else { continue }
                let after = values[index - 1].date
                for line in lines where line.date > after && line.date <= valuation.date {
                    guard let amount = fx.convert(line.amount, from: account.currency, to: baseCurrency,
                                                  on: valuation.date) else {
                        unconverted.insert(account.id)
                        continue
                    }
                    counted.append((line, amount, valuation.date))
                }
            }
        }
        return (counted, unconverted.sorted())
    }

    /// ``categorySpending(in:from:through:accounts:)`` over the values
    /// `rate`'s money in and out counts: the lines its spending is made of.
    public func categorySpending(in library: Library, of rate: SavingsRate) -> CategorySpending {
        categorySpending(in: library, from: rate.moneyInOut.from, through: rate.moneyInOut.through,
                         accounts: cameInAccounts)
    }
}
