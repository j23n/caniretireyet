import Foundation
import Model
import Tracker

/// The amount typed on the keys of ``CashPaymentScreen``.
struct CashPad: Hashable, Sendable {
    enum Key: Hashable, Sendable {
        case digit(Int), separator, delete
    }

    private(set) var whole = ""
    /// The digits after the separator; `nil` before it's typed.
    private(set) var cents: String?

    /// A key that has nothing to do, such as a third digit after the
    /// separator, does nothing.
    mutating func press(_ key: Key) {
        switch key {
        case .digit(let digit):
            if let cents {
                if cents.count < 2 { self.cents = cents + String(digit) }
            } else if whole == "" || whole == "0" {
                whole = digit == 0 ? "0" : String(digit)
            } else if whole.count < 6 {
                whole += String(digit)
            }
        case .separator:
            if cents == nil { cents = "" }
        case .delete:
            if let cents {
                self.cents = cents.isEmpty ? nil : String(cents.dropLast())
            } else {
                whole = String(whole.dropLast())
            }
        }
    }

    var amount: Decimal {
        let cents = Decimal(string: (self.cents ?? "").padding(toLength: 2, withPad: "0", startingAt: 0)) ?? 0
        return (Decimal(string: whole) ?? 0) + cents / 100
    }

    /// "12,5" as typed.
    func text(locale: Locale) -> String {
        let start = whole.isEmpty ? "0" : whole
        return cents.map { start + (locale.decimalSeparator ?? ".") + $0 } ?? start
    }
}

/// Something paid in cash, and taking it back.
struct CashPayment: Hashable, Sendable {
    let line: BankLine
    /// The wallet's count of today, as it was: what's paid after counting
    /// isn't there at the end of the day.
    private let counted: Valuation?
    private let countedAfter: Valuation?

    /// The days a payment can be of: since the latest count, which spread
    /// what was gone before it already, or today.
    static func days(from wallet: AccountID, in library: Library, today: CalendarDate) -> ClosedRange<CalendarDate> {
        let counted = library.valuations(for: wallet).last { $0.date <= today && $0.balance != nil }?.date
        return (counted.map { min($0.adding(days: 1), today) } ?? today)...today
    }

    /// Adds `amount` paid from `wallet` on `date` for `category` to
    /// `library`. A count of today goes down by it, to nothing at most.
    init(_ amount: Decimal, for category: CategoryID, from wallet: AccountID, on date: CalendarDate,
         today: CalendarDate, library: inout Library) {
        line = BankLine(account: wallet, date: date, id: .random(), amount: -amount, statementClass: .spending,
                        category: category, confirmed: true, source: .manual)
        counted = date == today ? library.valuations(for: wallet).first { $0.date == today && $0.balance != nil } : nil
        var after = counted
        after?.balance = counted?.balance.map { max($0 - amount, 0) }
        countedAfter = after
        if let after { library.upsert(after) }
        library.save([line])
    }

    /// Whether nothing has changed the line or the count since.
    func canUndo(in library: Library) -> Bool {
        library.line(line.key) == line && (countedAfter == nil || balance(in: library) == countedAfter?.balance)
    }

    func undo(in library: inout Library) {
        _ = library.removeLineRecord(line.key)
        if var value = library.valuations(for: line.account).first(where: { $0.key == counted?.key }) {
            value.balance = counted?.balance
            library.upsert(value)
        }
        library.countWallets()
    }

    private func balance(in library: Library) -> Decimal? {
        library.valuations(for: line.account).first { $0.key == countedAfter?.key }?.balance
    }
}

/// Counting what's left in a wallet, as ``CashCountScreen`` edits it: what's
/// missing since the count before was spent, and is spread over categories.
struct CashCount: Hashable, Sendable {
    struct Part: Hashable, Sendable, Identifiable {
        let category: CategoryID
        var amount: Decimal
        var id: CategoryID { category }
    }

    let wallet: AccountID
    let date: CalendarDate
    /// The count before; `nil` for the wallet's first.
    let previous: Valuation?
    /// What came from the machine since, less what was paid in at the bank.
    let fromMachine: Decimal
    /// What came into it since any other way, such as change for a note.
    let given: Decimal
    /// What lines already say was paid since.
    let paid: Decimal
    /// How the last months' cash was spent: each category's part of 1, the
    /// largest first, four at most.
    let usual: [Part]
    /// What's there, as typed; `nil` for something that isn't an amount.
    private(set) var counted: Decimal?
    /// What each category has of ``missing``.
    private(set) var parts: [Part] = []
    /// Whether the parts were changed by hand, and aren't the usual ones.
    private var isChosen = false

