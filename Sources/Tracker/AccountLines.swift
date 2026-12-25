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
        let shown = latest.map { Array(all.prefix($0)) } ?? all
        var counted: [BankLineKey: BudgetLine] = [:]
        for month in budgetMonths(Set(shown.map(\.date.yearMonth)).sorted(), in: library) {
            for line in month.lines where line.line.account == account { counted[line.id] = line }
        }
        return shown.map { line in
            counted[line.key] ?? BudgetLine(
                line: line, kind: .init(line.statementClass, category: line.spendingCategory, other: line.otherAccount),
                spent: 0, parts: line.countedParts)
        }
    }
}
