import Foundation
import Model

/// A calendar month of the accounts on budget (PROGRESS.md, "The budget
/// month"): what came in, what went out by group of categories, and what
/// was kept, counted from the bank lines' own dates. In the base currency.
///
/// It answers "where did November go?", and isn't the savings rate
/// (``SavingsRate``), which is worked out from every account's balances
/// between two check-ins.
public struct BudgetMonth: Hashable, Sendable {
    /// Money moved from the accounts on budget to another account of yours.
    public struct Move: Hashable, Sendable {
        /// The account off budget; `nil` when no line says which.
        public var account: AccountID?
        /// What moved to it, less what came back.
        public var amount: Decimal

        public init(account: AccountID?, amount: Decimal) {
            self.account = account
            self.amount = amount
        }
    }

    public var month: YearMonth
    /// The currency of the amounts: the library's base currency.
    public var currency: CurrencyCode
    /// The accounts counted, sorted.
    public var accounts: [AccountID]
    /// What came in: income and interest, from lines and from totals typed
    /// without them.
    public var recordedIn: Decimal
    /// What was spent, less what came back. Payments to a loan, a mortgage
    /// or a card are in it.
    public var recordedSpent: Decimal
    /// Tax paid, less refunds, and what was set aside in tax pots off budget.
    public var tax: Decimal
    /// Money from outside that is neither income nor spending, such as an
    /// inheritance: in neither ``cameIn`` nor ``kept``.
    public var oneOffs: Decimal
    /// The spending lines dated in the month, by group and category.
    public var spending: CategorySpending
    /// What balances changed by beyond what the lines explain: below zero,
    /// money left without a line.
    public var unexplained: Decimal
    /// What moved off budget, the largest first; none that came to nothing.
    public var moves: [Move]
    /// The accounts with an amount that couldn't be converted to the base
    /// currency, which is left out. Sorted.
    public var unconverted: [AccountID]
    /// The accounts whose balance changed in the month with nothing recorded
    /// that says why: no lines, and no money in and out typed. Sorted.
    public var unrecorded: [AccountID]

    /// What came in, with what balances rose by unexplained, which has no
    /// line that says what it was.
    public var cameIn: Decimal { recordedIn + max(unexplained, 0) }

    /// What was spent, with what left the balances unexplained.
    public var spent: Decimal { recordedSpent + max(-unexplained, 0) }

    /// What went out: ``spent`` and ``tax``.
    public var wentOut: Decimal { spent + tax }

    /// What was kept: what came in less what went out, whether it's still
    /// in the accounts on budget or was moved off budget (``moves``).
    /// Below zero, more went out than came in.
    public var kept: Decimal { cameIn - wentOut }

    /// What was spent that no category explains: lines not sorted, totals
    /// typed without lines, and what left without a line. Below zero when
    /// the lines sorted add up to more than the total typed.
    public var notSorted: Decimal { spent - spending.sorted }

    /// Whether nothing is recorded in the month.
    public var isEmpty: Bool {
        recordedIn == 0 && recordedSpent == 0 && tax == 0 && oneOffs == 0 && unexplained == 0 && moves.isEmpty
            && spending.lines.isEmpty
    }

    /// The months that a balance recorded on `through`, after one on `from`,
    /// speaks for, where its lines don't: each month whose 16th is in the
    /// days between, so a check-in a few days into the next month still
    /// closes the month before, and one that skips a month covers both.
    /// Days without a 16th belong to the month most of them are in.
    static func months(after from: CalendarDate, through: CalendarDate) -> [YearMonth] {
        guard from < through else { return [through.yearMonth] }
        var held: [YearMonth] = []
        var month = from.yearMonth
        while month <= through.yearMonth {
            let middle = month.firstDay.adding(days: 15)
            if middle > from && middle <= through { held.append(month) }
            month = month.next
        }
        guard held.isEmpty else { return held }
        let first = from.yearMonth
        guard first != through.yearMonth else { return [first] }
        return [from.days(to: first.lastDay) > through.day ? first : through.yearMonth]
    }
}

