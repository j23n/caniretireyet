import Foundation
import Model
import Tracker

/// An account's number as you type it in a check-in (UI.md, "Check-in"):
/// the fields of ``CheckInNumberSheet``, and the number they make.
struct CheckInNumberForm: Hashable, Sendable {
    /// One of its amounts.
    enum Field: Hashable, Sendable, CaseIterable {
        case worth, cameIn, movedOut, paidIn
    }

    let missing: MissingNumber
    let isLiability: Bool
    private let locale: Locale
    /// What each field holds.
    private var texts: [Field: String] = [:]
    /// What was paid in as the sheet opened: what other accounts moved to it.
    private let startingPaidIn: String

    init(_ missing: MissingNumber, of account: Account, locale: Locale = .current) {
        self.missing = missing
        self.locale = locale
        isLiability = account.kind.isLiability
        startingPaidIn = missing.movedIn == 0 ? "" : AmountInput.text(for: missing.movedIn, locale: locale)
        texts[.paidIn] = startingPaidIn
    }

    /// The fields it has, in the sheet's order. Every amount but what it's
    /// worth may be left empty, which is 0.
    var fields: [Field] {
        switch missing.asks {
        case .worth: [.worth]
        case .spending: [.worth, .cameIn, .movedOut]
        case .interest, .markets: [.worth, .paidIn]
        case .holdings: [.paidIn]
        }
    }

    subscript(field: Field) -> String {
        get { texts[field] ?? "" }
        set { texts[field] = newValue }
    }

    /// Whether what it holds is confirmed as it is, with nothing typed.
    var isConfirmed: Bool { missing.asks == .holdings && self[.paidIn] == startingPaidIn }

    /// The number the fields make; `nil` while one can't be read or the
    /// account's worth is missing.
    var number: TypedNumber? {
        guard let paidIn = amount(.paidIn), let cameIn = amount(.cameIn), let movedOut = amount(.movedOut) else {
            return nil
        }
        if missing.asks == .holdings { return TypedNumber(worth: missing.worth + paidIn, paidIn: paidIn) }
        guard let worth = AmountInput.balance(from: self[.worth], isLiability: isLiability, locale: locale) else {
            return nil
        }
        return TypedNumber(worth: worth, cameIn: cameIn, movedOut: movedOut, paidIn: paidIn)
    }

    /// What the typed amounts leave: what was spent, the interest, or what
    /// markets did (``Tracker/MissingNumber/rest(_:)``).
    var rest: Decimal? { number.flatMap { missing.rest($0) } }

    /// Whether the number can be saved: nothing less than zero was spent.
    var isReady: Bool {
        guard let number else { return false }
        return missing.asks != .spending || number.cameIn >= 0 && (missing.rest(number) ?? 0) >= 0
    }

    private func amount(_ field: Field) -> Decimal? {
        switch AmountInput.parse(self[field], locale: locale) {
        case .empty: 0
        case .value(let value): value
        case .unreadable: nil
        }
    }
}
