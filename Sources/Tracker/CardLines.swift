import Foundation
import Model

/// How the credit cards that count in Spending count in a month (PROGRESS.md,
/// "Credit cards"): by their own lines in the months those cover in full,
/// and by the payments from the bank in every other month. The first month
/// with lines after a missing statement counts by both, since its payment is
/// the bill for the month without lines.
struct CardLines {
    /// The months in which a card's lines are its spending.
    private(set) var covered: [AccountID: Set<YearMonth>] = [:]
    /// The bank lines that pay a card, and which one.
    private(set) var payments: [BankLineKey: AccountID] = [:]
    /// The payments cards received that come out of a bank account's typed
    /// totals, because the card's lines have their purchases, by the value
    /// that holds them, in the account's currency.
    private(set) var inTotals: [ValuationKey: Decimal] = [:]
    /// The cards' lines of payments received that a bank line or a typed
    /// total has too.
    private(set) var received: Set<BankLineKey> = []

    /// How many days apart the two sides of a payment can be booked, and
    /// how many when the card's line says which account paid it.
    private static let days = 4, namedDays = 10

    /// - Parameter accounts: the accounts counted, by ID, cards among them.
    init(accounts: [Account], in library: Library) {
        let cards = accounts.filter { $0.kind == .creditCard }
        guard !cards.isEmpty else { return }
        let banks = accounts.filter { $0.kind != .creditCard }
        for card in cards { covered[card.id] = Self.coveredMonths(of: card.id, in: library) }
        let currencies = Dictionary(accounts.map { ($0.id, $0.currency) }, uniquingKeysWith: { first, _ in first })

        // A payment a bank line names, then those of the same amount, the nearest in date first. A line with a
        // category bought something, so it's a payment only when it says so.
        var outgoing: [BankLine] = []
        for bank in banks {
            for line in library.lines(for: bank.id) where !line.isRemoved && line.amount < 0
                && (line.statementClass == .spending || line.statementClass == .transfer) {
                if let other = line.otherAccount {
                    guard cards.contains(where: { $0.id == other }) else { continue }
                    payments[line.key] = other
                } else if line.category != nil {
                    continue
                }
                outgoing.append(line)
            }
        }
        let byAmount = Dictionary(grouping: outgoing) { -$0.amount }
        let incoming = cards.flatMap { library.lines(for: $0.id) }
            .filter { !$0.isRemoved && $0.amount > 0 && $0.statementClass == .transfer }
        var pairs: [(isNamed: Bool, days: Int, out: BankLine, into: BankLine)] = []
        for into in incoming {
            for out in byAmount[into.amount] ?? [] where currencies[out.account] == currencies[into.account] {
                if let paid = payments[out.key], paid != into.account { continue }
                if let from = into.otherAccount, from != out.account { continue }
                let isNamed = into.otherAccount != nil || payments[out.key] != nil
                let days = abs(out.date.days(to: into.date))
                if days <= (isNamed ? Self.namedDays : Self.days) { pairs.append((isNamed, days, out, into)) }
            }
        }
        var used: Set<BankLineKey> = []
        for pair in pairs.sorted(by: { ($0.isNamed ? 0 : 1, $0.days, $0.out.key, $0.into.key)
            < ($1.isNamed ? 0 : 1, $1.days, $1.out.key, $1.into.key) })
        where !used.contains(pair.out.key) && !received.contains(pair.into.key) {
            used.insert(pair.out.key)
            received.insert(pair.into.key)
            payments[pair.out.key] = pair.into.account
        }

        // The rest may be part of a total typed for the bank account, which counts them as spent.
        var left: [ValuationKey: Decimal] = [:]
        let stretches = banks.filter(\.kind.hasStatements).flatMap { bank in
            library.valueStretches(of: bank).filter { $0.beyond.moneyOut > 0 }
        }
        for stretch in stretches { left[stretch.value.key] = stretch.beyond.moneyOut }
        for into in incoming.sorted(by: { $0.key < $1.key })
        where !received.contains(into.key) && counts(into.account, in: into.date.yearMonth) {
            let holding = stretches.first { stretch in
                let bank = stretch.value.account
                return stretch.previous.date < into.date && into.date <= stretch.value.date
                    && currencies[bank] == currencies[into.account] && into.otherAccount.map { $0 == bank } ?? true
                    && left[stretch.value.key, default: 0] >= into.amount
            }
            guard let key = holding?.value.key else { continue }
            left[key, default: 0] -= into.amount
            // The bill for a month without lines stays spent.
            if settles(into.account, in: into.date.yearMonth) { inTotals[key, default: 0] += into.amount }
            received.insert(into.key)
        }
    }

