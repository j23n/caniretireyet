import Foundation
import Model

/// What was spent in each spending category over a period, from the
/// statement lines sorted into one (PROGRESS.md, "Where your money went"),
/// in the base currency. The lines counted are those the money in and out
/// of a period counts (``Valuator/moneyInOut(from:through:accounts:)``):
/// each value's lines, after the account's value before it through its
/// own date. Only spending lines with a category count
/// (``Model/BankLine/spendingCategory``), money in lowering their
/// category's spending, as a refund does.
public struct CategorySpending: Hashable, Sendable {
    /// One category's spending.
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

        /// `countedOn` is the line's own date unless it's given.
        public init(line: BankLine, spent: Decimal, countedOn: CalendarDate? = nil) {
            self.line = line
            self.spent = spent
            self.countedOn = countedOn ?? line.date
        }
    }

    /// The categories with lines, the most spent first, then by ID.
    public var entries: [Entry]
    /// Every line counted, sorted by key.
    public var lines: [Line]
    /// The accounts with a value that couldn't be converted to the base
    /// currency (an FX rate is missing), whose lines are left out. Sorted.
    public var unconverted: [AccountID]

    public init(lines: [Line], unconverted: [AccountID] = []) {
        self.lines = lines.sorted { $0.line.key < $1.line.key }
        self.unconverted = unconverted
        var byCategory: [CategoryID: Entry] = [:]
        for counted in lines {
            guard let category = counted.line.spendingCategory else { continue }
            byCategory[category, default: Entry(category: category, amount: 0, lines: 0)].amount += counted.spent
            byCategory[category]?.lines += 1
        }
        entries = byCategory.values.sorted { ($1.amount, $0.category) < ($0.amount, $1.category) }
    }

    /// What the lines sorted into a category add up to.
    public var sorted: Decimal {
        entries.reduce(Decimal(0)) { $0 + $1.amount }
    }

    /// What was spent in `category`; zero without lines.
    public func amount(of category: CategoryID) -> Decimal {
        entries.first { $0.category == category }?.amount ?? 0
    }

    /// The lines sorted into `category`, newest first.
    public func lines(in category: CategoryID) -> [Line] {
        lines.filter { $0.line.spendingCategory == category }.reversed()
    }

    /// The spending lines without a category, newest first: what can still
    /// be sorted.
    public var unsortedLines: [Line] {
        lines.filter { $0.line.statementClass == .spending && !$0.line.isRemoved && $0.line.category == nil }
            .reversed()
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
        return CategorySpending(lines: counted.lines.map {
            CategorySpending.Line(line: $0.line, spent: -$0.amount, countedOn: $0.countedOn)
        },
                                unconverted: counted.unconverted)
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
