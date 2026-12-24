import Foundation
import Model
import Tracker

/// The words, emojis and colors of the new design's Accounts
/// (``AccountsHomeScreen``).
struct AccountsHomeWords {
    let currency: CurrencyCode
    var locale: Locale = .current

    private func text(_ amount: Decimal) -> String {
        AmountFormat.amount(amount, currency: currency, locale: locale)
    }

    // MARK: Parts and accounts

    static func name(_ part: HavePart, homeHasMortgage: Bool = false) -> String {
        switch part {
        case .home: homeHasMortgage ? "Home, your part" : "Home"
        case .belongings: "Belongings"
        case .investments: "Investments"
        case .pension: "Pension"
        case .gold: "Gold"
        case .crypto: "Crypto"
        case .cash: "Cash"
        case .other: "Other"
        }
    }

    static func emoji(_ part: HavePart) -> String {
        switch part {
        case .home: "🏡"
        case .belongings: "🚗"
        case .investments: "📈"
        case .pension: "☂️"
        case .gold: "🪙"
        case .crypto: "₿"
        case .cash: "💳"
        case .other: "📦"
        }
    }

    static func color(_ part: HavePart) -> CategoryColor {
        switch part {
        case .home: .blue
        case .belongings: .pink
        case .investments: .violet
        case .pension: .teal
        case .gold: .orange
        case .crypto: .magenta
        case .cash: .yellow
        case .other: .green
        }
    }

    static func emoji(_ kind: AccountKind) -> String {
        switch kind {
        case .savings: "☔️"
        case .wallet: "👛"
        case .creditCard: "💠"
        case .taxPot: "🏛️"
        case .mortgage, .loan: "🏦"
        case .tfr: "💼"
        default: HavePart(kind: kind).map(emoji) ?? "📦"
        }
    }

    /// An account's color: its part's, and gray for a debt.
    static func color(_ kind: AccountKind) -> CategoryColor {
        kind.isLiability ? .grey : HavePart(kind: kind).map(color) ?? .grey
    }

    // MARK: Sentences

    /// "3.652 € more than in October", or with its year when that's another
    /// one: "in December 2025".
    func change(_ change: Decimal, since month: YearMonth, today: CalendarDate) -> AmountSentence {
        self.change(change, than: "in \(GoingWords.month(month, today: today, locale: locale))")
    }

    func changeInAYear(_ change: Decimal) -> AmountSentence { self.change(change, than: "a year ago") }

    func change(_ change: Decimal, than time: String) -> AmountSentence {
        // What shows as nothing is nothing.
        guard abs(change) >= 0.5 else { return AmountSentence("The same as \(time)") }
        return "\(amount: text(abs(change))) \(change > 0 ? "more" : "less") than \(time)"
    }

    /// "186.550 € of it can pay for a life without work." `nil` when that's
    /// all of it, or nothing.
    func paysForLife(_ plan: Decimal, of total: Decimal) -> AmountSentence? {
        guard plan > 0, plan < total else { return nil }
        return "\(amount: text(plan)) of it can pay for a life without work."
    }

    /// What's owed besides the blocks.
    func owed(_ amount: Decimal) -> AmountSentence? {
        guard amount > 0 else { return nil }
        return "What you owe on loans, \(amount: text(amount)), is taken off."
    }

    /// The parts that owe more than they have, which no block shows.
    func belowZero(_ have: WhatYouHave) -> [AmountSentence] {
        HavePart.allCases.compactMap { part in
            guard let amount = have.parts[part], amount <= -0.5 else { return nil }
            let name = Self.name(part, homeHasMortgage: have.homeHasMortgage)
            return "\(name): \(amount: text(-amount)) below zero, which is taken off too."
        }
    }

    static func budgetTitle(isOn: Bool) -> String { isOn ? "On budget" : "Off budget" }

    static func budgetNote(isOn: Bool) -> String {
        isOn ? "What goes in and out counts toward the month." : "Counts toward what you have and your date."
    }
}

/// What each part had over time, one on top of the other, for the chart.
struct HaveBands: Equatable {
    struct Point: Equatable {
        var date: CalendarDate
        var low: Double
        var high: Double
    }

    struct Band: Equatable, Identifiable {
        var part: HavePart
        var points: [Point]
        var id: HavePart { part }
    }

    /// From the bottom up: the home first and cash on top. Parts that never
    /// had anything are left out, and one below zero has no height.
    var bands: [Band] = []

    init(_ history: [WhatYouHave]) {
        var base = [Double](repeating: 0, count: history.count)
        for part in HavePart.allCases where history.contains(where: { ($0.parts[part] ?? 0) > 0 }) {
            var points: [Point] = []
            for (index, have) in history.enumerated() {
                let high = base[index] + max(0, (have.parts[part] ?? 0).doubleValue)
                points.append(Point(date: have.date, low: base[index], high: high))
                base[index] = high
            }
            bands.append(Band(part: part, points: points))
        }
    }
}