extension Valuator {
    /// What the accounts on budget did in a calendar month of `library`
    /// (``BudgetMonth``).
    ///
    /// Lines count on their own dates, converted at that day's rate. What a
    /// value records beyond its lines (``Model/Valuation/moneyInOut(on:)``)
    /// counts in the months its days cover
    /// (``BudgetMonth/months(after:through:)``), in equal parts, and so does
    /// what its balance changed by that nothing explains. A closed month
    /// keeps the accounts it was closed with
    /// (``Model/Library/closedBudget(for:)``).
    public func budgetMonth(_ month: YearMonth, in library: Library) -> BudgetMonth {
        let closed = library.closedBudget(for: month).map { Set($0.accounts) }
        let counted = accounts.values
            .filter { $0.kind.recordsMoneyInOut && $0.valuationMode == .balance && closed?.contains($0.id) ?? $0.isOnBudget }
            .sorted { $0.id < $1.id }
        var sums = BudgetSums(counted: Set(counted.map(\.id)))
        for account in counted {
            let lines = library.lines(for: account.id).filter { !$0.isRemoved }
            for line in lines where line.date.yearMonth == month {
                guard let quote = fx.quote(from: account.currency, to: baseCurrency, on: line.date) else {
                    sums.unconverted.insert(account.id)
                    continue
                }
                add(line, of: account, at: quote, to: &sums)
            }
            addValues(of: account, lines: lines, month: month, to: &sums)
        }
        sums.settleWithin()
        let moves = sums.moves.filter { $0.value != 0 }.map { BudgetMonth.Move(account: $0.key, amount: $0.value) }
            .sorted { ($1.amount, $0.account?.rawValue ?? "") < ($0.amount, $1.account?.rawValue ?? "") }
        return BudgetMonth(
            month: month, currency: baseCurrency, accounts: counted.map(\.id), recordedIn: sums.cameIn,
            recordedSpent: sums.spent, tax: sums.tax, oneOffs: sums.oneOffs,
            spending: CategorySpending(lines: sums.lines, unconverted: sums.unconverted.sorted(),
                                       groups: library.settings.categoryGroups),
            unexplained: sums.unexplained, moves: moves, unconverted: sums.unconverted.sorted(),
            unrecorded: sums.unrecorded.sorted())
    }

    /// Adds one line of the month.
    private func add(_ line: BankLine, of account: Account, at quote: FXQuote, to sums: inout BudgetSums) {
        if line.statementClass == .transfer {
            let amount = quote.convert(-line.amount)
            if let other = line.otherAccount, sums.counted.contains(other) {
                sums.within[other, default: 0] += amount
                return
            }
            switch line.otherAccount.flatMap({ accounts[$0] })?.kind {
            case .taxPot?: sums.tax += amount
            case let kind? where kind.isLiability && (amount > 0 || kind == .creditCard):
                // Paying a debt off is what the month's money went to. Money a loan brings in isn't came in,
                // so it's a move, like money taken from savings; what a card sends back was spent before.
                sums.spent += amount
                sums.lines.append(.init(line: line, spent: amount,
                                        category: line.category ?? (kind == .mortgage ? "rent" : nil)))
            default: sums.moves[line.otherAccount, default: 0] += amount
            }
            return
        }
        sums.add(line.amounts(recordsInterest: false), of: account.kind, at: quote)
        if line.statementClass == .spending && account.kind != .taxPot {
            sums.lines.append(.init(line: line, spent: quote.convert(-line.amount)))
        }
    }

