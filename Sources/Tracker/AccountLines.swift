import Foundation
import Model

extension MonthLine.Kind {
    /// What a line counts as by its class alone, for one no month
    /// counts.
    public init(_ statementClass: StatementClass, category: CategoryID?, other: AccountID?) {
        self = switch statementClass {
        case .spending: .spent(category)
        case .income, .interest: .cameIn
        case .tax: .tax
        case .transfer: .moved(other)
        case .oneOff: .oneOff
        default: .notCounted
        }
    }
}

extension Valuator {
    /// The bank lines of `account` in `library` that weren't removed, newest
    /// first, or the `latest` few of them. Each is what its month
    /// counts it as; one of a month that doesn't count the account is what
    /// its class says, with nothing spent.
    public func lines(of account: AccountID, latest: Int? = nil, in library: Library) -> [MonthLine] {
        let all = library.lines(for: account).filter { !$0.isRemoved }.sorted { $1.key < $0.key }
        return counted(latest.map { Array(all.prefix($0)) } ?? all, in: library)
    }

    /// The bank lines of every account in `library` that weren't removed,
    /// newest first, or the `latest` few of them, as ``lines(of:latest:in:)``
    /// has them.
    public func lines(latest: Int? = nil, in library: Library) -> [MonthLine] {
        let all = library.months.values.flatMap(\.lines).filter { !$0.isRemoved }
            .sorted { $1.key < $0.key }
        return counted(latest.map { Array(all.prefix($0)) } ?? all, in: library)
    }

    /// `shown` as their months count them.
    private func counted(_ shown: [BankLine], in library: Library) -> [MonthLine] {
        var counted: [BankLineKey: MonthLine] = [:]
        for month in spendingMonths(Set(shown.map(\.date.yearMonth)).sorted(), in: library) {
            for line in month.lines { counted[line.id] = line }
        }
        return shown.map { line in
            counted[line.key] ?? MonthLine(
                line: line, kind: .init(line.statementClass, category: line.spendingCategory, other: line.otherAccount),
                spent: 0, parts: line.countedParts)
        }
    }
}

extension Library {
    /// The accounts the money of `line` can have moved to or from, by name:
    /// every other one that isn't closed by its day, and the one it names
    /// already. One that opened later is there too: an account added by hand
    /// opens on the day it's added, such as a wallet that cash went into
    /// before. What it's worth on its first day has that money in it already.
    public func accountsToMoveMoney(of line: BankLine) -> [Account] {
        accounts.values.filter { account in
            account.id != line.account
                && (account.closed.map { line.date <= $0 } ?? true || account.id == line.otherAccount)
        }
        .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }
}

/// What money moved to another account counts as in its month
/// (docs/PROGRESS.md, "A month of spending").
public enum MoveEffect: Hashable, Sendable {
    /// Neither came in nor spent: it stays in the spending accounts, or comes back to them.
    case neither
    /// It left the spending accounts, so the month kept it.
    case saved
    /// It paid off a loan or a mortgage.
    case spent
    /// It paid a credit card: spent, unless the card's own purchases count.
    case paidCard
    /// It was set aside for tax.
    case tax
}

extension Library {
    /// What the money of `line` counts as when it moved to or from `other`;
    /// `nil` for none of the person's accounts.
    public func effect(ofMoving line: BankLine, to other: AccountID?) -> MoveEffect {
        guard let other = other.flatMap({ accounts[$0] }), line.amount < 0,
              accounts[line.account]?.isSpendingAccount == true
        else { return .neither }
        if other.kind == .creditCard { return .paidCard }
        if other.kind.isLiability { return .spent }
        if other.isSpendingAccount { return .neither }
        return other.kind == .taxPot ? .tax : .saved
    }
}
