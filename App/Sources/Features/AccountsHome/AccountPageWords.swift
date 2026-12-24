import Foundation
import Model
import Tracker

/// What an account's page says (``AccountPage``).
extension AccountsHomeWords {
    /// How an account changed since `month`: "32 € more to pay than in
    /// October" for a debt.
    func change(of account: Account, by change: Decimal, since month: YearMonth, today: CalendarDate)
        -> AmountSentence {
        self.change(of: account, by: change, than: "in \(GoingWords.month(month, today: today, locale: locale))")
    }

    /// How a balance typed for `day` differs from the one on `date`: "than in
    /// October", or "than on 3 November" in the same month.
    func change(of account: Account, by change: Decimal, since date: CalendarDate, on day: CalendarDate)
        -> AmountSentence {
        guard date.yearMonth == day.yearMonth else {
            return self.change(of: account, by: change, since: date.yearMonth, today: day)
        }
        let time = date.dateValue.formatted(.dateTime.day().month(.wide).locale(locale))
        return self.change(of: account, by: change, than: "on \(time)")
    }

    private func change(of account: Account, by change: Decimal, than time: String) -> AmountSentence {
        guard account.kind.isLiability, abs(change) >= 0.5 else { return self.change(change, than: time) }
        let amount = AmountFormat.amount(abs(change), currency: currency, locale: locale)
        return "\(amount: amount) \(change < 0 ? "more" : "less") to pay than \(time)"
    }

    /// What the rest of a typed balance's change was, once what moved is
    /// taken off.
    static func rest(_ whatMoved: TypedWhatMoved, of kind: AccountKind) -> String {
        if whatMoved == .moneyInOut { return "Moved between your accounts" }
        return kind == .property ? "So its price did" : "So the markets did"
    }

    /// When the account was last brought up to date, for one that's stale.
    static func stale(_ stale: StaleAccount, locale: Locale = .current) -> String {
        guard let last = stale.lastValuation else { return "It has no value yet." }
        return "Its last value is from \(AmountFormat.mediumDate(last, locale: locale))."
    }

    /// Whether the page offers *On budget*: for the kinds whose bank lines
    /// a budget month counts.
    static func offersBudget(_ account: Account) -> Bool {
        account.kind.keepsBankLines && !account.recordsTrades && !account.isClosed
    }

    /// What the account counts toward, under *On budget* or on its own.
    static func counts(_ account: Account) -> String {
        if offersBudget(account), account.isOnBudget { return "What goes in and out counts toward your month." }
        let toward = switch (account.includedInNetWorth, account.includedInPlan) {
        case (true, true): "It counts toward what you have and your date."
        case (true, false): "It counts toward what you have, not your date."
        case (false, true): "It counts toward your date, not what you have."
        case (false, false): "It isn’t in what you have, and doesn’t count toward your date."
        }
        guard offersBudget(account) else { return toward }
        return toward + " Money you move here counts as \(account.kind == .taxPot ? "tax" : "kept")."
    }
}

/// The main thing to do on an account's page.
enum AccountStep: Hashable, Sendable {
    case trade
    case typeBalance
    /// A wallet, which is counted.
    case count
    case file

    /// `nil` for a closed account.
    init?(_ account: Account) {
        guard !account.isClosed else { return nil }
        self = account.kind == .wallet ? .count
            : account.recordsTrades ? .trade : account.acceptsTypedValues ? .typeBalance : .file
    }

    var title: String {
        switch self {
        case .trade: "Add a Trade"
        case .typeBalance: "Type the Balance"
        case .count: "Count Your Cash"
        case .file: "Add a File…"
        }
    }
}

/// Where an amount's slider goes, for a rough one: any other is typed.
struct AmountDial: Hashable, Sendable {
    let range: ClosedRange<Double>
    let step: Double

    /// Around `amount`: an eighth of it either way, and at least 500.
    init(around amount: Decimal) {
        let amount = max(0, amount.doubleValue)
        self.init(from: amount, width: max(500, amount / 8))
    }

    /// From zero to `amount`, and at least to 1,000.
    init(upTo amount: Decimal) { self.init(from: 0, width: max(1_000, amount.doubleValue)) }

    /// `width` either way from `middle` on round numbers, and not below zero.
    private init(from middle: Double, width: Double) {
        step = pow(10, max(0, (log10(width) - 2).rounded(.down)))
        let round = step * 10
        let low = max(0, ((middle - width) / round).rounded(.down) * round)
        range = low...((middle + width) / round).rounded(.up) * round
    }

    /// Where the slider is for a typed amount, which may be beyond its ends.
    func position(of amount: Decimal?) -> Double {
        min(max(amount?.doubleValue ?? range.lowerBound, range.lowerBound), range.upperBound)
    }

    func amount(at position: Double) -> Decimal { Decimal(Int((position / step).rounded() * step)) }
}

/// An account's months as bars from zero, which a debt's go up from too.
struct MonthBars: Equatable {
    struct Bar: Equatable, Identifiable {
        var month: YearMonth
        /// How high it is, from 0 to 1.
        var height: Double
        var isLast: Bool
        var id: YearMonth { month }
    }

    var bars: [Bar] = []

    init(_ values: [MonthValue]) {
        let amounts = values.map { abs($0.value.doubleValue) }
        guard let most = amounts.max(), most > 0 else { return }
        bars = values.indices.map {
            Bar(month: values[$0].month, height: amounts[$0] / most, isLast: $0 == values.count - 1)
        }
    }
}
