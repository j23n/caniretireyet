import Foundation
import Model

/// Something paid at a steady interval (PROGRESS.md, "Regular payments"):
/// rent, a loan, a subscription, insurance once a year. Found in the bank
/// lines, since nobody types them.
public struct RegularPayment: Hashable, Sendable, Identifiable {
    public enum Interval: Hashable, Sendable {
        case month, year

        /// The days between two payments, with a weekend or a short month
        /// in between.
        var days: ClosedRange<Int> { self == .month ? 24...38 : 350...380 }
        /// How many payments it takes to be regular.
        var fewest: Int { self == .month ? 3 : 2 }
        /// How far apart two amounts in a row can be to be alike, as a share
        /// of the larger one: 5% from month to month, as a price in another
        /// currency is, and 20% from year to year, as an insurance's.
        var tolerance: Decimal { Decimal(self == .month ? 5 : 20) / 100 }
    }

    /// A new price, in the base currency at the latest payment's rate.
    public struct Change: Hashable, Sendable {
        /// The first payment with it.
        public var since: CalendarDate
        /// How much more it is than before; below zero, less.
        public var amount: Decimal
    }

    /// Who it's paid to: the bank's text without numbers and months.
    public var name: String
    public var interval: Interval
    /// What it is each time, in the base currency: the latest payment, or
    /// the average of the last year's when it varies.
    public var amount: Decimal
    /// Whether each one is another amount, as for power.
    public var varies: Bool
    /// The latest change of a price that is otherwise the same, when it's
    /// less than a year old.
    public var change: Change?
    /// The payments without a gap, oldest first.
    public var lines: [BudgetLine]

    public var id: BankLineKey { last.id }

    /// The latest payment.
    public var last: BudgetLine { lines[lines.count - 1] }

    /// The latest one's category; `nil` for one not sorted.
    public var category: CategoryID? {
        if case .spent(let category) = last.kind { category } else { nil }
    }

    /// The groups whose bills can be another amount each time. Elsewhere it
    /// would be a shop one goes to about once a month, as in some of their
    /// categories.
    private static let varyingGroups: Set<CategoryID> = ["home", "bills", "children"]
    private static let shops: Set<CategoryID> = ["home-repairs", "furniture", "kids-clothes", "toys"]

    /// Whether something paid for `category` can be a bill whose amount
    /// varies.
    static func canVary(_ category: CategoryID, _ settings: LibrarySettings) -> Bool {
        !shops.contains(category) && varyingGroups.contains(settings.group(of: category))
    }

    /// `nil` unless `lines`, at the end of them, are paid every `interval`
    /// with amounts that are alike. `latest` is the last day their account
    /// has a line on: what should have come again before it has ended.
    init?(_ lines: [BudgetLine], _ interval: Interval, name: String, latest: CalendarDate, canVary: Bool) {
        var run: [BudgetLine] = []
        for line in lines.reversed() {
            if let next = run.last, !interval.days.contains(line.line.date.days(to: next.line.date)) { break }
            run.append(line)
        }
        guard run.count >= interval.fewest, let last = run.first,
              last.line.date.days(to: latest) <= interval.days.upperBound else { return nil }
        run.reverse()
        let amounts = run.map { abs($0.line.amount) }
        let jumps = zip(amounts, amounts.dropFirst())
            .filter { abs($0 - $1) > max($0, $1) * interval.tolerance }.count
        let isSteady = jumps <= (amounts.count - 1) / 3
        guard isSteady || canVary && Self.isInRange(amounts) else { return nil }

        self.name = name
        self.interval = interval
        self.lines = run
        varies = !isSteady
        let year = run.suffix(interval == .month ? 12 : 1)
        amount = isSteady ? last.spent : (year.reduce(0) { $0 + $1.spent } / Decimal(year.count)).rounded(scale: 2)
        change = isSteady ? Self.change(run, latest: latest) : nil
    }

    /// Whether none is less than a third of another: a bill that varies.
    private static func isInRange(_ amounts: [Decimal]) -> Bool {
        guard let low = amounts.min(), let high = amounts.max() else { return false }
        return high <= low * 3
    }

    /// Two prices, each the same more than once but for a new one's first
    /// time. A price that's a little different each time hasn't changed.
    private static func change(_ run: [BudgetLine], latest: CalendarDate) -> Change? {
        guard let last = run.last, let index = run.lastIndex(where: { $0.line.amount != last.line.amount }) else {
            return nil
        }
        let before = run[index], since = run[index + 1].line.date
        // Once a year, one price is all there is to compare with.
        let wasSteady = run.count == 2 && index == 0 || index > 0 && run[index - 1].line.amount == before.line.amount
        guard wasSteady, since.days(to: latest) < 365 else { return nil }
        // Both at the latest payment's exchange rate, which isn't a part of the price.
        let more = abs(last.line.amount) - abs(before.line.amount)
        return Change(since: since, amount: (more * last.spent / abs(last.line.amount)).rounded(scale: 2))
    }
}

