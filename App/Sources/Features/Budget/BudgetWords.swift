import Foundation
import Model
import Planner
import Tracker

/// A category's row on Budget: what it spent of its budget, or what it has
/// saved up of what it saves up to. Over a year it's a month's average.
struct BudgetRow: Hashable, Identifiable {
    /// What's worth saying beside the name.
    enum Note: Hashable {
        case over(Decimal)
        case fillingUp
        case full
        /// It saves up, and spent some of it.
        case spent(Decimal)
    }

    /// `nil` for everything else.
    let category: CategoryID?
    /// What was spent, or for one that saves up what's saved.
    let amount: Decimal
    /// Its budget, or what it's full at; `nil` for neither.
    let of: Decimal?
    let note: Note?
    /// Whether ``amount`` is what's saved up.
    let isSaved: Bool

    var id: String { category?.rawValue ?? "" }

    /// The bar, as shares of its width: up to the budget, and over it.
    /// Without a budget it's against `largest`, the most any row has.
    func bar(largest: Decimal) -> (within: Double, over: Double) {
        guard let of, of > 0 else {
            return (largest > 0 ? max(0, min(1, (amount / largest).doubleValue)) : 0, 0)
        }
        if isSaved { return (max(0, min(1, (amount / of).doubleValue)), 0) }
        return BudgetUse(spent: amount, budget: of).bar
    }

    /// The month's rows, in the order of its budgets. `fullAt` has what each
    /// group saves up to.
    static func rows(_ result: BudgetResult, fullAt: [CategoryID: Decimal]) -> [BudgetRow] {
        result.rows.map { row in
            guard let filling = row.filling else { return BudgetRow(row.category, row.use) }
            return BudgetRow(row.category, filling, fullAt: row.category.flatMap { fullAt[$0] }, saysSpent: true)
        }
    }

    /// The year's rows: what each spent a month, on average, in the order of
    /// the latest month's budgets. One that saves up has what's saved now.
    static func rows(_ results: [BudgetResult], fullAt: [CategoryID: Decimal]) -> [BudgetRow] {
        guard let last = results.last else { return [] }
        let count = Decimal(results.count)
        return last.rows.map { row in
            if let filling = row.filling {
                return BudgetRow(row.category, filling, fullAt: row.category.flatMap { fullAt[$0] }, saysSpent: false)
            }
            let uses = results.flatMap(\.rows).filter { $0.category == row.category }.map(\.use)
            return BudgetRow(row.category, BudgetUse(spent: uses.reduce(0) { $0 + $1.spent } / count,
                                                     budget: uses.reduce(0) { $0 + $1.budget } / count))
        }
    }

    /// What was spent on each category without budgets, the most first, and
    /// what has none.
    static func rows(_ months: [BudgetMonth]) -> [BudgetRow] {
        guard !months.isEmpty else { return [] }
        let count = Decimal(months.count)
        let groups = Dictionary(months.flatMap { $0.spending.entries.map { ($0.category, $0.amount) } },
                                uniquingKeysWith: +)
        var rows = groups.sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .map { BudgetRow($0.key, BudgetUse(spent: $0.value / count, budget: 0)) }
        let rest = months.reduce(0) { $0 + $1.notSorted } / count
        if rest != 0 { rows.append(BudgetRow(nil, BudgetUse(spent: rest, budget: 0))) }
        return rows
    }
}

extension BudgetRow {
    /// What was spent on it against its budget, if it has one.
    init(_ category: CategoryID?, _ use: BudgetUse) {
        self.category = category
        amount = use.spent
        of = use.budget > 0 ? use.budget : nil
        isSaved = false
        note = if use.budget > 0, case .over(let over) = use.standing { .over(over) } else { nil }
    }

    /// What it has saved up after the month `filling`.
    init(_ category: CategoryID?, _ filling: FillingUp.Month, fullAt: Decimal?, saysSpent: Bool) {
        self.category = category
        amount = filling.saved
        of = fullAt
        isSaved = true
        note = if filling.over > 0, saysSpent {
            .over(filling.over)
        } else if filling.taken > 0, saysSpent {
            .spent(filling.spent)
        } else if let fullAt, filling.saved >= fullAt {
            .full
        } else {
            .fillingUp
        }
    }
}