    /// Adds the month's part of what the account's values say beyond its
    /// lines.
    private func addValues(of account: Account, lines: [BankLine], month: YearMonth, to sums: inout BudgetSums) {
        let values = valuations(for: account.id)
        for (previous, value) in zip(values, values.dropFirst()) {
            let months = BudgetMonth.months(after: previous.date, through: value.date)
            guard let position = months.firstIndex(of: month) else { continue }
            let inside = lines.filter { $0.date > previous.date && $0.date <= value.date }
            let total = inside.reduce(Decimal(0)) { $0 + $1.amount }
            let change = previous.amountForLines.flatMap { before in value.amountForLines.map { $0 - before } }
            // Lines that lead to the balance say everything.
            if !inside.isEmpty && change == total { continue }

            var beyond = LineAmounts()
            var unexplained = change.map { $0 - total } ?? 0
            if let counted = value.moneyInOut(on: account.kind).counted {
                let own = inside.reduce(LineAmounts()) { $0 + $1.amounts(recordsInterest: false) }
                let interest = account.kind.recordsInterest ? value.interest ?? 0 : 0
                beyond = LineAmounts(moneyIn: counted.moneyIn + interest - own.moneyIn,
                                     moneyOut: counted.moneyOut - own.moneyOut, oneOff: counted.oneOff - own.oneOff,
                                     tax: account.kind == .taxPot ? 0 : counted.tax - own.tax)
                if change != nil { unexplained -= beyond.moneyIn - beyond.moneyOut + beyond.oneOff }
            } else if inside.isEmpty {
                if let change, change != 0 { sums.unrecorded.insert(account.id) }
                continue
            }
            guard let quote = fx.quote(from: account.currency, to: baseCurrency, on: value.date) else {
                sums.unconverted.insert(account.id)
                continue
            }
            func part(_ amount: Decimal) -> Decimal {
                let each = (amount / Decimal(months.count)).rounded(scale: 2)
                return position < months.count - 1 ? each : amount - each * Decimal(months.count - 1)
            }
            sums.add(LineAmounts(moneyIn: part(beyond.moneyIn), moneyOut: part(beyond.moneyOut),
                                 oneOff: part(beyond.oneOff), tax: part(beyond.tax)), of: account.kind, at: quote)
            if inside.isEmpty {
                // Typed totals leave out what moved between your accounts, so the rest is that.
                sums.unnamed[account.id, default: 0] -= quote.convert(part(unexplained))
            } else {
                sums.unexplained += quote.convert(part(unexplained))
            }
        }
    }
}

/// What ``Valuator/budgetMonth(_:in:)`` adds up, in the base currency.
private struct BudgetSums {
    /// The accounts counted: a move between two of them is nothing.
    var counted: Set<AccountID>
    var cameIn: Decimal = 0
    var spent: Decimal = 0
    var tax: Decimal = 0
    var oneOffs: Decimal = 0
    var unexplained: Decimal = 0
    var moves: [AccountID?: Decimal] = [:]
    /// What lines moved to each account counted, less what came from it.
    var within: [AccountID: Decimal] = [:]
    /// What moved from each account whose totals were typed, less what came
    /// to it: no line names the other side.
    var unnamed: [AccountID: Decimal] = [:]
    var lines: [CategorySpending.Line] = []
    var unconverted: Set<AccountID> = []
    var unrecorded: Set<AccountID> = []

    /// Adds what moved from the accounts whose totals were typed to the
    /// moves that name no account, less what other accounts' lines say
    /// moved between accounts counted.
    mutating func settleWithin() {
        for (account, amount) in unnamed {
            moves[nil, default: 0] += amount + within[account, default: 0]
        }
    }

    /// Adds money in and out of an account of `kind`. What leaves a tax pot
    /// is tax, and money that comes into it from outside is tax paid back.
    mutating func add(_ amounts: LineAmounts, of kind: AccountKind, at quote: FXQuote) {
        if kind == .taxPot {
            tax += quote.convert(amounts.moneyOut - amounts.moneyIn)
        } else {
            cameIn += quote.convert(amounts.moneyIn)
            spent += quote.convert(amounts.moneyOut - amounts.tax)
            tax += quote.convert(amounts.tax)
        }
        oneOffs += quote.convert(amounts.oneOff)
    }
}
