import Model
import Planner
import SwiftUI
import Tracker

/// A category's page over Budget (UI.md, "A category"): what it spent
/// against its budget, the budget with a way to change it and to keep what's
/// left for later, its months, what's inside it, and its transactions.
/// *Edit* opens the category itself. `nil` is everything else.
struct BudgetCategoryScreen: View {
    let category: CategoryID?

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var error: String?
    @State private var isEditing = false

    private var words: BudgetWords {
        BudgetWords(settings: library.settings, currency: library.settings.baseCurrency, locale: locale,
                    spending: saved?.spending)
    }

    private var saved: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    /// The library's category; `nil` for everything else, and for a line of
    /// the plan alone.
    private var listed: SpendingCategory? {
        library.settings.allCategories.first { $0.id == category }
    }

    var body: some View {
        let shown = Shown(category, place: navigation.budgetPlace, budgets: budgets,
                          plan: saved.flatMap { trials.plan($0.id) }, settings: library.settings)
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                tiles(shown)
                if shown.budget > 0 || shown.filling != nil { budgetCard(shown) }
                if let filling = shown.filling { fillingCard(filling, shown) } else { monthsCard(shown) }
                insideCard(shown)
                transactionsCard(shown)
                if shown.filling != nil, shown.budget > 0 {
                    AmountSentenceText("""
                        Your plan already counts \(amount: words.amount(shown.budget)) a month for \
                        \(words.name(category)), so saving up doesn’t move your last Monday.
                        """)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Metrics.l)
                }
            }
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationDestination(for: BankLineKey.self) { key in
            BankLineScreen(key: key)
        }
        .navigationDestination(isPresented: $isEditing) {
            if let listed { CategoryEditor(category: listed, listsInside: true) }
        }
        .personalNavigationTitle("\(words.emoji(category)) \(words.name(category))", hidden: "Category")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
            if listed != nil {
                ToolbarItem(placement: Self.editPlacement) {
                    Button("Edit") { isEditing = true }
                        .accessibilityLabel("Edit category")
                        .disabled(!library.canEdit)
                }
            }
        }
    }

    /// On the Mac a sheet's primary action is its default button, which Edit isn't.
    #if os(macOS)
    private static let editPlacement = ToolbarItemPlacement.automatic
    #else
    private static let editPlacement = ToolbarItemPlacement.primaryAction
    #endif

    /// What the page shows, worked out once.
    private struct Shown {
        /// The month shown, or the last one of the year shown.
        let month: BudgetMonth
        /// Whether Budget shows a year.
        let isYear: Bool
        /// The months of the month's year.
        let year: [BudgetMonth]
        /// The year before's, up to the same month.
        let before: [BudgetMonth]
        let budget: Decimal
        let spent: Decimal
        let filling: FillingUp?
        let fullAt: Decimal?
        /// What each month of ``year`` had for it: the budget it closed
        /// with, else the plan's now. Everything else has ``budget`` in all of
        /// them, since what's in it goes by the categories budgeted now.
        let budgets: [YearMonth: Decimal]
        /// The categories it has: the group, or for everything else those
        /// without a budget.
        let groups: [CategoryID]
        private let category: CategoryID?

        @MainActor
        init(_ category: CategoryID?, place: BudgetPlace, budgets: BudgetStore, plan: PlanDocument?,
             settings: LibrarySettings) {
            self.category = category
            isYear = place.part == .year
            let years = budgets.years
            let range = budgets.monthRange
            let last: YearMonth = if place.part == .year {
                (years.first { $0.year == place.year } ?? years.last)?.months.last?.month ?? range.upperBound
            } else {
                min(max(place.month ?? range.upperBound, range.lowerBound), range.upperBound)
            }
            month = budgets.month(last)
            year = years.first { $0.year == last.year }?.months.filter { $0.month <= last } ?? [month]
            let yearBefore = years.first { $0.year == last.year - 1 }?.months ?? []
            before = yearBefore.filter { $0.month.month <= last.month }
            let budget = budgets.budget(for: last, plan: plan)
            let planned = Set((budget?.amounts ?? [:]).filter { $0.value > 0 }.keys)
            if let category {
                groups = [category]
                self.budget = budget?.amounts[category] ?? 0
                self.budgets = Dictionary(uniqueKeysWithValues: year.map {
                    ($0.month, budgets.budget(for: $0.month, plan: plan)?.amounts[category] ?? 0)
                })
                filling = budgets.filling(of: category, through: last, plan: plan)
                fullAt = settings.category(category).fullAt
            } else {
                let listed = place.part == .year ? year : [month]
                groups = Set(listed.flatMap { $0.spending.entries.map(\.category) }).subtracting(planned).sorted()
                self.budget = budget?.rest ?? 0
                let rest = self.budget
                self.budgets = Dictionary(uniqueKeysWithValues: year.map { ($0.month, rest) })
                filling = nil
                fullAt = nil
            }
            spent = Self.spent(on: category, groups: planned, in: month)
            self.planned = planned
        }

        /// The groups with a budget.
        private let planned: Set<CategoryID>

        /// What a month spent on it.
        func spent(in month: BudgetMonth) -> Decimal { Self.spent(on: category, groups: planned, in: month) }

        private static func spent(on category: CategoryID?, groups: Set<CategoryID>, in month: BudgetMonth) -> Decimal {
            if let category { return month.spending.amount(of: category) }
            return month.spent - groups.reduce(0) { $0 + month.spending.amount(of: $1) }
        }

        /// What `months` spent on it, on average from the first with something in it.
        func average(_ months: [BudgetMonth]) -> Decimal {
            let recorded = months.drop(while: \.isEmpty)
            return recorded.isEmpty ? 0 : recorded.reduce(0) { $0 + spent(in: $1) } / Decimal(recorded.count)
        }

        /// Whose transactions are listed: the month's, or the year's.
        var listed: [BudgetMonth] { isYear || filling != nil ? year.reversed() : [month] }
    }

    // MARK: The tiles

    /// Side by side, one under the other at the largest text sizes.
    private func tiles(_ shown: Shown) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Metrics.m))
            : AnyLayout(HStackLayout(spacing: Metrics.m))
        let average = shown.average(shown.year)
        return layout {
            if let filling = shown.filling {
                HalfTile(title: "Saved up") {
                    AmountText(job(shown)?.left ?? filling.saved, tabular: false)
                } caption: {
                    if job(shown) == nil { Text(verbatim: full(filling)) } else { Text("from what pay gave it") }
                }
                HalfTile(title: "A month in \(shown.month.month.year)") {
                    AmountText(average, tabular: false)
                } caption: {
                    Text("spent, on average")
                }
            } else {
                HalfTile(title: words.month(shown.month.month)) {
                    AmountText(shown.spent, tabular: false)
                } caption: {
                    standing(BudgetUse(spent: shown.spent, budget: shown.budget))
                }
                HalfTile(title: "A month in \(shown.month.month.year)") {
                    AmountText(average, tabular: false)
                } caption: {
                    compared(average, before: shown.average(shown.before), year: shown.month.month.year - 1)
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    /// What it has while pay gets a job, which is what there is now, so
    /// only the latest month shows it.
    private func job(_ shown: Shown) -> PayPlan.Job? {
        guard !shown.isYear, let pay = budgets.payPlan, pay.month == shown.month.month else { return nil }
        let target = category.map(JobTarget.group) ?? .everythingElse
        return pay.jobs.first { $0.target == target }
    }

    /// What it has now isn't what its month left over: pay may have filled
    /// it up since.
    private func now(_ job: PayPlan.Job) -> String {
        if job.over.rounded(scale: 0) > 0 { return "Over now" }
        guard let pay = budgets.payPlan, let month = pay.payMonth, pay.given[job.target] > 0 else { return "Left now" }
        return "Left now, with \(PayJobWords(library: library, budgets: budgets, locale: locale).pay(month))"
    }

    private func full(_ filling: FillingUp) -> String {
        if filling.isFull { return "full" }
        guard filling.fullAt != nil else { return "no limit" }
        return filling.fullIn.map { "full in \(words.month($0))" } ?? "not full yet"
    }

    @ViewBuilder
    private func standing(_ use: BudgetUse) -> some View {
        if use.budget <= 0 {
            Text("no budget")
        } else {
            switch use.standing {
            case .onBudget: Text("on budget")
            case .left(let left): AmountSentenceText("\(amount: words.amount(left)) left")
            case .over(let over):
                AmountSentenceText("\(amount: words.amount(over)) over budget")
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.negative)
            }
        }
    }

    @ViewBuilder
    private func compared(_ average: Decimal, before: Decimal, year: Int) -> some View {
        let change = (average - before).rounded(scale: 0)
        if before <= 0 {
            Text("on average")
        } else if change == 0 {
            Text(verbatim: "the same as in \(year)")
        } else {
            AmountSentenceText("\(amount: words.amount(abs(change))) \(change < 0 ? "less" : "more") than in \(year)")
        }
    }

    // MARK: The budget

    private func budgetCard(_ shown: Shown) -> some View {
        Card {
            HStack(spacing: Metrics.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Budget")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                    AmountSentenceText("\(amount: words.amount(shown.budget)) a month")
                        .font(.app(.headline))
                        .foregroundStyle(Palette.ink)
                }
                .accessibilityElement(children: .combine)
                Spacer(minLength: Metrics.s)
                Button("Change") { navigation.budgetSheet = .change }
                    .buttonStyle(.bordered)
                    .disabled(saved == nil || !library.canEdit)
            }
            if shown.filling == nil, let job = job(shown) {
                Divider()
                HStack {
                    Text(verbatim: now(job))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback()
                    Spacer(minLength: Metrics.s)
                    AmountText(abs(job.left))
                        .font(.app(.headline))
                        .foregroundStyle(job.over.rounded(scale: 0) > 0 ? Palette.negative : Palette.ink)
                }
                .accessibilityElement(children: .combine)
            }
            if let category = listed?.id {
                Divider()
                Toggle("Keep what’s left for later", isOn: keeps(category))
                    .toggleStyle(.rowSwitch)
                    .disabled(!library.canEdit)
                if let filling = shown.filling {
                    Divider()
                    HStack(spacing: Metrics.m) {
                        Text("Full at")
                            .foregroundStyle(Palette.ink)
                            .accessibilityHidden(true)
                        Spacer(minLength: Metrics.s)
                        BudgetAmountField(title: "Full at", amount: shown.fullAt, prompt: "No limit", width: 116) {
                            setFull($0, category)
                        }
                    }
                    if let since = filling.months.first?.month {
                        Text(verbatim: "Counted since \(words.month(since)).")
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                            .privacySensitiveInFeedback()
                    }
                } else {
                    Text("It fills up month after month, for a big trip or a yearly bill.")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let time = workedFor {
                Divider()
                Text(verbatim: time)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            }
            if let error {
                Text(verbatim: error)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.critical)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func keeps(_ id: CategoryID) -> Binding<Bool> {
        Binding { library.settings.category(id).fillsUp } set: { isOn in
            change(id) { category in
                category.fillsUpSince = isOn ? budgets.fillingStart(in: budgets.latestMonth.year) : nil
                if !isOn { category.fullAt = nil }
            }
        }
    }

    private func setFull(_ amount: Decimal?, _ id: CategoryID) {
        change(id) { $0.fullAt = amount.flatMap { $0 > 0 ? $0 : nil } }
    }

    private func change(_ id: CategoryID, _ edit: (inout SpendingCategory) -> Void) {
        var category = library.settings.category(id)
        edit(&category)
        do {
            try library.update { $0.settings.updateCategory(category) }
            error = nil
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }

    /// "You work 14 months longer to pay for it.", from the plan's results.
    private var workedFor: String? {
        guard let category, trials.trial == nil, let saved, let results = plans.results(of: saved.id),
              let time = results.groupTimes?.first(where: { $0.group == category }),
              let stop = results.headline.earliestMonday,
              let weeks = time.weeks(until: stop, from: results.start.date), weeks > 0 else { return nil }
        return "You work \(StopWords.length(ofWeeks: weeks, locale: locale)) longer to pay for it."
    }

    // MARK: Its months

    @ViewBuilder
    private func monthsCard(_ shown: Shown) -> some View {
        if shown.year.count > 1 {
            let color = words.tint(category).accent
            let bars = shown.year.map { month in
                let spent = max(0, shown.spent(in: month))
                let budget = shown.budgets[month.month] ?? 0
                let over: Decimal = if case .over(let over) = BudgetUse(spent: spent, budget: budget).standing,
                                       budget > 0 { over } else { 0 }
                return MonthBars.Bar(month: month.month, parts: [(spent - over, color), (over, Palette.negative)],
                                     spoken: "\(amount: words.amount(spent)) spent")
            }
            Card {
                MonthBars(bars: bars, line: shown.budget > 0 ? shown.budget : nil)
                if shown.budget > 0 {
                    Text(verbatim: shown.budgets.values.allSatisfy { $0 == shown.budget }
                         ? "The dashed line is your budget."
                         : "The dashed line is your budget in \(words.month(shown.month.month)).")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            } header: {
                SectionHeader("Month by month") { period(String(shown.month.month.year)) }
            }
        }
    }

    /// What was saved up each month, and what was spent on top of it.
    private func fillingCard(_ filling: FillingUp, _ shown: Shown) -> some View {
        let color = words.tint(category).accent
        let months = filling.months.filter { $0.month.year == shown.month.month.year }
        let bars = months.map { month in
            MonthBars.Bar(month: month.month, parts: [(month.saved, color), (max(0, month.spent), color.opacity(0.35))],
                          spoken: "\(amount: words.amount(month.saved)) saved up, \(amount: words.amount(month.spent)) spent")
        }
        return Card {
            MonthBars(bars: bars, line: filling.fullAt, height: 120)
            FlowRows {
                legend("Saved up", color)
                legend("Spent that month", color.opacity(0.35))
            }
            if let sentence = largest(months) {
                AmountSentenceText(sentence)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            SectionHeader("Filling up") { period(String(shown.month.month.year)) }
        }
    }

    private func legend(_ title: LocalizedStringKey, _ color: Color) -> some View {
        HStack(spacing: Metrics.xs) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
                .accessibilityHidden(true)
            Text(title)
        }
        .font(.app(.caption))
        .foregroundStyle(Palette.secondaryInk)
    }

    /// "July cost 1.670 €. What was saved up covered it, and 50 € was left."
    private func largest(_ months: [FillingUp.Month]) -> AmountSentence? {
        guard let most = months.filter({ $0.taken > 0 || $0.over > 0 }).max(by: { $0.spent < $1.spent }) else { return nil }
        let start: AmountSentence = "\(words.month(most.month)) cost \(amount: words.amount(most.spent))."
        if most.over > 0 { return start + " That’s \(amount: words.amount(most.over)) more than was saved up." }
        return start + " What was saved up covered it, and \(amount: words.amount(most.saved)) was left."
    }

    // MARK: What's in it

    @ViewBuilder
    private func insideCard(_ shown: Shown) -> some View {
        let parts = inside(shown)
        if parts.count > 1 || parts.contains(where: { $0.category != category }) {
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(parts, id: \.category) { part in
                        if part.category != parts.first?.category { Divider() }
                        let of = library.settings.category(part.category)
                        HStack(spacing: Metrics.m) {
                            Text(verbatim: of.effectiveEmoji)
                                .frame(width: 24)
                                .accessibilityHidden(true)
                            Text(verbatim: part.category == category ? "No category inside" : of.name)
                                .foregroundStyle(Palette.ink)
                                .privacySensitiveInFeedback(!of.isBuiltIn)
                            Spacer(minLength: Metrics.s)
                            AmountText(part.amount)
                                .foregroundStyle(Palette.ink)
                        }
                        .padding(.vertical, Metrics.s)
                        .accessibilityElement(children: .combine)
                    }
                }
            } header: {
                SectionHeader("Inside \(words.name(category))") { period(listedPeriod(shown)) }
                    .privacySensitiveInFeedback()
            }
        }
    }

    /// What it splits into over the months listed, the most spent first.
    private func inside(_ shown: Shown) -> [(category: CategoryID, amount: Decimal)] {
        let entries = shown.listed.flatMap { month in
            category.map { month.spending.categories(in: $0) }
                ?? month.spending.entries.filter { shown.groups.contains($0.category) }
        }
        return Dictionary(entries.map { ($0.category, $0.amount) }, uniquingKeysWith: +)
            .filter { $0.value != 0 }
            .sorted { ($1.value, $0.key) < ($0.value, $1.key) }
            .map { (category: $0.key, amount: $0.value) }
    }

    // MARK: Its transactions

    /// How many are listed before *Show All*.
    private static let most = 30
    @State private var showsAll = false

    @ViewBuilder
    private func transactionsCard(_ shown: Shown) -> some View {
        let lines = shown.listed.flatMap { month in
            category.map { month.lines(.category($0)) }
                ?? (month.lines(.notSorted) + month.lines(in: shown.groups))
                    .sorted { ($1.line.date, $0.line.key) < ($0.line.date, $1.line.key) }
        }
        let unsorted = category == nil ? shown.listed.flatMap(SortQueue.unsorted).count : 0
        Card {
            if lines.isEmpty {
                Text("None.")
                    .foregroundStyle(Palette.secondaryInk)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(showsAll ? lines : Array(lines.prefix(Self.most))) { line in
                        if line.id != lines.first?.id { Divider() }
                        NavigationLink(value: line.id) {
                            BudgetLineRow(line: line, showsCategory: true)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if lines.count > Self.most, !showsAll {
                    Button("Show All \(lines.count)") { showsAll = true }
                        .buttonStyle(.bordered)
                }
                Text("Open a transaction to change its category.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
            if unsorted > 0 {
                Button("Sort \(unsorted)") { navigation.budgetSheet = .sort(shown.listed.map(\.month)) }
                    .buttonStyle(.bordered)
            }
        } header: {
            SectionHeader("Transactions") { period(listedPeriod(shown)) }
        }
    }

    private func listedPeriod(_ shown: Shown) -> String {
        shown.listed.count > 1 ? String(shown.month.month.year) : words.month(shown.month.month)
    }

    private func period(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.app(.footnote))
            .foregroundStyle(Palette.secondaryInk)
            .privacySensitiveInFeedback()
    }
}

/// A transaction in a list: the bank's text, its day and category, and what
/// was spent.
struct BudgetLineRow: View {
    let line: BudgetLine
    var showsCategory = false

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        let accounts = library.library.accounts
        let words = TransactionWords(settings: library.settings, accounts: accounts, locale: locale)
        let day = AmountFormat.shortDate(line.line.date, relativeTo: .today(), locale: locale)
        HStack(spacing: Metrics.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: TransactionWords.title(of: line.line, in: accounts))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                Text(verbatim: showsCategory ? "\(day) · \(words.detail(line))" : day)
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: Metrics.s)
            AmountText(line.spent, precision: .cents)
                .font(.app(.subheadline))
                .foregroundStyle(Palette.ink)
            RowChevron()
        }
        .padding(.vertical, Metrics.s)
        .contentShape(Rectangle())
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
    }
}

/// The editor of a transaction opened from Budget (``MonthLineEditor``), in
/// the month of its account whose value counts it.
struct BankLineScreen: View {
    let key: BankLineKey

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let records = library.library
        ScrollView {
            if let account = records.accounts[key.account], let line = records.line(key) {
                MonthLineEditor(line: line, account: account, after: days(in: records).after,
                                through: days(in: records).through) { dismiss() }
                    .padding(Metrics.l)
            } else {
                ContentUnavailableView("This transaction is gone", systemImage: "list.bullet")
            }
        }
        .background(Palette.page)
        .navigationTitle("Transaction")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    /// The days up to the value that counts it, or its calendar month when no
    /// later value does yet.
    private func days(in records: Library) -> (after: CalendarDate?, through: CalendarDate) {
        if let end = records.valuations(for: key.account).first(where: { $0.date >= key.date })?.date,
           let month = records.accountMonth(of: key.account, through: end) {
            return (month.from, month.through)
        }
        return (key.date.yearMonth.previous.lastDay, key.date.yearMonth.lastDay)
    }
}

#Preview("A category") {
    NavigationStack { BudgetCategoryScreen(category: "groceries") }.previewEnvironment()
}

#Preview("Everything else") {
    NavigationStack { BudgetCategoryScreen(category: nil) }.previewEnvironment()
}