    init(_ wallet: AccountID, on date: CalendarDate, library: Library) {
        self.wallet = wallet
        self.date = date
        previous = library.valuations(for: wallet).last { $0.date < date && $0.balance != nil }
        let from = previous?.date ?? date
        let since = library.linesForBalance(of: wallet).filter {
            !$0.isRemoved && $0.date > from && $0.date <= date
        }
        // Money moved is another account's line, seen from the wallet, or one of its own.
        fromMachine = since.filter { $0.statementClass == .transfer }.reduce(0) { $0 + $1.amount }
        let others = since.filter { $0.statementClass != .transfer }.map(\.amount)
        given = others.filter { $0 > 0 }.reduce(0, +)
        paid = -others.filter { $0 < 0 }.reduce(0, +)
        usual = Self.usual(library.lines(for: wallet), before: date)
        // A count on the same day is typed again, and else the slider starts at what should be there.
        counted = library.valuations(for: wallet).first { $0.date == date }?.balance ?? max(expected ?? 0, 0)
        spread()
    }

    private static func usual(_ lines: [BankLine], before date: CalendarDate) -> [Part] {
        let recent = lines.filter { $0.date > date.adding(days: -92) && $0.date <= date && !$0.isRemoved }
        var sums: [CategoryID: Decimal] = [:]
        for line in recent {
            guard let category = line.spendingCategory else { continue }
            sums[category, default: 0] -= line.amount
        }
        let largest = sums.filter { $0.value > 0 }.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.prefix(4)
        let total = largest.reduce(Decimal(0)) { $0 + $1.value }
        return largest.map { Part(category: $0.key, amount: $0.value / total) }
    }

    /// What should be there; `nil` for the first count.
    var expected: Decimal? { previous?.balance.map { $0 + fromMachine + given - paid } }

    /// What was spent that no line says.
    var missing: Decimal {
        guard let expected, let counted else { return 0 }
        return max(expected - counted, 0)
    }

    /// What's there beyond what should be.
    var more: Decimal {
        guard let expected, let counted else { return 0 }
        return max(counted - expected, 0)
    }

    /// What was paid in cash since the count before.
    var spent: Decimal { paid + missing }

    /// What of ``missing`` no category has.
    var notSorted: Decimal { missing - parts.reduce(0) { $0 + $1.amount } }

    mutating func count(_ amount: Decimal?) {
        counted = amount
        spread()
    }

    /// The same count of a library that has changed since.
    func renewed(in library: Library) -> CashCount {
        var renewed = CashCount(wallet, on: date, library: library)
        renewed.counted = counted
        renewed.isChosen = isChosen
        if isChosen { renewed.parts = parts }
        renewed.spread()
        return renewed
    }

    /// Gives `category` that much of what's missing: from what's not sorted
    /// first, then from the others, in proportion.
    mutating func set(_ amount: Decimal, for category: CategoryID) {
        isChosen = true
        let amount = min(max(amount, 0), missing)
        if let index = parts.firstIndex(where: { $0.category == category }) {
            parts[index].amount = amount
        } else {
            parts.append(Part(category: category, amount: amount))
        }
        shrink(keeping: category)
    }

    /// A category with nothing yet, to give some.
    mutating func add(_ category: CategoryID) {
        guard !parts.contains(where: { $0.category == category }) else { return }
        isChosen = true
        parts.append(Part(category: category, amount: notSorted))
    }

    /// Spreads what's missing as cash usually is, in whole amounts, the
    /// largest with the rest. What was chosen by hand stays, as far as
    /// there's enough.
    private mutating func spread() {
        guard !isChosen else { return shrink(keeping: nil) }
        guard missing > 0, !usual.isEmpty else {
            parts = []
            return
        }
        parts = usual.map { Part(category: $0.category, amount: ($0.amount * missing).rounded(scale: 0)) }
        shrink(keeping: nil)
        parts[0].amount += notSorted
    }