/// Everything paid at a steady interval in the months given.
public struct RegularPayments: Hashable, Sendable {
    /// Every month and once a year, each with the largest first.
    public var monthly: [RegularPayment]
    public var yearly: [RegularPayment]

    /// What the monthly ones come to a month, and the yearly ones a year.
    public var perMonth: Decimal { monthly.reduce(0) { $0 + $1.amount } }
    public var perYear: Decimal { yearly.reduce(0) { $0 + $1.amount } }

    public var isEmpty: Bool { monthly.isEmpty && yearly.isEmpty }

    /// How many months back it takes to see something paid once a year.
    public static let months = 26

    /// From the spending of `months`, which follow each other. What's paid
    /// to one name every month counts as one, however many prices it had.
    /// Of its other payments each amount does, as for two subscriptions of
    /// one shop.
    public init(_ months: [BudgetMonth], settings: LibrarySettings) {
        let lines = months.flatMap(\.lines).sorted { $0.id < $1.id }
        let latest = Dictionary(lines.map { ($0.line.account, $0.line.date) }, uniquingKeysWith: { max($0, $1) })
        var named: [Key: [BudgetLine]] = [:]
        for line in lines where line.spent > 0 {
            guard case .spent = line.kind, let payee = Payee(line.line) else { continue }
            named[Key(account: line.line.account, payee: payee.key), default: []].append(line)
        }
        monthly = []
        yearly = []
        for (key, lines) in named {
            guard let last = lines.last, let name = Payee(last.line)?.name, let latest = latest[key.account]
            else { continue }
            func payment(_ lines: [BudgetLine]) -> RegularPayment? {
                guard let last = lines.last else { return nil }
                var canVary = false
                if case .spent(let category?) = last.kind { canVary = RegularPayment.canVary(category, settings) }
                return RegularPayment(lines, .month, name: name, latest: latest, canVary: canVary)
                    ?? RegularPayment(lines, .year, name: name, latest: latest, canVary: canVary)
            }
            func without(_ found: [RegularPayment]) -> [BudgetLine] {
                let counted = Set(found.flatMap(\.lines).map(\.id))
                return lines.filter { !counted.contains($0.id) }
            }
            func byAmount(_ lines: [BudgetLine]) -> [RegularPayment] {
                Dictionary(grouping: lines, by: \.line.amount).values.compactMap(payment)
            }
            // What the payee is paid besides, such as an insurance once a year beside a monthly one.
            // Paid last, the yearly one hides the other.
            let whole = payment(lines)
            var found = whole.map { byAmount(without([$0])) } ?? byAmount(lines).filter { $0.interval == .year }
            // Their days are no gap in the first one.
            if let first = payment(without(found)) { found.append(first) }
            if whole == nil { found += byAmount(without(found)) }
            monthly += found.filter { $0.interval == .month }
            yearly += found.filter { $0.interval == .year }
        }
        monthly.sort { ($1.amount, $0.name, $0.id) < ($0.amount, $1.name, $1.id) }
        yearly.sort { ($1.amount, $0.name, $0.id) < ($0.amount, $1.name, $1.id) }
    }

    private struct Key: Hashable {
        var account: AccountID
        var payee: String
    }
}

/// Who a bank line is paid to: its text without what changes from one month
/// to the next, "Rata mutuo casa" of "Rata mutuo casa settembre 09/2026".
struct Payee: Hashable, Sendable {
    /// As the bank writes it.
    let name: String
    /// The same without case and accents, to compare.
    let key: String

    /// `nil` without a word that says who. Money moved to a loan is paid to
    /// the loan, whatever its text says.
    init?(_ line: BankLine) {
        let first = line.text.components(separatedBy: " · ").first ?? line.text
        let words = first.split(whereSeparator: \.isWhitespace).map(String.init).filter { word in
            !word.contains(where: \.isNumber) && word.contains(where: \.isLetter)
                && !Self.months.contains(Self.folded(word))
        }
        name = words.joined(separator: " ")
        if let other = line.otherAccount {
            key = "→ " + other.rawValue
        } else {
            key = words.map(Self.folded).joined(separator: " ")
        }
        guard !name.isEmpty else { return nil }
    }

    /// Only letters, lowercase and without accents.
    private static func folded(_ word: String) -> String {
        String(String.UnicodeScalarView(word.lowercased().decomposedStringWithCanonicalMapping.unicodeScalars
            .filter { $0.properties.isAlphabetic }))
    }

    /// The months' names in the languages of the banks the app reads.
    private static let months: Set<String> = Set([
        "january february march april may june july august september october november december",
        "gennaio febbraio marzo aprile maggio giugno luglio agosto settembre ottobre novembre dicembre",
        "januar februar märz april mai juni juli august september oktober november dezember",
        "janvier février mars avril mai juin juillet août septembre octobre novembre décembre",
        "enero febrero marzo abril mayo junio julio agosto septiembre octubre noviembre diciembre",
    ].flatMap { $0.split(separator: " ") }.map { folded(String($0)) })
}
