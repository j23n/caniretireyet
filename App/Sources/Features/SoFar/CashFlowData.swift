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

/// Lines from the same words, such as a shop's.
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

/// What one category, or *Not sorted*, shows on its page.
struct CategoryDetail: Hashable, Sendable {
    /// What was spent in it over the period.
    let total: Decimal
    /// What was spent a month; the total itself over a single month.
    let aMonth: Decimal
    /// What was spent a month the year before, when its lines were sorted.
    let aMonthBefore: Decimal?
    /// Its share of what was spent.
    let share: Decimal?
    /// Its lines, newest first.
    let lines: [CategorySpending.Line]
    /// The shops with the most spent, then how many lines and how much the
    /// others had.
    let places: [NamedLines]
    let otherPlaces: NamedLines?

    /// The most shops named one by one.
    static let mostPlaces = 4

    /// `category`'s page over `option`; *Not sorted*'s for `nil`. `before`
    /// is the year before's cash flow, for a year.
    init(_ category: CategoryID?, option: CashFlowOption, before: CashFlowOption?) {
        let flow = option.flow
        total = category.map(flow.categories.amount(of:)) ?? flow.notSorted
        aMonth = option.aMonth(total)
        aMonthBefore = category.flatMap { option.aMonthBefore($0, before: before) }
        share = flow.spent > 0 ? total / flow.spent : nil
        lines = category.map(flow.categories.lines(in:)) ?? flow.categories.unsortedLines
        let groups = NamedLines.grouped(lines.map { ($0.line.suggestedPhrase, $0.spent) })
        places = Array(groups.prefix(Self.mostPlaces))
        let others = groups.dropFirst(Self.mostPlaces)
        otherPlaces = others.isEmpty ? nil
            : NamedLines(name: "Others", amount: others.reduce(Decimal(0)) { $0 + $1.amount },
                         lines: others.reduce(0) { $0 + $1.lines })
    }
}

extension CashFlowOption {
    /// `amount` a month: over a single month as it is.
    func aMonth(_ amount: Decimal) -> Decimal {
        if case .month = period { return amount }
        return rate.perMonth(amount)
    }

    /// What `category` took a month the year before; `nil` unless this is a
    /// year and the year before has sorted lines.
    func aMonthBefore(_ category: CategoryID, before: CashFlowOption?) -> Decimal? {
        guard case .year = period, let before, !before.flow.categories.isEmpty else { return nil }
        return before.aMonth(before.flow.categories.amount(of: category))
    }

    /// The year before `year`, to compare a year's categories with; `nil`
    /// without money in and out recorded in it.
    static func yearBefore(_ year: Int, library: Library, valuator: Valuator) -> CashFlowOption? {
        guard let january = YearMonth(year: year - 1, month: 1), let december = YearMonth(year: year - 1, month: 12),
              let rate = valuator.savingsRate(from: january.firstDay, through: december.lastDay) else { return nil }
        return CashFlowOption(period: .year(year - 1), rate: rate, flow: valuator.cashFlow(in: library, of: rate))
    }

    /// Every month of the period, oldest first: a year's twelve, the 12 up
    /// to the period's end, or the month alone.
    var months: [YearMonth] {
        switch period {
        case .year(let year): (1...12).compactMap { YearMonth(year: year, month: $0) }
        case .month(let month): [month]
        case .lastTwelveMonths: (0..<12).reversed().map { rate.through.yearMonth.adding(months: -$0) }
        }
    }
}

/// A category's lines by the month of the value that counts them, newest
/// first, each month's total in the base currency: so a period's months add
/// up to its total, as *Money in and out*'s do.
enum CategoryLinesByMonth {
    struct Month: Hashable {
        let month: YearMonth
        let total: Decimal
        let lines: [CategorySpending.Line]
    }

    /// `lines`, newest first, by the month of the value that counts them.
    static func months(_ lines: [CategorySpending.Line]) -> [Month] {
        let byMonth = Dictionary(grouping: lines) { $0.countedOn.yearMonth }
        return byMonth.keys.sorted(by: >).map { month in
            let lines = (byMonth[month] ?? []).sorted { $0.line.key > $1.line.key }
            return Month(month: month, total: lines.reduce(Decimal(0)) { $0 + $1.spent }, lines: lines)
        }
    }
}
