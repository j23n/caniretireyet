import Foundation
import Model
import Tracker

/// A category's row on Spending: what was spent on it in a month, or over a
/// year in a month on average.
struct SpendingRow: Hashable, Identifiable {
    /// `nil` for what has no category.
    let category: CategoryID?
    let amount: Decimal

    var id: String { category?.rawValue ?? "" }

    /// Its bar, as a share of `largest`, the most any row has.
    func share(of largest: Decimal) -> Double {
        largest > 0 ? max(0, min(1, (amount / largest).doubleValue)) : 0
    }

    /// What `months` spent on each category, the most first, then what has
    /// none.
    static func rows(_ months: [SpendingMonth]) -> [SpendingRow] {
        guard !months.isEmpty else { return [] }
        let count = Decimal(months.count)
        let groups = Dictionary(months.flatMap { $0.spending.entries.map { ($0.category, $0.amount) } },
                                uniquingKeysWith: +)
        var rows = groups.sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .map { SpendingRow(category: $0.key, amount: $0.value / count) }
        let rest = months.reduce(0) { $0 + $1.notSorted } / count
        if rest != 0 { rows.append(SpendingRow(category: nil, amount: rest)) }
        return rows
    }
}

/// The words of Spending (UI.md, "Spending").
struct SpendingWords {
    let settings: LibrarySettings
    let currency: CurrencyCode
    var locale: Locale = .current
    var today: CalendarDate = .today()

    func amount(_ amount: Decimal) -> String { AmountFormat.amount(amount, currency: currency, locale: locale) }

    func name(_ category: CategoryID?) -> String { category.map { settings.category($0).name } ?? Self.noCategory }

    func emoji(_ category: CategoryID?) -> String { category.map { settings.category($0).effectiveEmoji } ?? "🏷️" }

    /// What's spent without a category.
    static let noCategory = "No category yet"

    /// "November", and "November 2025" for another year's.
    func month(_ month: YearMonth) -> String {
        month.year == today.year ? AmountFormat.monthName(month.firstDay, locale: locale)
            : month.firstDay.dateValue.formatted(.dateTime.month(.wide).year().locale(locale))
    }

    /// "2026 so far" until December has its amounts, then "2026".
    static func title(of year: SpendingYear) -> String {
        (year.months.last?.month.month ?? 12) < 12 ? "\(year.year) so far" : "\(year.year)"
    }

    /// Under what a month cost: "of 3.800 € planned for December", or "in
    /// December" without a plan. Over the plan: "in December, 3.800 € was
    /// planned".
    func planned(_ planned: Decimal?, in month: SpendingMonth) -> AmountSentence {
        let name = self.month(month.month)
        guard let planned else { return AmountSentence("in \(name)") }
        return month.spent > planned ? "in \(name), \(amount: amount(planned)) was planned"
            : "of \(amount: amount(planned)) planned for \(name)"
    }

    /// "N" for November, under a bar.
    static func letter(_ month: YearMonth, locale: Locale = .current) -> String {
        month.firstDay.dateValue.formatted(.dateTime.month(.narrow).locale(locale))
    }

    /// Under the year's name: "45.144 € spent, 4.104 € a month".
    func spent(in year: SpendingYear) -> AmountSentence? {
        let recorded = year.months.drop(while: \.isEmpty)
        guard !recorded.isEmpty else { return nil }
        let spent = recorded.reduce(0) { $0 + $1.spent }
        return "\(amount: amount(spent)) spent, \(amount: amount(spent / Decimal(recorded.count))) a month"
    }

    /// Beside *Sort*: what has no category.
    func notSorted(_ months: [SpendingMonth]) -> AmountSentence? {
        let lines = months.flatMap(SortQueue.unsorted)
        guard !lines.isEmpty else { return nil }
        guard months.count == 1 else {
            return AmountSentence("\(Wording.count(lines.count, "transaction")) \(lines.count == 1 ? "has" : "have") no category yet.")
        }
        return "\(amount: amount(lines.reduce(0) { $0 + $1.spent })) has no category yet."
    }

    /// What a month's amounts leave out.
    func missing(_ month: SpendingMonth, accounts: [AccountID: Account]) -> [AmountSentence] {
        func names(_ ids: [AccountID]) -> String { Wording.list(ids.map { accounts[$0]?.name ?? $0.rawValue }) }
        var notes: [AmountSentence] = []
        if !month.cardsWaiting.isEmpty {
            notes.append(AmountSentence("What you bought with \(names(month.cardsWaiting)) comes with the next "
                + "statement, so it’s missing here."))
        }
        if !month.unrecorded.isEmpty {
            let balances = month.unrecorded.count == 1 ? "The balance of" : "The balances of"
            notes.append(AmountSentence("\(balances) \(names(month.unrecorded)) changed, and nothing says why."))
        }
        if !month.unconverted.isEmpty {
            notes.append(AmountSentence("Some amounts of \(names(month.unconverted)) couldn’t be converted to "
                + "\(month.currency.rawValue), so they’re left out."))
        }
        if month.oneOffs < 0 {
            notes.append("\(amount: amount(-month.oneOffs)) went out as a one-off. It isn’t counted as spent.")
        }
        return notes
    }

    /// For a year with months that leave something out.
    func missing(_ year: SpendingYear) -> [AmountSentence] {
        let months = year.months.filter {
            !$0.cardsWaiting.isEmpty || !$0.unrecorded.isEmpty || !$0.unconverted.isEmpty
        }
        guard !months.isEmpty else { return [] }
        let names = months.map { AmountFormat.monthName($0.month.firstDay, locale: locale) }
        return [AmountSentence("Something is missing in \(Wording.list(names)). Open "
            + (names.count == 1 ? "the month" : "a month") + " to see what.")]
    }
}
