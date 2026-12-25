import Foundation
import Model

/// One thing you hold, over every account in net worth: an instrument, all
/// of your cash, or an account whose value isn't split into parts, such as
/// a pension fund or a home (UI.md, "Accounts").
public struct HeldItem: Hashable, Sendable, Identifiable {
    public enum Kind: Hashable, Sendable {
        case instrument(InstrumentID)
        /// Current and savings accounts, wallets, and the cash held with
        /// positions.
        case cash
        /// An account recorded as a balance that isn't cash.
        case account(AccountID)
    }

    /// What one account holds of it.
    public struct Part: Hashable, Sendable, Identifiable {
        public let account: AccountID
        /// The value in the base currency.
        public let value: Decimal

        public var id: AccountID { account }
    }

    public let kind: Kind
    /// The value in the base currency.
    public let value: Decimal
    /// The value as a fraction of everything held.
    public let share: Double
    /// The accounts that hold some, the one with the most first.
    public let parts: [Part]

    public var id: Kind { kind }
}

extension Valuator {
    /// What the accounts in net worth hold on `date`, the largest value
    /// first. Debts, and what has no value above zero, are left out.
    public func heldItems(on date: CalendarDate) -> [HeldItem] {
        var values: [HeldItem.Kind: [AccountID: Decimal]] = [:]
        for value in netWorth(on: date).accounts {
            guard let account = accounts[value.account], !account.kind.isLiability else { continue }
            for component in value.components {
                guard let amount = component.value else { continue }
                let kind: HeldItem.Kind = switch component.kind {
                case .position(let instrument): .instrument(instrument)
                case .cash: .cash
                case .balance: account.group == .cash ? .cash : .account(account.id)
                }
                values[kind, default: [:]][account.id, default: 0] += amount
            }
        }
        let totals = values.mapValues { $0.values.reduce(0, +) }.filter { $0.value > 0 }
        let whole = totals.values.reduce(0, +)
        return totals.map { kind, total in
            let parts = values[kind, default: [:]].filter { $0.value != 0 }
                .sorted { ($0.value, $1.key) > ($1.value, $0.key) }
                .map { HeldItem.Part(account: $0.key, value: $0.value) }
            return HeldItem(kind: kind, value: total, share: (total / whole).doubleValue, parts: parts)
        }.sorted { ($0.value, $1.firstAccount) > ($1.value, $0.firstAccount) }
    }
}

private extension HeldItem {
    /// What decides between two of the same value.
    var firstAccount: String { parts.first?.account.rawValue ?? "" }
}
