import Foundation
import Model

/// Where the money that came in over a period went (PROGRESS.md, "Where
/// your money went"), as So far's cash flow draws it from left to right:
/// what came in (the pay that reached your accounts and what went into
/// pensions) splits into tax, what was spent and what the pay saved. What
/// was spent splits into its categories and what isn't sorted; what was
/// saved, the one-offs with it, into the account groups it went to.
///
/// Every number is the savings rate's (``SavingsRate``), so the flow adds up
/// to *Your pay*: what was spent is what came in less the tax and what the
/// pay saved, never the lines added up, and the categories only split it.
/// In the base currency.
public struct CashFlow: Hashable, Sendable {
    /// What came in, as ``SavingsRate`` counts it.
    public var pay: WhatMoved.Pay
    /// What was spent in each group of categories (``CategorySpending``).
    public var categories: CategorySpending
    /// An income line: what it brought in, in the base currency.
    public struct IncomeLine: Hashable, Sendable {
        public var line: BankLine
        public var amount: Decimal

        public init(line: BankLine, amount: Decimal) {
            self.line = line
            self.amount = amount
        }
    }

    /// The income lines that what reached your accounts counts, sorted by
    /// key: they say who paid. Interest is one only in an account that
    /// doesn't record it apart.
    public var incomeLines: [IncomeLine]

    /// What one account group saved.
    public struct GroupSaved: Hashable, Sendable {
        public var group: AccountGroup
        public var amount: Decimal

        public init(group: AccountGroup, amount: Decimal) {
            self.group = group
            self.amount = amount
        }
    }

    /// What each account group saved (``SavingsRate/savedByAccount``), the
    /// groups in their order, without those that saved exactly nothing.
    public var savedByGroup: [GroupSaved]

    public init(pay: WhatMoved.Pay, categories: CategorySpending, savedByGroup: [GroupSaved],
                incomeLines: [IncomeLine] = []) {
        self.pay = pay
        self.incomeLines = incomeLines.sorted { $0.line.key < $1.line.key }
        self.categories = categories
        self.savedByGroup = savedByGroup.filter { $0.amount != 0 }.sorted { $0.group < $1.group }
    }

    /// What was spent (``WhatMoved/Pay/spent``).
    public var spent: Decimal { pay.spent }

    /// What was spent that no category explains: what was spent less what
    /// the categories add up to. Below zero when the lines sorted add up to
    /// more than was spent, usually because some income or a transfer
    /// wasn't recorded.
    public var notSorted: Decimal { spent - categories.sorted }

    /// Whether the flow can be drawn: something came in, and neither the
    /// tax, what was spent nor what the pay saved is below zero.
    public var canBeDrawn: Bool {
        pay.cameIn > 0 && pay.tax >= 0 && pay.spent >= 0 && pay.savedFromPay >= 0 && pay.oneOffs >= 0
    }

    /// Whether what was spent can be split into its categories: there are
    /// some, each above zero, and together they're no more than was spent.
    public var splitsSpending: Bool {
        !categories.isEmpty && categories.entries.allSatisfy { $0.amount > 0 } && notSorted >= 0
    }

    /// Whether what was saved can be split into the groups it went to:
    /// more than one, each above zero.
    public var splitsSaved: Bool {
        savedByGroup.count > 1 && savedByGroup.allSatisfy { $0.amount > 0 }
    }
}

extension Valuator {
    /// The cash flow over the days `rate` covers: its pay, the categories
    /// of the spending lines its money in and out counts
    /// (``categorySpending(in:of:)``), its income lines, and what each
    /// account group saved.
    public func cashFlow(in library: Library, of rate: SavingsRate) -> CashFlow {
        var byGroup: [AccountGroup: Decimal] = [:]
        for (id, amount) in rate.savedByAccount {
            let group = accounts[id].map(\.group) ?? .other
            byGroup[group, default: 0] += amount
        }
        let income = countedLines(in: library, from: rate.moneyInOut.from, through: rate.moneyInOut.through,
                                  accounts: cameInAccounts) { line, kind in
            guard line.amount > 0 else { return false }
            return line.statementClass == .income || (line.statementClass == .interest && !kind.recordsInterest)
        }
        return CashFlow(pay: rate.pay, categories: categorySpending(in: library, of: rate),
                        savedByGroup: byGroup.map { CashFlow.GroupSaved(group: $0.key, amount: $0.value) },
                        incomeLines: income.lines.map { CashFlow.IncomeLine(line: $0.line, amount: $0.amount) })
    }
}
