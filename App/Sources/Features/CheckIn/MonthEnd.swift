import Foundation
import Model
import Tracker

/// What a month still needs before you see what changed (UI.md, "The end of
/// a month"): a row for each account that takes something, and one for the
/// prices. Free of SwiftUI so it can be tested on Linux.
struct MonthEnd: Hashable, Sendable {
    /// What a row's button does.
    enum Action: Hashable, Sendable {
        case bringFiles
        /// Sorts the month's transactions without a category.
        case sort(YearMonth)
        /// Says the account has what it had.
        case same
        case type
        case count
        /// Says the broker's cash is what the trades lead to.
        case confirmCash(Decimal)
        /// Opens what doesn't add up, or failed.
        case look
    }

    /// What a row opens.
    enum Page: Hashable, Sendable {
        /// Typing a balance, from what it's estimated to be when it loses value.
        case balance(AccountID, estimate: Decimal? = nil)
        case count(AccountID)
        case lines(MonthRoute)
        case trades(BrokerageRoute)
        case sort(YearMonth)
        case prices
    }

    struct Row: Hashable, Sendable, Identifiable {
        enum Subject: Hashable, Sendable {
            case account(AccountID)
            case prices
        }

        var id: Subject
        var detail: AmountSentence
        /// What's left to do; `nil` once nothing is.
        var action: Action?
        var page: Page
        /// Whether the app is still working on it.
        var isWorking = false

        /// Whether nothing is left to do or to wait for.
        var isDone: Bool { action == nil && !isWorking }
    }

    /// Spending of an account that has no category yet, and the latest
    /// month with some.
    struct Unsorted: Hashable, Sendable {
        var count: Int
        var month: YearMonth
    }

    var date: CalendarDate
    /// The month it closes.
    var month: YearMonth
    var rows: [Row]
    /// The accounts valued from files that no file brought up to date.
    var keepingTheirValue: [AccountID]

    /// How many rows wait for the person.
    var left: Int { rows.count { $0.action != nil } }
    var isWorking: Bool { rows.contains(where: \.isWorking) }

    init(_ groups: CheckInGroups, library: Library, unsorted: [AccountID: Unsorted], prices: CheckInPriceStatus?,
         updated: some Sequence<AccountID>, locale: Locale = .current) {
        date = groups.date
        month = Self.month(after: groups.from, through: groups.date)
        let words = MonthEndWords(locale: locale)
        rows = groups.money.compactMap { month in
            library.accounts[month.account].map { Self.row(month, $0, library, unsorted[month.account], words) }
        }
        rows += groups.investments.compactMap { month in
            library.accounts[month.account].map { Self.row(month, $0, words) }
        }
        if let prices { rows.append(Self.row(prices)) }
        rows += groups.typed.compactMap { typed in
            library.accounts[typed.account].map { Self.row(typed, $0, library, from: groups.from, words) }
        }
        let updated = Set(updated)
        keepingTheirValue = groups.others.filter { !updated.contains($0) }
    }

    /// The month a check-in on `date` closes, after one on `from`.
    static func month(after from: CalendarDate?, through date: CalendarDate) -> YearMonth {
        guard let from else { return date.day > 15 ? date.yearMonth : date.yearMonth.previous }
        return BudgetMonth.months(after: from, through: date).last ?? date.yearMonth
    }

    /// Each account's unsorted spending dated after `from` through `date`,
    /// in `months`.
    static func unsorted(in months: [BudgetMonth], after from: CalendarDate?, through date: CalendarDate)
        -> [AccountID: Unsorted] {
        var found: [AccountID: Unsorted] = [:]
        for month in months {
            for line in SortQueue.unsorted(month).map(\.line) {
                guard line.date <= date, from.map({ $0 < line.date }) ?? true else { continue }
                let before = found[line.account]
                found[line.account] = Unsorted(count: (before?.count ?? 0) + 1,
                                               month: max(before?.month ?? month.month, month.month))
            }
        }
        return found
    }

    // MARK: The rows

    private static func row(_ month: AccountMonth, _ account: Account, _ library: Library, _ unsorted: Unsorted?,
                            _ words: MonthEndWords) -> Row {
        let lines = Page.lines(MonthRoute(account: account.id, through: month.through))
        func row(_ detail: AmountSentence, _ action: Action? = nil, _ page: Page) -> Row {
            Row(id: .account(account.id), detail: detail, action: action, page: page)
        }
        let count = month.lines.count { !$0.isRemoved }
        let typed = account.acceptsTypedValues ? Page.balance(account.id) : lines
        switch month.status {
        case .notDone:
            let last = library.valuations(for: account.id).last { $0.date < month.through }
            let detail = words.last(last, account)
            guard account.acceptsTypedValues else { return row(detail, .bringFiles, lines) }
            return row(detail, last?.balance == nil ? .type : .same, typed)
        case .needsBalance: return row(words.needsBalance(count), .look, lines)
        case .off(let difference): return row(words.off(count, by: difference, account.currency), .look, lines)
        case .typed, .balanceOnly: return row(words.balance(month.closing ?? 0, account), nil, typed)
        // Lines the app sorted itself need no look; only those it couldn't do.
        case .toCheck, .checked, .firstMonth:
            guard let unsorted else { return row(words.transactions(count), nil, lines) }
            return row(words.toSort(unsorted.count, of: count), .sort(unsorted.month), lines)
        }
    }

    private static func row(_ month: BrokerageMonth, _ account: Account, _ words: MonthEndWords) -> Row {
        let cash = month.cashFromTrades
        let action: Action? = switch month.status {
        case .checked: nil
        // Below zero, a trade is missing.
        case .notDone, .needsCash: cash < 0 ? .look : .confirmCash(cash)
        case .depositsToAdd, .off: .look
        }
        return Row(id: .account(account.id), detail: words.trades(month, account.currency), action: action,
                   page: .trades(BrokerageRoute(account: account.id, from: month.from, through: month.through)))
    }

    private static func row(_ prices: CheckInPriceStatus) -> Row {
        let detail: AmountSentence = switch prices.kind {
        case .fetching: "Getting the latest ones"
        case .updated: "All up to date"
        case .needsAttention: AmountSentence(prices.title)
        case .notFetched: "The latest known ones are used"
        }
        let isDone = prices.kind == .fetching || prices.kind == .updated
        return Row(id: .prices, detail: detail, action: isDone ? nil : .look, page: .prices,
                   isWorking: prices.kind == .fetching)
    }

    private static func row(_ typed: TypedCheckInAccount, _ account: Account, _ library: Library,
                            from: CalendarDate?, _ words: MonthEndWords) -> Row {
        func row(_ detail: AmountSentence, _ action: Action? = nil) -> Row {
            Row(id: .account(account.id), detail: detail, action: action,
                page: account.kind == .wallet ? .count(account.id) : .balance(account.id, estimate: typed.estimate))
        }
        if account.kind == .wallet {
            // Cash can only be counted now, so a count after the month's end closes the month too.
            let last = library.valuations(for: account.id).last
            let isCounted = last.map { value in from.map { value.date > $0 } ?? true } ?? false
            return row(words.last(last, account), isCounted ? nil : .count)
        }
        if let estimate = typed.estimate { return row(words.estimated(estimate, account)) }
        if typed.isUpdated, let balance = typed.last?.balance { return row(words.balance(balance, account)) }
        let stays = typed.last?.balance != nil && [.property, .belongings, .other].contains(account.kind)
        return row(words.last(typed.last, account), stays ? .same : .type)
    }
}
