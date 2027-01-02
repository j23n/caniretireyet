import Foundation
import Model

extension BudgetLine.Kind {
    /// What a line counts as by its class alone, for one no budget month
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
    /// first, or the `latest` few of them. Each is what its month's budget
    /// counts it as; one of a month that doesn't count the account is what
    /// its class says, with nothing spent.
    public func lines(of account: AccountID, latest: Int? = nil, in library: Library) -> [BudgetLine] {
        let all = library.lines(for: account).filter { !$0.isRemoved }.sorted { $1.key < $0.key }
        return counted(latest.map { Array(all.prefix($0)) } ?? all, in: library)
    }

    /// The bank lines of every account in `library` that weren't removed,
    /// newest first, or the `latest` few of them, as ``lines(of:latest:in:)``
    /// has them.
    public func lines(latest: Int? = nil, in library: Library) -> [BudgetLine] {
        let all = library.months.values.flatMap(\.lines).filter { !$0.isRemoved }
            .sorted { $1.key < $0.key }
        return counted(latest.map { Array(all.prefix($0)) } ?? all, in: library)
    }

    /// `shown` as the budgets of their months count them.
    private func counted(_ shown: [BankLine], in library: Library) -> [BudgetLine] {
        var counted: [BankLineKey: BudgetLine] = [:]
        for month in budgetMonths(Set(shown.map(\.date.yearMonth)).sorted(), in: library) {
            for line in month.lines { counted[line.id] = line }
        }
        return shown.map { line in
            counted[line.key] ?? BudgetLine(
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
    /// before.
    public func accountsToMoveMoney(of line: BankLine) -> [Account] {
        accounts.values.filter { account in
            account.id != line.account
                && (account.closed.map { line.date <= $0 } ?? true || account.id == line.otherAccount)
        }
        .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }
}