extension LibrarySettings {
    /// What each group that saves up is full at.
    var fullAt: [CategoryID: Decimal] {
        allGroups.reduce(into: [:]) { $0[$1.id] = $1.fullAt }
    }
}

/// The words of Budget (UI.md, "Budget").
struct BudgetWords {
    let settings: LibrarySettings
    let currency: CurrencyCode
    var locale: Locale = .current
    var today: CalendarDate = .today()
    /// The plan's spending: a line apart from the library's categories has
    /// its own name and emoji.
    var spending: PlanSpending?

    func amount(_ amount: Decimal) -> String { AmountFormat.amount(amount, currency: currency, locale: locale) }

    func name(_ category: CategoryID?) -> String { category.map { shown($0).name } ?? Self.everythingElse }

    func emoji(_ category: CategoryID?) -> String { category.map { shown($0).effectiveEmoji } ?? "🏷️" }

    private func shown(_ category: CategoryID) -> SpendingCategory {
        spending.map { settings.category(category, in: $0) } ?? settings.category(category)
    }

    static let everythingElse = "Everything else"

    /// "November", and "November 2025" for another year's.
    func month(_ month: YearMonth) -> String {
        month.year == today.year ? AmountFormat.monthName(month.firstDay, locale: locale)
            : month.firstDay.dateValue.formatted(.dateTime.month(.wide).year().locale(locale))
    }

    /// "2026 so far" until December has its amounts, then "2026".
    static func title(of year: BudgetYear) -> String {
        (year.months.last?.month.month ?? 12) < 12 ? "\(year.year) so far" : "\(year.year)"
    }

    /// "N" for November, under a bar.
    static func letter(_ month: YearMonth, locale: Locale = .current) -> String {
        month.firstDay.dateValue.formatted(.dateTime.month(.narrow).locale(locale))
    }

    /// Under the month's name: "271 € left over", "42 € over".
    func leftOver(_ amount: Decimal) -> AmountSentence {
        guard amount.rounded(scale: 0) != 0 else { return "Right on budget" }
        return amount > 0 ? "\(amount: self.amount(amount)) left over" : "\(amount: self.amount(-amount)) over"
    }

    /// On Today: "You spent 3.762 € of 4.333 € and put 300 € aside. Bills
    /// went 42 € over."
    func summary(_ result: BudgetResult) -> AmountSentence {
        var sentence: AmountSentence = "You spent \(amount: amount(result.spent)) of \(amount: amount(result.budget))"
        if result.putAside > 0 { sentence += " and put \(amount: amount(result.putAside)) aside" }
        sentence += "."
        if let over = wentOver(result) { sentence += " " + over }
        return sentence
    }

    /// While pay gets a job: "3.762 € of the budget's 4.333 € is spent.".
    func summary(spentOf result: BudgetResult) -> AmountSentence {
        "\(amount: amount(result.spent)) of the budget’s \(amount: amount(result.budget)) is spent."
    }

    /// "Bills went 42 € over.", "3 categories went over."; `nil` when none did.
    func wentOver(_ result: BudgetResult) -> AmountSentence? {
        let over = BudgetRow.rows(result, fullAt: [:]).compactMap { row -> (category: CategoryID, over: Decimal)? in
            guard let category = row.category, case .over(let over)? = row.note else { return nil }
            return (category, over)
        }
        if over.count == 1, let one = over.first {
            return "\(name(one.category)) went \(amount: amount(one.over)) over."
        }
        return over.isEmpty ? nil : "\(over.count) categories went over."
    }

    /// "42 € over", "filling up", beside a category's name.
    func note(_ note: BudgetRow.Note) -> AmountSentence {
        switch note {
        case .over(let over): "\(amount: amount(over)) over"
        case .fillingUp: "filling up"
        case .full: "full"
        case .spent(let spent): "\(amount: amount(spent)) spent"
        }
    }

