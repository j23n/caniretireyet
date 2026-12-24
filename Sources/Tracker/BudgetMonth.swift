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
    /// The accounts counted that were open in the month, sorted.
    public var accounts: [AccountID]
    /// What came in: income and interest, from lines and from totals typed
    /// without them.
    public var recordedIn: Decimal
    /// What was spent, less what came back. Payments to a loan or a mortgage
    /// are in it, and to a card in ``cardsByPayment`` or in its first month
    /// with lines after a missing statement.
    public var recordedSpent: Decimal
    /// Tax paid, less refunds, and what was set aside in tax pots off budget.
    public var tax: Decimal
    /// Money from outside that is neither income nor spending, such as an
    /// inheritance: in neither ``cameIn`` nor ``kept``.
    public var oneOffs: Decimal
    /// The spending lines dated in the month, by group and category.
    public var spending: CategorySpending
    /// Every line of the accounts counted that's dated in the month, the
    /// removed ones too, with what it counts as. Newest first.
    public var lines: [BudgetLine]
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
    /// The cards on budget whose lines don't cover the month, so what was
    /// paid to them is their spending. Sorted.
    public var cardsByPayment: [AccountID]
    /// The cards on budget whose lines end with the month before. What was
    /// paid to them is that month's bill, which their lines counted, and
    /// what was bought with them isn't known yet. Sorted.
    public var cardsWaiting: [AccountID]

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
    public static func months(after from: CalendarDate, through: CalendarDate) -> [YearMonth] {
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

extension BudgetMonth {
    /// The last month a check-in on `through` closes, when the one before
    /// was on `from`: with its 16th between the two. `nil` when they're too
    /// close together, such as a value recorded a few days later.
    public static func closed(after from: CalendarDate, through: CalendarDate) -> YearMonth? {
        months(after: from, through: through).last { month in
            let middle = month.firstDay.adding(days: 15)
            return middle > from && middle <= through
        }
    }
}

extension Library {
    /// The latest month closed by a check-in: with its 16th between two of
    /// them, so a value recorded early in a month doesn't close it. `nil`
    /// before the second check-in.
    public var latestClosedMonth: YearMonth? {
        let dates = checkInDates
        for (before, last) in zip(dates, dates.dropFirst()).reversed() {
            if let closed = BudgetMonth.closed(after: before, through: last) { return closed }
        }
        return nil
    }

    /// The month the budget screens open on: the latest one with something
    /// to show, closed by a check-in or with lines, and none after `today`'s.
    public func latestBudgetMonth(today: CalendarDate) -> YearMonth {
        let lines = months.values.flatMap(\.lines).filter { !$0.isRemoved && $0.date <= today }.map(\.date).max()
        return min(today.yearMonth, [latestClosedMonth, lines?.yearMonth].compactMap { $0 }.max() ?? today.yearMonth)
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
    /// what its balance changed by that nothing explains. A card counts by
    /// its lines in the months they cover, else by its payments
    /// (``CardLines``). A closed month keeps the accounts it was closed with
    /// (``Model/Library/closedBudget(for:)``).
    public func budgetMonth(_ month: YearMonth, in library: Library) -> BudgetMonth {
        let counted = budgetAccounts(for: month, in: library)
        return budgetMonth(month, records: BudgetRecords(accounts: counted, in: library), in: library)
    }

    /// Several months of `library` (``budgetMonth(_:in:)``), in the order
    /// given, which reads the lines and the balances once.
    public func budgetMonths(_ months: [YearMonth], in library: Library) -> [BudgetMonth] {
        var records: [[AccountID]: BudgetRecords] = [:]
        return months.map { month in
            let counted = budgetAccounts(for: month, in: library)
            let ids = counted.map(\.id)
            let found = records[ids] ?? BudgetRecords(accounts: counted, in: library)
            records[ids] = found
            return budgetMonth(month, records: found, in: library)
        }
    }

    /// The accounts `month` counts, sorted by ID.
    private func budgetAccounts(for month: YearMonth, in library: Library) -> [Account] {
        let closed = library.closedBudget(for: month).map { Set($0.accounts) }
        return accounts.values
            .filter(\.kind.keepsBankLines)
            .filter { $0.valuationMode == .balance && closed?.contains($0.id) ?? $0.isOnBudget }
            .sorted { $0.id < $1.id }
    }

    private func budgetMonth(_ month: YearMonth, records: BudgetRecords, in library: Library) -> BudgetMonth {
        let (counted, cards) = (records.accounts, records.cards)
        var sums = BudgetSums(counted: Set(counted.map(\.id)))
        for account in counted {
            let lines = records.lines[account.id]?[month] ?? []
            if account.kind == .creditCard && !cards.counts(account.id, in: month) {
                sums.budgetLines += lines.map {
                    BudgetLine(line: $0, kind: $0.isRemoved ? .removed : .notCounted, spent: 0)
                }
                if account.isOpen(onAnyDayFrom: month.firstDay, through: month.lastDay) {
                    if cards.settles(account.id, in: month) {
                        sums.cardsWaiting.append(account.id)
                    } else {
                        sums.cardsByPayment.append(account.id)
                    }
                }
                continue
            }
            for line in lines {
                guard !line.isRemoved else {
                    sums.budgetLines.append(BudgetLine(line: line, kind: .removed, spent: 0))
                    continue
                }
                guard let quote = fx.quote(from: account.currency, to: baseCurrency, on: line.date) else {
                    sums.unconverted.insert(account.id)
                    sums.budgetLines.append(BudgetLine(line: line, kind: .notCounted, spent: 0))
                    continue
                }
                let kind = add(line, of: account, at: quote, cards: cards, to: &sums)
                let isSpent = if case .spent = kind { true } else { false }
                sums.budgetLines.append(BudgetLine(line: line, kind: kind,
                                                   spent: isSpent ? quote.convert(-line.amount) : 0,
                                                   parts: isSpent ? line.countedParts : []))
            }
            addValues(of: account, records.stretches[account.id] ?? [], month: month, cards: cards, to: &sums)
        }
        sums.settleWithin()
        let moves = sums.moves.filter { $0.value != 0 }.map { BudgetMonth.Move(account: $0.key, amount: $0.value) }
            .sorted { ($1.amount, $0.account?.rawValue ?? "") < ($0.amount, $1.account?.rawValue ?? "") }
        return BudgetMonth(
            month: month, currency: baseCurrency,
            accounts: counted.filter { $0.isOpen(onAnyDayFrom: month.firstDay, through: month.lastDay) }.map(\.id),
            recordedIn: sums.cameIn, recordedSpent: sums.spent, tax: sums.tax, oneOffs: sums.oneOffs,
            spending: CategorySpending(lines: sums.lines, unconverted: sums.unconverted.sorted(),
                                       groups: library.settings.categoryGroups),
            lines: sums.budgetLines.sorted { $1.line.key < $0.line.key }, unexplained: sums.unexplained,
            moves: moves, unconverted: sums.unconverted.sorted(),
            unrecorded: sums.unrecorded.sorted(), cardsByPayment: sums.cardsByPayment,
            cardsWaiting: sums.cardsWaiting)
    }

    /// Adds one line of the month, and says what it counts as.
    private func add(_ line: BankLine, of account: Account, at quote: FXQuote, cards: CardLines,
                     to sums: inout BudgetSums) -> BudgetLine.Kind {
        let isMove = line.statementClass == .transfer || line.statementClass == .spending
        let other = (cards.payments[line.key] ?? line.otherAccount).flatMap { accounts[$0] }
        // The card's own lines are the spending, so paying it is a move between accounts on budget.
        if isMove, let other, cards.settles(other.id, in: line.date.yearMonth) { return .moved(other.id) }
        let amount = quote.convert(-line.amount)
        if isMove, let kind = other?.kind, kind.isLiability && (amount > 0 || kind == .creditCard) {
            // Paying a debt off is what the month's money went to. Money a loan brings in isn't came in, so
            // it's a move, like money taken from savings; what a card sends back was spent before.
            let category = line.category ?? (kind == .mortgage ? "rent" : nil)
            sums.spent += amount
            sums.lines += CategorySpending.Line.parts(of: line, spent: amount, category: category)
            return .spent(category)
        }
        if line.statementClass == .transfer {
            if cards.received.contains(line.key) { return .moved(line.otherAccount) }
            if let other = line.otherAccount, sums.counted.contains(other) {
                sums.within[other, default: 0] += amount
            } else if other?.kind == .taxPot {
                sums.tax += amount
                return .tax
            } else {
                sums.moves[line.otherAccount, default: 0] += amount
            }
            return .moved(line.otherAccount)
        }
        sums.add(line.amounts(recordsInterest: false), of: account.kind, at: quote)
        if line.statementClass == .spending && account.kind != .taxPot {
            sums.lines += CategorySpending.Line.parts(of: line, spent: quote.convert(-line.amount))
        }
        return switch line.statementClass {
        case .income, .interest, .oneOff, .spending:
            // What leaves a tax pot is tax, and money that leaves as income or a one-off is spent.
            if account.kind == .taxPot {
                line.statementClass == .oneOff && line.amount > 0 ? .oneOff : .tax
            } else if line.statementClass == .spending || line.amount < 0 {
                .spent(line.spendingCategory)
            } else {
                line.statementClass == .oneOff ? .oneOff : .cameIn
            }
        case .tax: .tax
        default: .notCounted
        }
    }

    /// Adds the month's part of what the account's values say beyond its
    /// lines.
    private func addValues(of account: Account, _ stretches: [ValueStretch], month: YearMonth, cards: CardLines,
                           to sums: inout BudgetSums) {
        for stretch in stretches {
            let value = stretch.value
            let months = BudgetMonth.months(after: stretch.previous.date, through: value.date)
            guard let position = months.firstIndex(of: month) else { continue }
            if account.kind == .creditCard, !months.allSatisfy({ cards.counts(account.id, in: $0) }) { continue }
            if stretch.isUnrecorded {
                sums.unrecorded.insert(account.id)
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
            let beyond = stretch.beyond
            // Typed totals count a card's payment, whose purchases the card's lines have.
            let moneyOut = beyond.moneyOut - (cards.inTotals[value.key] ?? 0)
            sums.add(LineAmounts(moneyIn: part(beyond.moneyIn), moneyOut: part(moneyOut),
                                 oneOff: part(beyond.oneOff), tax: part(beyond.tax)), of: account.kind, at: quote)
            if stretch.hasLines || account.kind == .creditCard {
                sums.unexplained += quote.convert(part(stretch.unexplained))
            } else {
                // Typed totals leave out what moved between your accounts, so the rest is that.
                sums.unnamed[account.id, default: 0] -= quote.convert(part(stretch.unexplained))
            }
        }
    }
}

/// What the budget months of a set of accounts are counted from, which
/// doesn't depend on the month.
private struct BudgetRecords {
    var accounts: [Account]
    var cards: CardLines
    /// Each account's bank lines by the month of their date.
    var lines: [AccountID: [YearMonth: [BankLine]]] = [:]
    var stretches: [AccountID: [ValueStretch]] = [:]

    init(accounts: [Account], in library: Library) {
        self.accounts = accounts
        cards = CardLines(accounts: accounts, in: library)
        for account in accounts {
            lines[account.id] = Dictionary(grouping: library.lines(for: account.id), by: \.date.yearMonth)
            stretches[account.id] = library.valueStretches(of: account)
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
    var budgetLines: [BudgetLine] = []
    var unconverted: Set<AccountID> = []
    var unrecorded: Set<AccountID> = []
    var cardsByPayment: [AccountID] = []
    var cardsWaiting: [AccountID] = []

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
