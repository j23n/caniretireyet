import Foundation
import Importer
import Model
import Tracker

/// The words, the order and the search of a month's transactions
/// (``BudgetTransactionsView``, ``TransactionScreen``).
struct TransactionWords {
    let settings: LibrarySettings
    let accounts: [AccountID: Account]
    var locale: Locale = .current

    // MARK: A transaction

    /// The bank's text, on one line. Something paid from a wallet has none.
    static func title(of line: BankLine, in accounts: [AccountID: Account]) -> String {
        guard line.text.isEmpty else { return line.text }
        guard accounts[line.account]?.kind == .wallet else { return "No text" }
        return line.amount < 0 ? "Paid in cash" : "Cash"
    }

    /// Under the text: its category, or what else it is. A split one names
    /// each, and says so where only a part of it is listed.
    func detail(_ line: BudgetLine) -> String {
        let what = line.parts.isEmpty ? detail(line.kind, of: line.line) : names(line.parts)
        return line.isPart ? what + ", part of it" : what
    }

    /// "Shopping and Toys", the largest part first.
    func names(_ parts: [LinePart]) -> String {
        Wording.list(parts.sorted { abs($1.amount) < abs($0.amount) }.map { settings.category($0.category).name })
    }

    func detail(_ kind: BudgetLine.Kind, of line: BankLine) -> String {
        switch kind {
        case .spent(let category?): settings.category(category).name
        case .spent(nil): "Not sorted"
        case .cameIn: line.statementClass == .interest ? "Interest" : "Income"
        case .tax: "Tax"
        case .moved(let other): moved(to: other, isIn: line.amount > 0)
        case .oneOff: "One-off"
        case .notCounted: "Not counted"
        case .removed: "Removed"
        }
    }

    private func moved(to other: AccountID?, isIn: Bool) -> String {
        guard let name = other.flatMap({ accounts[$0]?.name }) else { return "Moved" }
        return "Moved \(isIn ? "from" : "to") \(name)"
    }

    func emoji(_ kind: BudgetLine.Kind) -> String {
        switch kind {
        case .spent(let category?): settings.category(category).effectiveEmoji
        case .spent(nil): "❔"
        case .cameIn: "💰"
        case .tax: "🏛️"
        case .moved: "🔁"
        case .oneOff: "🎁"
        case .notCounted: "➖"
        case .removed: "🗑️"
        }
    }

    /// The group whose color a transaction has; `nil` for one that isn't
    /// spending, or isn't sorted.
    func group(_ kind: BudgetLine.Kind) -> SpendingCategory? {
        guard case .spent(let category?) = kind else { return nil }
        return settings.category(settings.group(of: category))
    }

    /// What a transaction can be, as its page offers it. Spending that came
    /// in is money back, which lowers what its category spent.
    static func choice(_ statementClass: StatementClass, isIn: Bool) -> String {
        statementClass == .spending && isIn ? "Money back" : MonthText.kind(statementClass, other: nil)
    }

    /// Why a transaction isn't counted, when that isn't the person's choice.
    func whyNotCounted(_ line: BudgetLine, in month: BudgetMonth) -> String? {
        let id = line.line.account
        guard line.kind == .notCounted, line.line.statementClass != .ignore else { return nil }
        if month.unconverted.contains(id) {
            return "It isn’t counted: there’s no rate to convert it to \(month.currency.rawValue)."
        }
        guard month.cardsByPayment.contains(id) || month.cardsWaiting.contains(id) else { return nil }
        return "It isn’t counted: this month counts what was paid to \(accounts[id]?.name ?? "the card"), "
            + "since the card’s statements don’t cover all of it."
    }

    // MARK: The list

    /// A day's transactions, and what was spent on it.
    struct Day: Identifiable {
        var date: CalendarDate
        var lines: [BudgetLine]
        var spent: Decimal { lines.reduce(0) { $0 + $1.spent } }
        var id: CalendarDate { date }
    }

    /// `lines` by day, in their order.
    static func days(_ lines: [BudgetLine]) -> [Day] {
        var days: [Day] = []
        for line in lines {
            if days.last?.date == line.line.date {
                days[days.count - 1].lines.append(line)
            } else {
                days.append(Day(date: line.line.date, lines: [line]))
            }
        }
        return days
    }

    /// "30 November", with its year in a list that goes further back than
    /// the year of `today`.
    func day(_ date: CalendarDate, today: CalendarDate? = nil) -> String {
        let day = Date.FormatStyle.dateTime.day().month(.wide).locale(locale)
        return date.dateValue.formatted(today.map { $0.year != date.year } ?? false ? day.year() : day)
    }