    /// Whether `card`'s lines are its spending in `month`.
    func counts(_ card: AccountID, in month: YearMonth) -> Bool {
        covered[card]?.contains(month) ?? false
    }

    /// Whether paying `card` in `month` is nothing. The payment is the bill
    /// for the month before, so it's nothing when that month's lines were
    /// the spending. In the first month with lines it's nothing too, so that
    /// month doesn't show two months' purchases.
    func settles(_ card: AccountID, in month: YearMonth) -> Bool {
        counts(card, in: month.previous) || (counts(card, in: month) && covered[card]?.min() == month)
    }

    /// The months a card's lines cover in full: from the month after the
    /// first line's, or that month when the lines lead from a balance before
    /// it, each month with a line. Paying the bill is a line too, so a month
    /// without any is one whose statement is missing, or an unused card's.
    private static func coveredMonths(of card: AccountID, in library: Library) -> Set<YearMonth> {
        let lines = library.lines(for: card).filter { !$0.isRemoved }
        guard let first = lines.first?.date else { return [] }
        let values = library.valuations(for: card)
        let startsInFull = zip(values, values.dropFirst()).contains { previous, value in
            guard previous.date < first.startOfMonth, value.date >= first,
                  let opening = previous.amountForLines, let closing = value.amountForLines else { return false }
            return closing - opening == lines.filter { $0.date <= value.date }.reduce(Decimal(0)) { $0 + $1.amount }
        }
        var months = Set(lines.map(\.date.yearMonth))
        if !startsInFull { months.remove(first.yearMonth) }
        return months
    }
}

/// What an account's value says beyond the lines since the value before
/// it: nothing when they lead to its balance.
struct ValueStretch {
    var previous: Valuation
    var value: Valuation
    /// Whether it has lines, or is a wallet's, which no statement speaks for.
    var hasLines: Bool
    /// The money in and out the value records beyond the lines', its
    /// interest in money in. Zero when it records none.
    var beyond: LineAmounts
    /// What the balance changed by that neither explains.
    var unexplained: Decimal
    /// Whether the balance changed without lines or recorded money in and
    /// out, on an account that records them.
    var isUnrecorded: Bool
}

extension Library {
    /// Each value of `account` after its first whose lines don't lead to its
    /// balance, oldest first (``ValueStretch``).
    func valueStretches(of account: Account) -> [ValueStretch] {
        let lines = linesForBalance(of: account.id).filter { !$0.isRemoved }
        let values = valuations(for: account.id)
        return zip(values, values.dropFirst()).compactMap { previous, value in
            let inside = lines.filter { $0.date > previous.date && $0.date <= value.date }
            let total = inside.reduce(Decimal(0)) { $0 + $1.amount }
            let change = previous.amountForLines.flatMap { before in value.amountForLines.map { $0 - before } }
            // Lines that lead to the balance say everything.
            if !inside.isEmpty && change == total { return nil }
            var stretch = ValueStretch(previous: previous, value: value,
                                       hasLines: !inside.isEmpty || account.kind == .wallet,
                                       beyond: LineAmounts(), unexplained: change.map { $0 - total } ?? 0,
                                       isUnrecorded: false)
            if let counted = value.moneyInOut(on: account.kind).counted {
                let own = inside.reduce(LineAmounts()) { $0 + $1.amounts(recordsInterest: false) }
                let interest = account.kind.recordsInterest ? value.interest ?? 0 : 0
                let beyond = LineAmounts(moneyIn: counted.moneyIn + interest - own.moneyIn,
                                         moneyOut: counted.moneyOut - own.moneyOut,
                                         oneOff: counted.oneOff - own.oneOff,
                                         tax: account.kind == .taxPot ? 0 : counted.tax - own.tax)
                stretch.beyond = beyond
                if change != nil { stretch.unexplained -= beyond.moneyIn - beyond.moneyOut + beyond.oneOff }
            } else if inside.isEmpty && account.kind.recordsMoneyInOut && account.kind != .wallet {
                guard stretch.unexplained != 0 else { return nil }
                stretch.isUnrecorded = true
            }
            return stretch
        }
    }
}