    /// "300 € more is put aside for Travel.", and what came out of it.
    func savings(_ result: BudgetResult) -> [AmountSentence] {
        var sentences: [AmountSentence] = []
        if result.putAside > 0 {
            sentences.append("\(amount: amount(result.putAside)) more is put aside for \(list(result.savedFor)).")
        }
        if result.taken > 0 {
            let from = result.rows.filter { ($0.filling?.taken ?? 0) > 0 }.compactMap(\.category)
            sentences.append("\(amount: amount(result.taken)) was paid from what \(list(from)) had saved up.")
        }
        return sentences
    }

    private func list(_ categories: [CategoryID]) -> String { Wording.list(categories.map { name($0) }) }

    /// Under the year's bars: "The dashed line is your budget, 4.333 € a
    /// month. July paid 1.370 € from what Travel had saved up. 1.250 € is
    /// saved up now."
    func year(_ results: [BudgetResult]) -> AmountSentence {
        guard let last = results.last else { return AmountSentence() }
        var sentence: AmountSentence = "The dashed line is your budget, \(amount: amount(last.budget)) a month."
        if let most = results.filter({ $0.taken > 0 }).max(by: { $0.taken < $1.taken }) {
            let from = most.rows.filter { ($0.filling?.taken ?? 0) > 0 }.compactMap(\.category)
            sentence += " \(month(most.month)) paid \(amount: amount(most.taken)) from what \(list(from)) had saved up."
        }
        let saved = last.rows.compactMap(\.filling?.saved).reduce(0, +)
        if saved > 0 { sentence += " \(amount: amount(saved)) is saved up now." }
        return sentence
    }

    /// Beside *Sort*: what has no category.
    func notSorted(_ months: [BudgetMonth]) -> AmountSentence? {
        let lines = months.flatMap(SortQueue.unsorted)
        guard !lines.isEmpty else { return nil }
        guard months.count == 1 else {
            return AmountSentence("\(Wording.count(lines.count, "transaction")) \(lines.count == 1 ? "has" : "have") no category yet.")
        }
        return "\(amount: amount(lines.reduce(0) { $0 + $1.spent })) has no category yet."
    }

    /// *Your plan uses this budget*: "4.333 € a month until your last Monday,
    /// 13 February 2040. Change it and the date moves with it."
    func plan(_ monthly: Decimal, stop: StopDay?, hasStopped: Bool) -> AmountSentence {
        guard !hasStopped else { return "\(amount: amount(monthly)) a month, for as long as your plan lasts." }
        guard let date = stop?.date else {
            return "\(amount: amount(monthly)) a month until you stop working. Change it and your date moves with it."
        }
        return """
            \(amount: amount(monthly)) a month until your last Monday, \(AmountFormat.longDate(date, locale: locale)). \
            Change it and the date moves with it.
            """
    }

    /// A line on top of a group's budget, with its dates: "Mortgage: 780 € a
    /// month until 31 Jan 2045". `name` is the group's, for one without its own.
    func dated(_ line: PlanSpendingLine, _ stage: PlanSpending.Stage, name: String) -> AmountSentence {
        var sentence: AmountSentence = "\(line.name ?? name): \(amount: amount(line[stage] / 12)) a month"
        if let from = line.from { sentence.append(words: " from \(AmountFormat.mediumDate(from, locale: locale))") }
        if let until = line.until {
            sentence.append(words: " until \(AmountFormat.mediumDate(until, locale: locale))")
        }
        return sentence
    }

    /// What a month's amounts leave out.
    func missing(_ month: BudgetMonth, accounts: [AccountID: Account]) -> [AmountSentence] {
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
    func missing(_ year: BudgetYear) -> [AmountSentence] {
        let months = year.months.filter {
            !$0.cardsWaiting.isEmpty || !$0.unrecorded.isEmpty || !$0.unconverted.isEmpty
        }
        guard !months.isEmpty else { return [] }
        let names = months.map { AmountFormat.monthName($0.month.firstDay, locale: locale) }
        return [AmountSentence("Something is missing in \(Wording.list(names)). Open "
            + (names.count == 1 ? "the month" : "a month") + " to see what.")]
    }
}
