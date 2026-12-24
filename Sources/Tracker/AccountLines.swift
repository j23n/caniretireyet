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

    /// What `account` was worth at each month's end, oldest first: the
    /// `count` months through the one `date` is in, which has its value on
    /// `date`. Starts with the account's first value.
    public func monthValues(of account: AccountID, through date: CalendarDate, count: Int,
                            in currency: ValueCurrency = .base) -> [MonthValue] {
        guard let first = firstRecordDate(of: account), first <= date else { return [] }
        var values: [MonthValue] = []
        var month = date.yearMonth
        while values.count < count, month >= first.yearMonth {
            let value = value(of: account, on: min(month.lastDay, date), in: currency)
            values.append(MonthValue(month: month, value: value?.knownValue ?? 0))
            month = month.previous
        }
        return values.reversed()
    }

    /// How much more `account` is worth on `date` than at the end of `month`;
    /// `nil` when it had no value by then, or wasn't open.
    public func change(of account: AccountID, since month: YearMonth, on date: CalendarDate,
                       in currency: ValueCurrency = .base) -> Decimal? {
        guard let first = firstRecordDate(of: account), first <= month.lastDay, month.lastDay < date,
              accounts[account]?.isOpen(on: month.lastDay) == true,
              let now = value(of: account, on: date, in: currency)?.knownValue,
              let before = value(of: account, on: month.lastDay, in: currency)?.knownValue else { return nil }
        return now - before
    }
}

/// What an account was worth at a month's end.
public struct MonthValue: Hashable, Sendable {
    public var month: YearMonth
    public var value: Decimal

    public init(month: YearMonth, value: Decimal) {
        self.month = month
        self.value = value
    }
}
