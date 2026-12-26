import Foundation
import Glance
import Model
import Tracker

/// The words of an account's page (UI.md, "Account detail").
struct AccountPageWords {
    var today: CalendarDate
    var locale: Locale = .current

    // MARK: Its value

    /// What the amount at the top is, when it isn't what the account is worth.
    static func amountTitle(_ account: Account) -> String? {
        switch account.kind {
        case .creditCard: "You owe"
        case _ where account.kind.isLiability: "Left to pay"
        default: nil
        }
    }

    /// How far the value goes: "Prices from 30 Nov", "Complete through
    /// November", "Last value in September" for one that's too old.
    func status(_ data: AccountDetailData) -> String {
        guard let latest = data.latest else { return "No value yet" }
        if data.stale != nil {
            return isMonthEnd(latest.date) ? "Last value in \(month(latest.date))" : "Last value on \(date(latest.date))"
        }
        if let price = data.oldestPrice {
            return price >= today ? "Today’s prices" : "Prices from \(date(price))"
        }
        if data.account.kind == .wallet { return "Counted on \(date(latest.date))" }
        if data.recordsInAndOutOnly, latest.moneyIn != nil, isMonthEnd(latest.date) {
            return "Complete through \(month(latest.date))"
        }
        let what = data.recordsTrades ? "Trades" : data.account.asksForSaved ? "Value" : "Balance"
        return latest.date == today ? "\(what) from today" : "\(what) from \(date(latest.date))"
    }

    /// When the change at the top happened: "in November", "31 Jul – 15 Sep".
    func changed(_ data: AccountDetailData) -> String? {
        guard let from = data.changeFrom, let to = data.latest?.date else { return nil }
        return GlanceText.period(from: from, to: to, relativeTo: today, locale: locale)
    }

    // MARK: Its tiles

    /// The year a tile's figure is of: "this year", "in 2025", "since 10 Mar".
    func period(_ growth: AccountGrowth) -> String {
        guard growth.isFromNewYear else { return "since \(date(growth.from))" }
        return growth.to.year == today.year ? "this year" : "in \(growth.to.year)"
    }

    /// Under what was put in: "this year", "this year, 400 € a month".
    func period(_ growth: AccountGrowth, eachMonth: Decimal?, currency: CurrencyCode) -> AmountSentence {
        let period = AmountSentence(period(growth))
        guard let eachMonth else { return period }
        return period + ", \(amount: AmountFormat.amount(abs(eachMonth), currency: currency, locale: locale)) a month"
    }

    /// What was put in is called, by the kind and its direction.
    static func putIn(_ amount: Decimal, _ account: Account) -> String {
        if account.kind.isLiability { return amount < 0 ? "You owe more" : "Paid off" }
        guard amount >= 0 else { return "You took out" }
        return switch account.kind {
        case .savings: "You moved in"
        case .pensionFund, .tfr: "You paid in"
        default: "You put in"
        }
    }

    /// What it grew by is called, by the kind and its direction.
    static func growth(_ amount: Decimal, _ account: Account) -> String {
        if account.kind.recordsInterest { return "Interest" }
        if account.kind == .property { return amount < 0 ? "It lost" : "It gained" }
        return amount < 0 ? "Markets took" : "Markets added"
    }

    // MARK: Its values

    /// A value's day: "September" at a month's end, else "12 Sep 2026".
    func day(_ row: AccountValuationRow) -> String {
        isMonthEnd(row.valuation.date) ? month(row.valuation.date) : date(row.valuation.date)
    }

    /// What a value says of the days before it: "400 € moved in, 100 €
    /// interest", "650 € paid off"; `nil` when it says nothing.
    func detail(_ row: AccountValuationRow, of data: AccountDetailData) -> AmountSentence? {
        let account = data.account
        func amount(_ value: Decimal) -> String {
            AmountFormat.amount(abs(value), currency: account.currency, locale: locale)
        }
        func shows(_ value: Decimal?) -> Decimal? {
            value.flatMap { DeltaFormat.direction(of: $0, precision: .whole) == 0 ? nil : $0 }
        }
        if row.recordsMoneyInOut, data.recordsInAndOutOnly {
            return AccountSavedWords.inOutAndMoved(row, currency: account.currency, locale: locale)
        }
        var parts: [AmountSentence] = []
        if let saved = shows(row.saved) {
            let words = switch account.kind {
            case _ where account.kind.isLiability: saved < 0 ? "more owed" : "paid off"
            case .savings: saved < 0 ? "taken out" : "moved in"
            default: saved < 0 ? "taken out" : "paid in"
            }
            parts.append("\(amount: amount(saved)) \(words)")
        }
        if let growth = shows(row.growth), !account.kind.isLiability {
            if account.kind.recordsInterest {
                parts.append("\(amount: amount(growth)) interest")
            } else {
                let signed = AmountFormat.signedAmount(growth, currency: account.currency, locale: locale)
                parts.append("\(account.kind == .property ? "its value" : "markets") \(amount: signed)")
            }
        }
        return parts.isEmpty ? nil : parts.joined(separator: ", ")
    }

