import Model
import Planner
import SwiftUI
import Tracker

/// Spending (UI.md, "Spending"): what a month or a year cost, by category.
struct BudgetScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(FilesStore.self) private var files
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale

    private var saved: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    private var words: BudgetWords {
        BudgetWords(settings: library.settings, currency: library.settings.baseCurrency, locale: locale)
    }

    /// Whether no spending is recorded yet.
    private var isEmpty: Bool { budgets.years.allSatisfy(\.isEmpty) }

    var body: some View {
        @Bindable var navigation = navigation
        ScrollView {
            Group {
                if isEmpty { nothing } else { page }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, layout.isWide ? layout.gutter : Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Spending")
        .toolbar {
            ToolbarItem(placement: .primaryAction) { paidInCashButton }
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
        .sheet(item: $navigation.budgetSheet) { sheet in
            BudgetSheetView(sheet: sheet)
        }
    }

    /// *Paid in Cash*: the one kind of spending that's typed. The Mac's
    /// toolbar has its name too.
    private var paidInCashButton: some View {
        Button("Paid in Cash", systemImage: "plus") { navigation.payInCash() }
            #if os(macOS)
            .labelStyle(.titleAndIcon)
            #endif
            .disabled(!library.canEdit)
            .help("Type what you paid in cash")
    }

    @ViewBuilder
    private var nothing: some View {
        ContentUnavailableView {
            Label("No spending yet", systemImage: AppSymbol.budget)
        } description: {
            Text("Spending shows where your money goes, from your bank’s transactions.")
        } actions: {
            Button("Add Files…") { files.pick() }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, minHeight: 360)
    }

    private var page: some View {
        @Bindable var navigation = navigation
        return VStack(alignment: .leading, spacing: Metrics.m) {
            Picker("Show", selection: $navigation.budgetPlace.part) {
                Text("Month").tag(BudgetPlace.Part.month)
                Text("Year").tag(BudgetPlace.Part.year)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            .frame(maxWidth: layout.isWide ? 330 : .infinity)
            .frame(maxWidth: .infinity)
            if navigation.budgetPlace.part == .month {
                month
            } else {
                year
            }
        }
    }

    // MARK: A month

    private var shownMonth: YearMonth {
        let range = budgets.monthRange
        guard let month = navigation.budgetPlace.month else { return range.upperBound }
        return min(max(month, range.lowerBound), range.upperBound)
    }

    @ViewBuilder
    private var month: some View {
        let shown = shownMonth, range = budgets.monthRange
        let month = budgets.month(shown)
        BudgetMonthCard(month: month, words: words, upTo: upTo(shown),
                        back: shown > range.lowerBound ? { navigation.budgetPlace.month = shown.previous } : nil,
                        on: shown < range.upperBound ? { navigation.budgetPlace.month = shown.next } : nil)
        if month.isEmpty {
            Card {
                Text("Nothing was recorded this month.")
                    .foregroundStyle(Palette.secondaryInk)
            }
        } else {
            BudgetRowsCard(months: [month], period: "this month", words: words)
        }
        MissingCard(notes: words.missing(month, accounts: library.library.accounts))
        regularPayments
    }

    /// The day the files go to, for a month they end in: what came after it isn't here yet.
    private func upTo(_ month: YearMonth) -> CalendarDate? {
        let records = library.records
        let ends = records.accounts.values.filter { $0.isOnBudget && $0.isOpen(on: month.lastDay) }
            .compactMap { records.coverage(of: $0.id).map(\.last).max() }
        return ends.min().flatMap { month.contains($0) && $0 < month.lastDay ? $0 : nil }
    }

    // MARK: A year

    @ViewBuilder
    private var year: some View {
        let years = budgets.years
        if let index = years.firstIndex(where: { $0.year == navigation.budgetPlace.year }) ?? years.indices.last {
            let year = years[index]
            BudgetYearCard(year: year, words: words,
                           back: index > 0 ? { navigation.budgetPlace.year = years[index - 1].year } : nil,
                           on: index < years.count - 1 ? { navigation.budgetPlace.year = years[index + 1].year } : nil,
                           open: { month in
                navigation.budgetPlace.month = month
                navigation.budgetPlace.part = .month
            })
            BudgetRowsCard(months: year.months, period: "a month", words: words)
            MissingCard(notes: words.missing(year))
            cashFlow(year.year)
        }
        regularPayments
    }

    /// *Where your money went*, in a year with money in and out recorded.
    @ViewBuilder
    private func cashFlow(_ year: Int) -> some View {
        if let saved,
           let progress = plans.planProgress(of: saved.id, document: saved).years.first(where: { $0.year == year }),
           let pay = progress.pay {
            YearCashFlow(year: progress, rate: pay, currency: library.settings.baseCurrency)
                .id(year)
        }
    }

    /// What's paid at a steady interval, with its page.
    @ViewBuilder
    private var regularPayments: some View {
        if !budgets.regularPayments.isEmpty {
            CardRows {
                Button { navigation.budgetSheet = .regular } label: {
                    EmojiRow("Regular payments", emoji: "🔁", tint: CategoryTint(.violet),
                             detail: RegularPaymentWords(settings: library.settings,
                                                         currency: library.settings.baseCurrency, locale: locale)
                                 .row(budgets.regularPayments))
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// A sheet over Spending.
private struct BudgetSheetView: View {
    let sheet: BudgetSheet

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            switch sheet {
            case .category(let id): BudgetCategoryScreen(category: id)
            case .sort(let months): SortScreen(months: months)
            case .regular: RegularPaymentsScreen()
            case .categories:
                CategoriesScreen()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { dismiss() }
                        }
                    }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 620)
        #endif
    }
}

/// What the amounts above leave out, if anything.
private struct MissingCard: View {
    let notes: [AmountSentence]

    var body: some View {
        if !notes.isEmpty {
            Card {
                ForEach(notes, id: \.self) { note in
                    HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(Palette.accent)
                            .accessibilityHidden(true)
                        AmountSentenceText(note)
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.app(.footnote))
                }
            }
        }
    }
}

#Preview("Spending") {
    NavigationStack { BudgetScreen() }.previewEnvironment()
}

#Preview("Spending, nothing recorded") {
    NavigationStack { BudgetScreen() }.previewEnvironment(PreviewLibrary.empty)
}