    /// Those of `lines` with `search` in the bank's text, the note, the
    /// category or its group, whatever the case and accents.
    func found(_ search: String, in lines: [BudgetLine]) -> [BudgetLine] {
        let search = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !search.isEmpty else { return lines }
        return lines.filter { line in
            let groups = line.parts.map { settings.category(settings.group(of: $0.category)).name }
            let words = [line.line.text, line.line.note ?? "", detail(line), group(line.kind)?.name ?? ""] + groups
            return words.contains {
                $0.range(of: search, options: [.caseInsensitive, .diacriticInsensitive], locale: locale) != nil
            }
        }
    }

    /// "35 transactions, 2.788 € spent".
    func summary(_ lines: [BudgetLine], currency: CurrencyCode) -> AmountSentence {
        let count = Wording.count(lines.count, "transaction")
        let spent = lines.reduce(Decimal(0)) { $0 + $1.spent }
        guard spent != 0 else { return AmountSentence(count) }
        let amount = AmountFormat.amount(abs(spent), currency: currency, locale: locale)
        return spent > 0 ? "\(count), \(amount: amount) spent" : "\(count), \(amount: amount) came back"
    }

    /// Under the list: what went out that no transaction says.
    func withoutLine(_ amount: Decimal, currency: CurrencyCode) -> AmountSentence? {
        guard amount > 0 else { return nil }
        let text = AmountFormat.amount(amount, currency: currency, locale: locale)
        return "\(amount: text) more went out without a transaction: from totals you typed, or from a balance the "
            + "transactions don’t explain."
    }

    // MARK: The filters

    func title(_ filter: BudgetLineFilter) -> String {
        switch filter {
        case .all: "All"
        case .toCheck: "New"
        case .notSorted: "Not sorted"
        case .cameIn: "Came in"
        case .tax: "Tax"
        case .moved: "Moved"
        case .category(let id): settings.category(id).name
        case .notCounted: "Not counted"
        case .removed: "Removed"
        }
    }

    /// The filters of `month`: what isn't a group first and last, and its
    /// groups between them, in the library's order.
    func filters(_ month: BudgetMonth) -> [BudgetLineFilter] {
        let last: Set<BudgetLineFilter> = [.tax, .moved, .notCounted, .removed]
        let others = month.filters
        return others.filter { !last.contains($0) }
            + ordered(month.spending.entries.map(\.category)).map { .category($0) }
            + others.filter(last.contains)
    }

    /// The categories to choose from once `filter` is a group with several.
    func categories(_ filter: BudgetLineFilter, in month: BudgetMonth) -> [CategoryID] {
        guard case .category(let id) = filter else { return [] }
        let categories = month.spending.categories(in: month.spending.group(of: id)).map(\.category)
        return categories.count > 1 ? ordered(categories) : []
    }

    /// `filter` while `month` has something for it, else the group of its
    /// category, else all.
    func shown(_ filter: BudgetLineFilter, in month: BudgetMonth) -> BudgetLineFilter {
        guard case .category(let id) = filter else { return month.filters.contains(filter) ? filter : .all }
        if !month.lines(filter).isEmpty { return filter }
        let group = BudgetLineFilter.category(settings.group(of: id))
        return month.lines(group).isEmpty ? .all : group
    }

    /// What the list shows of `month`: ``shown(_:in:)`` and ``found(_:in:)``.
    func lines(_ filter: BudgetLineFilter, search: String, in month: BudgetMonth) -> [BudgetLine] {
        found(search, in: month.lines(shown(filter, in: month)))
    }

    private func ordered(_ ids: [CategoryID]) -> [CategoryID] {
        let order = settings.allCategories.map(\.id)
        func place(_ id: CategoryID) -> Int { order.firstIndex(of: id) ?? order.count }
        return ids.sorted { (place($0), $0) < (place($1), $1) }
    }

    // MARK: Others like it

    /// What *Always do this* does: to `similar` of the month's others, and
    /// when the account `remembers` it to the next ones. `nil` when there's nothing it would do.
    static func always(similar: Int, remembers: Bool) -> String? {
        let next = "The next ones you bring in are sorted like it."
        guard similar > 0 else { return remembers ? next : nil }
        let now = "Changes \(similar) more from this month that you haven’t checked."
        return remembers ? now + " " + next : now
    }
}