    // MARK: What it holds

    /// "280 shares, US stocks", with the pieces an amount.
    func held(_ row: AccountHoldingRow, instrument: Instrument?) -> AmountSentence {
        let isShares = row.unit == nil || row.unit == .share
        let unit = isShares ? (row.quantity == 1 ? "share" : "shares") : row.unit.map { QuantityFormat.unit($0) }
        let pieces = QuantityFormat.quantitySentence(row.quantity, unit: unit, locale: locale)
        return AccountsWords.mix(instrument?.assetClasses, locale: locale).map { pieces + AmountSentence(" · \($0)") } ?? pieces
    }

    // MARK: Once it's closed

    /// "Its money went to Checking.", "It’s paid off."; `nil` when neither is known.
    static func afterwards(_ account: Account, successor: Account?) -> String? {
        if let successor { return "Its money went to \(successor.name)." }
        return account.kind.isLiability ? "It’s paid off." : nil
    }

    // MARK: About it

    /// What it counts in, on the row that opens its details: "In your
    /// budget and your plan", "In your plan, from age 60", "Open from May
    /// 2016 to November 2025".
    func about(_ account: Account) -> String {
        if let closed = account.closed {
            return "Open from \(GlanceText.monthAndYear(account.opened, locale: locale)) to "
                + GlanceText.monthAndYear(closed, locale: locale)
        }
        switch (account.isOnBudget, account.includedInPlan) {
        case (true, true): return "In your budget and your plan"
        case (true, false): return "In your budget, not in your plan"
        case (false, true):
            guard !account.kind.isLiability else { return "In your plan" }
            return "In your plan, " + (account.availableFromAge.map { "from age \($0)" } ?? "at any age")
        case (false, false):
            return account.includedInNetWorth ? "In net worth, not in your plan" : "Not in net worth or your plan"
        }
    }

    /// Whether plans count it, and from when: "Yes, from age 60", "No".
    static func inPlan(_ account: Account) -> String {
        guard account.includedInPlan else { return "No" }
        guard !account.kind.isLiability else { return "Yes" }
        return "Yes, " + (account.availableFromAge.map { "from age \($0)" } ?? "at any age")
    }

    // MARK: Dates

    private func isMonthEnd(_ date: CalendarDate) -> Bool { date == date.yearMonth.lastDay }

    /// "30 Nov", with the year when it isn't this one.
    func date(_ date: CalendarDate) -> String {
        AmountFormat.shortDate(date, relativeTo: today, locale: locale)
    }

    /// "September", with the year when it isn't this one.
    func month(_ date: CalendarDate) -> String {
        GlanceText.month(date, relativeTo: today, locale: locale)
    }
}

/// The words of what a current account's value records.
enum AccountSavedWords {
    /// "3.400 € in, 2.555 € out, 1.150 € moved out", and "2.000 € one-off"
    /// when there was one, which add up to what was saved, interest aside;
    /// `nil` when the value records no money in and out.
    static func inOutAndMoved(_ row: AccountValuationRow, currency: CurrencyCode, locale: Locale) -> AmountSentence? {
        guard row.recordsMoneyInOut, let moneyIn = row.valuation.moneyIn,
              let moneyOut = row.valuation.moneyOut else { return nil }
        let amounts = [moneyIn, moneyOut].map { AmountFormat.amount($0, currency: currency, locale: locale) }
        var words: AmountSentence = "\(amount: amounts[0]) in, \(amount: amounts[1]) out"
        if let oneOff = row.valuation.oneOff, DeltaFormat.direction(of: oneOff, precision: .whole) != 0 {
            words += ", \(amount: AmountFormat.amount(oneOff, currency: currency, locale: locale)) one-off"
        }
        if let moved = row.moved, DeltaFormat.direction(of: moved, precision: .whole) != 0 {
            let amount = AmountFormat.amount(abs(moved), currency: currency, locale: locale)
            words += ", \(amount: amount) moved \(moved > 0 ? "in" : "out")"
        }
        return words
    }
}
