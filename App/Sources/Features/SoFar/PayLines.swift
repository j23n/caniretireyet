import Foundation
import Glance
import Model
import Tracker

/// A line of what moved the money, as on the year's *Pay* tile: what it is
/// and its amount, signed by what it did to the money: tax and spent are
/// below zero.
struct PayLine: Hashable, Sendable, Identifiable {
    enum Kind: Hashable, Sendable {
        case cameIn, pension, tax, spent, saved, markets, oneOff, total
    }

    let kind: Kind
    let amount: Decimal
    /// Whether it adds up the lines above it, such as *You saved*.
    var isSum = false

    var id: Kind { kind }

    var title: String {
        switch kind {
        case .cameIn: "Came in"
        case .pension: "Pension"
        case .tax: "Tax"
        case .spent: "Spent"
        case .saved: "You saved"
        case .markets: "Markets"
        case .oneOff: "One-off"
        case .total: "Net worth"
        }
    }
}

/// The *Pay* tile's lines and ring, from Tracker's `WhatMoved`, which add
/// up exactly.
enum PayLines {
    /// What came in, the tax and what was spent, which leave what the pay
    /// saved, then the one-offs, then what was saved. The pension
    /// contributions are a line of their own when there are some; tax and
    /// the one-offs only when there are some.
    static func payLines(_ pay: WhatMoved.Pay) -> [PayLine] {
        var lines = [PayLine(kind: .cameIn, amount: pay.moneyIn)]
        if pay.pension != 0 { lines.append(PayLine(kind: .pension, amount: pay.pension)) }
        if pay.tax != 0 { lines.append(PayLine(kind: .tax, amount: -pay.tax)) }
        lines.append(PayLine(kind: .spent, amount: -pay.spent))
        if pay.oneOffs != 0 { lines.append(PayLine(kind: .oneOff, amount: pay.oneOffs)) }
        lines.append(PayLine(kind: .saved, amount: pay.saved, isSum: true))
        return lines
    }

    /// The pay tile's ring: what the pay saved, what was spent and paid in
    /// tax, each as a share of what came in, as far as they're above zero.
    /// The one-offs aren't in it: they didn't come in.
    static func ring(_ pay: WhatMoved.Pay) -> [(kind: PayLine.Kind, share: Double)] {
        let parts: [(PayLine.Kind, Decimal)] = [(.saved, pay.savedFromPay), (.spent, pay.spent),
                                                (.tax, pay.tax)]
        let positive = parts.map { ($0.0, max($0.1, 0)) }
        let total = positive.reduce(Decimal(0)) { $0 + $1.1 }
        guard total > 0 else { return [] }
        return positive.filter { $0.1 > 0 }.map { (kind: $0.0, share: ($0.1 / total).doubleValue) }
    }
}
