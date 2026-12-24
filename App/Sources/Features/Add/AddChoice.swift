import Foundation
import Model
import Tracker

/// What the "+" of the new design adds, in the order of its tiles
/// (``AddScreen``).
enum AddChoice: Hashable, Sendable, CaseIterable, Identifiable {
    case files, cash, balance, trade, somethingAhead, account

    var id: Self { self }

    var title: String {
        switch self {
        case .files: "Files from the bank"
        case .cash: "Paid in cash"
        case .balance: "A balance"
        case .trade: "A trade"
        case .somethingAhead: "Something ahead"
        case .account: "An account"
        }
    }

    var detail: String {
        switch self {
        case .files: "Drop in as many as you like"
        case .cash: "Amount, then a category"
        case .balance: "For accounts without files"
        case .trade: "Bought, sold, dividend"
        case .somethingAhead: "See what it does to your date"
        case .account: "A bank, a home, a loan"
        }
    }

    var emoji: String {
        switch self {
        case .files: "📄"
        case .cash: "💵"
        case .balance: "✍️"
        case .trade: "📈"
        case .somethingAhead: "⛵️"
        case .account: "🏦"
        }
    }

    var color: CategoryColor {
        switch self {
        case .files: .blue
        case .cash: .yellow
        case .balance: .teal
        case .trade: .violet
        case .somethingAhead: .pink
        case .account: .orange
        }
    }

    /// What an account's page offers for the same; `nil` for what isn't
    /// about one account.
    private var step: AccountStep? {
        switch self {
        case .cash: .count
        case .balance: .typeBalance
        case .trade: .trade
        case .files, .somethingAhead, .account: nil
        }
    }

    /// The accounts it can be for: the open wallets, or the open ones whose
    /// balance is typed, or that record trades. Empty for what isn't about one account.
    func accounts(in library: Library, on today: CalendarDate) -> [Account] {
        guard let step else { return [] }
        return library.accounts.values.filter { $0.isOpen(on: today) && AccountStep($0) == step }.sortedForDisplay()
    }

    /// Whether there's anything to add it to: an account for a balance or a
    /// trade, a plan for something ahead.
    func isOffered(in library: Library, on today: CalendarDate) -> Bool {
        switch self {
        // Without a wallet, paying in cash makes one first.
        case .files, .cash, .account: true
        case .balance, .trade: !accounts(in: library, on: today).isEmpty
        case .somethingAhead: !library.plans.isEmpty
        }
    }
}
