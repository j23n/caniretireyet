import Model
import SwiftUI
import Tracker

/// A category's page over Spending (UI.md, "A category"): what it cost in the
/// month and on average, its months, what's inside it, and its transactions.
/// *Edit* opens the category itself. `nil` is what has no category.
struct SpendingCategoryScreen: View {
    let category: CategoryID?

    @Environment(LibraryStore.self) private var library
    @Environment(SpendingStore.self) private var spendingStore
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var isEditing = false

    private var words: SpendingWords {
        SpendingWords(settings: library.settings, currency: library.settings.baseCurrency, locale: locale)
    }

    /// The library's category; `nil` for what has none.
    private var listed: SpendingCategory? {
        library.settings.allCategories.first { $0.id == category }
    }

    var body: some View {
        let shown = Shown(category, place: navigation.spendingPlace, spendingStore: spendingStore)
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                tiles(shown)
                monthsCard(shown)
                insideCard(shown)
                transactionsCard(shown)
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
        let month: SpendingMonth
        /// Whether Spending shows a year.
        let isYear: Bool
        /// The months of the month's year.
        let year: [SpendingMonth]
        /// The year before's, up to the same month.
        let before: [SpendingMonth]
        let spent: Decimal
        private let category: CategoryID?

        @MainActor
        init(_ category: CategoryID?, place: SpendingPlace, spendingStore: SpendingStore) {
            self.category = category
            isYear = place.part == .year
            let years = spendingStore.years
            let range = spendingStore.monthRange
            let last: YearMonth = if place.part == .year {
                (years.first { $0.year == place.year } ?? years.last)?.months.last?.month ?? range.upperBound
            } else {
                min(max(place.month ?? range.upperBound, range.lowerBound), range.upperBound)
            }
            month = spendingStore.month(last)
            year = years.first { $0.year == last.year }?.months.filter { $0.month <= last } ?? [month]
            let yearBefore = years.first { $0.year == last.year - 1 }?.months ?? []
            before = yearBefore.filter { $0.month.month <= last.month }
            spent = Self.spent(on: category, in: month)
        }

        /// What a month spent on it.
        func spent(in month: SpendingMonth) -> Decimal { Self.spent(on: category, in: month) }

        private static func spent(on category: CategoryID?, in month: SpendingMonth) -> Decimal {
            category.map { month.spending.amount(of: $0) } ?? month.notSorted
        }

        /// What `months` spent on it, on average from the first with something in it.
        func average(_ months: [SpendingMonth]) -> Decimal {
            let recorded = months.drop(while: \.isEmpty)
            return recorded.isEmpty ? 0 : recorded.reduce(0) { $0 + spent(in: $1) } / Decimal(recorded.count)
        }

        /// Whose transactions are listed: the month's, or the year's.
        var listed: [SpendingMonth] { isYear ? year.reversed() : [month] }
    }

    // MARK: The tiles

    /// Side by side, one under the other at the largest text sizes.
    private func tiles(_ shown: Shown) -> some View {
        let layout = dynamicTypeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: Metrics.m))
            : AnyLayout(HStackLayout(spacing: Metrics.m))
        let average = shown.average(shown.year)
        return layout {
            HalfTile(title: words.month(shown.month.month)) {
                AmountText(shown.spent, tabular: false)
            } caption: {
                Text("spent")
            }
            HalfTile(title: "A month in \(shown.month.month.year)") {
                AmountText(average, tabular: false)
            } caption: {
                compared(average, before: shown.average(shown.before), year: shown.month.month.year - 1)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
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

    // MARK: Its months

    @ViewBuilder
    private func monthsCard(_ shown: Shown) -> some View {
        if shown.year.count > 1 {
            let bars = shown.year.map { month in
                let spent = max(0, shown.spent(in: month))
                return MonthBars.Bar(month: month.month, amount: spent,
                                     spoken: "\(amount: words.amount(spent)) spent")
            }
            Card {
                MonthBars(bars: bars, color: words.tint(category).accent)
            } header: {
                SectionHeader("Month by month") { period(String(shown.month.month.year)) }
            }
        }
    }

    // MARK: What's in it

    @ViewBuilder
    private func insideCard(_ shown: Shown) -> some View {
        let parts = inside(shown)
        if let category, parts.count > 1 || parts.contains(where: { $0.category != category }) {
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
        guard let category else { return [] }
        let entries = shown.listed.flatMap { $0.spending.categories(in: category) }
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
            month.lines(category.map { MonthLineFilter.category($0) } ?? .notSorted)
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
                            MonthLineRow(line: line, showsCategory: true)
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
                Button("Sort \(unsorted)") { navigation.spendingSheet = .sort(shown.listed.map(\.month)) }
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
struct MonthLineRow: View {
    let line: MonthLine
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

/// The editor of a transaction opened from Spending (``MonthLineEditor``), in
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
    NavigationStack { SpendingCategoryScreen(category: "groceries") }.previewEnvironment()
}

#Preview("No category") {
    NavigationStack { SpendingCategoryScreen(category: nil) }.previewEnvironment()
}
