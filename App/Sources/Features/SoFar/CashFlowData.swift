import Foundation
import Importer
import Model
import Tracker

/// The days So far's cash flow covers (UI.md, "Where your money went"): the
/// year on the page, its latest month, or the 12 months up to it.
enum CashFlowPeriod: Hashable, Sendable {
    case year(Int)
    case month(YearMonth)
    case lastTwelveMonths
}

/// The cash flow over one period, as So far's cards show it.
struct CashFlowOption: Hashable, Sendable {
    let period: CashFlowPeriod
    let rate: SavingsRate
    let flow: CashFlow

    /// The periods offered for `year`, whose pay is `yearRate` and whose
    /// last day is `end`: the year; the month of `end`; and, for the latest
    /// year before its 31 December, the 12 months up to `end`. One without
    /// money in and out recorded is left out.
    static func options(year: Int, rate yearRate: SavingsRate, end: CalendarDate, isLatest: Bool,
                        library: Library, valuator: Valuator) -> [CashFlowOption] {
        func option(_ period: CashFlowPeriod, _ rate: SavingsRate?) -> CashFlowOption? {
            rate.map { CashFlowOption(period: period, rate: $0, flow: valuator.cashFlow(in: library, of: $0)) }
        }
        let month = end.yearMonth
        let monthRate = valuator.savingsRate(from: month.firstDay, through: end)
        let endsYear = end.month == 12 && end.day == 31
        let twelve = isLatest && !endsYear ? valuator.savingsRate(overYearEndingOn: end) : nil
        return [option(.year(year), yearRate), option(.month(month), monthRate), option(.lastTwelveMonths, twelve)]
            .compactMap { $0 }
    }
}

/// Who paid what came in: a source the income lines name, and its amount.
struct IncomeSource: Hashable, Sendable {
    let name: String
    let amount: Decimal

    /// The most sources named one by one.
    static let most = 3

    /// The sources of `flow`'s income lines, the largest first, interest as
    /// one; what they leave of the money that reached your accounts is
    /// `rest`. `nil` when no line names one, or they add up to more than
    /// came in.
    static func sources(_ flow: CashFlow) -> (named: [IncomeSource], rest: Decimal)? {
        let groups = NamedLines.grouped(flow.incomeLines.map { income in
            (income.line.statementClass == .interest ? "Interest" : income.line.suggestedPhrase, income.amount)
        })
        let total = groups.reduce(Decimal(0)) { $0 + $1.amount }
        guard !groups.isEmpty, total <= flow.pay.moneyIn else { return nil }
        let named = groups.prefix(most).map { IncomeSource(name: $0.name, amount: $0.amount) }
        return (named, flow.pay.moneyIn - named.reduce(Decimal(0)) { $0 + $1.amount })
    }
}

/// Lines from the same words, such as an employer's.
struct NamedLines: Hashable, Sendable {
    let name: String
    let amount: Decimal
    let lines: Int

    /// `lines` by name, ignoring case, the largest amount first, then by
    /// name. A line without text is "No text".
    static func grouped(_ lines: [(name: String, amount: Decimal)]) -> [NamedLines] {
        var groups: [String: NamedLines] = [:]
        for line in lines {
            let name = line.name.isEmpty ? "No text" : line.name
            let key = name.lowercased()
            let group = groups[key]
            groups[key] = NamedLines(name: group?.name ?? name, amount: (group?.amount ?? 0) + line.amount,
                                     lines: (group?.lines ?? 0) + 1)
        }
        return groups.values.sorted { ($1.amount, $0.name) < ($0.amount, $1.name) }
    }
}