    /// Takes what's too much from the parts but `category`'s, the largest
    /// first, each in proportion.
    private mutating func shrink(keeping category: CategoryID?) {
        var over = -notSorted
        guard over > 0 else { return }
        let others = parts.indices.filter { parts[$0].category != category }
            .sorted { parts[$1].amount < parts[$0].amount }
        var left = others.reduce(Decimal(0)) { $0 + parts[$1].amount }
        for index in others where over > 0 && left > 0 {
            let amount = parts[index].amount
            // Rounded up to whole amounts, so that the last ones never have to give more than they have.
            let cut = min((over * amount / left + Decimal(sign: .plus, exponent: -1, significand: 4)).rounded(scale: 0),
                          amount, over)
            parts[index].amount -= cut
            over -= cut
            left -= amount
        }
        // What rounding left goes from the largest that still has it.
        for index in others where over > 0 {
            let cut = min(over, parts[index].amount)
            parts[index].amount -= cut
            over -= cut
        }
    }

    /// Saves the count and a line for each part. Nothing without an amount.
    func save(to library: inout Library) {
        guard let counted, counted >= 0 else { return }
        var value = library.valuations(for: wallet).first { $0.date == date }
            ?? Valuation(account: wallet, date: date, source: .manual)
        value.balance = counted
        library.upsert(value)
        library.save(parts.filter { $0.amount > 0 }.map {
            BankLine(account: wallet, date: date, id: .random(), amount: -$0.amount, statementClass: .spending,
                     category: $0.category, confirmed: true, source: .manual)
        })
    }
}

/// The words of the cash pages.
struct CashWords {
    let currency: CurrencyCode
    var locale: Locale = .current
    var today: CalendarDate = .today()

    private func text(_ amount: Decimal) -> String {
        let isWhole = amount == amount.rounded(scale: 0)
        return AmountFormat.amount(amount, currency: currency, precision: isWhole ? .whole : .cents, locale: locale)
    }

    private func day(_ date: CalendarDate) -> String {
        let day = Date.FormatStyle.dateTime.day().month(.wide).locale(locale)
        return date.dateValue.formatted(date.year == today.year ? day : day.year())
    }

    /// "15 € on 31 October, 120 € from the machine." `nil` for the first
    /// count.
    func since(_ count: CashCount) -> AmountSentence? {
        guard let previous = count.previous, let before = previous.balance else { return nil }
        var sentence: AmountSentence = "\(amount: text(before)) on \(day(previous.date))"
        if count.fromMachine > 0 {
            sentence = sentence + ", \(amount: text(count.fromMachine)) from the machine"
        } else if count.fromMachine < 0 {
            sentence = sentence + ", \(amount: text(-count.fromMachine)) paid in at the bank"
        }
        if count.given > 0 { sentence = sentence + ", \(amount: text(count.given)) you were given" }
        if count.paid > 0 { sentence = sentence + "; you’ve already said what \(amount: text(count.paid)) was for" }
        return sentence + "."
    }

    /// "So you spent 115 € in cash", with what's still to say of it.
    func spent(_ count: CashCount) -> AmountSentence? {
        guard count.previous != nil, count.counted != nil else { return nil }
        if count.more > 0 { return "\(amount: text(count.more)) more than there should be" }
        if count.spent <= 0 { return "Nothing spent in cash" }
        return "So you spent \(amount: text(count.spent)) in cash"
    }

    /// Under it: how the parts were made, or what may be missing.
    func note(_ count: CashCount) -> AmountSentence? {
        guard count.previous != nil, count.counted != nil else { return nil }
        if count.more > 0 {
            return "Cash you took out may not be here yet: bring in your bank’s files. It’s saved as you counted it."
        }
        guard count.missing > 0 else { return nil }
        let rest: AmountSentence = count.paid > 0 ? "What was the other \(amount: text(count.missing)) for? " : ""
        return count.usual.isEmpty ? rest + "Say what it was for, or leave it not sorted."
            : rest + "Spread the way it was in the last three months. Change it if this time was different."
    }

    /// "135 € in your wallet".
    func inWallet(_ amount: Decimal) -> AmountSentence {
        amount < 0 ? "\(amount: text(-amount)) more paid than was in your wallet"
            : "\(amount: text(amount)) in your wallet"
    }

    /// "135 € now, with what came and went since".
    func now(_ amount: Decimal) -> AmountSentence {
        amount < 0 ? inWallet(amount) : "\(amount: text(amount)) now, with what came and went since"
    }

    /// "12 € went to 🛒 Groceries".
    func paid(_ payment: CashPayment, for category: SpendingCategory) -> AmountSentence {
        "\(amount: text(-payment.line.amount)) went to \(category.effectiveEmoji) \(category.name)"
    }
}
