import Model
import Planner
import SwiftUI
import Tracker

/// Budget in the new design (UI.md, "The Budget screen"): where a month's
/// money went and how it stands against the plan's budgets, a year with its
/// months next to each other, or a month's transactions. Its budgets are the main plan's, or the
/// first one's, with the change being tried.
struct BudgetScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    private var saved: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    var body: some View {
        @Bindable var navigation = navigation
        let plan = saved.flatMap { trials.plan($0.id) }
        CalmPage(hasSide: hasSide(plan), widthAlone: navigation.budgetPlace.part == .year
            ? Metrics.wideReadableWidth : Metrics.readableWidth) { isSplit in
            VStack(alignment: .leading, spacing: 0) {
                if let saved { stopLink(saved) }
                switch navigation.budgetPlace.part {
                case .month, .transactions: monthTitle
                case .year: yearTitle
                }
            }
            Picker("Show", selection: $navigation.budgetPlace.part) {
                Text("Month").tag(BudgetPlace.Part.month)
                Text("Year").tag(BudgetPlace.Part.year)
                Text("Transactions").tag(BudgetPlace.Part.transactions)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
            switch navigation.budgetPlace.part {
            case .month:
                BudgetMonthView(month: budgets.month(month), plan: plan, part: isSplit ? .whereItWent : .all)
            case .year:
                if let year { BudgetYearView(year: year, years: budgets.years, plan: plan) }
            case .transactions:
                BudgetTransactionsView(month: budgets.month(month), isBesideOne: isSplit)
            }
        } side: {
            let month = budgets.month(self.month)
            switch navigation.budgetPlace.part {
            case .month: BudgetMonthView(month: month, plan: plan, part: .budget)
            case .year: EmptyView()
            case .transactions: BudgetTransactionBeside(month: month)
            }
        }
        .navigationTitle("Budget")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }

    /// Whether the month has something for a column beside it: its budget,
    /// or the transaction chosen.
    private func hasSide(_ plan: PlanDocument?) -> Bool {
        switch navigation.budgetPlace.part {
        case .month: plan != nil && !budgets.month(month).isEmpty
        case .year: false
        case .transactions: !budgets.month(month).lines.isEmpty
        }
    }

    /// The day you could stop, which opens Plan.
    @ViewBuilder
    private func stopLink(_ saved: PlanDocument) -> some View {
        let shown = StopDayShown.of(saved.id, trials: trials, plans: plans)
        if let words = BudgetScreenWords.stop(shown, locale: locale) {
            Button {
                navigation.showPlan()
            } label: {
                HStack(spacing: Metrics.s) {
                    Text(verbatim: words)
                        .contentTransition(.numericText())
                        .privacySensitiveInFeedback()
                    if shown.isWorking {
                        ProgressView().controlSize(.small)
                            .accessibilityHidden(true)
                    }
                }
                .font(.app(.callout).weight(.semibold))
                .foregroundStyle(Calm.link)
                .frame(minHeight: Calm.touchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens Plan")
        }
    }

    // MARK: The month and the year shown

    private var month: YearMonth {
        let range = budgets.monthRange
        guard let month = navigation.budgetPlace.month else { return range.upperBound }
        return min(max(month, range.lowerBound), range.upperBound)
    }

    private var monthTitle: some View {
        let month = self.month, range = budgets.monthRange
        return StepTitle(title: GoingWords.month(month, locale: locale), previous: "Previous month",
                         next: "Next month", canGoBack: month > range.lowerBound,
                         canGoOn: month < range.upperBound) { step in
            navigation.budgetPlace.month = month.adding(months: step)
        }
    }

    /// The year chosen, or the latest.
    private var year: BudgetYear? {
        let years = budgets.years
        return years.first { $0.year == navigation.budgetPlace.year } ?? years.last
    }

    @ViewBuilder
    private var yearTitle: some View {
        let years = budgets.years
        if let year, let index = years.firstIndex(where: { $0.year == year.year }) {
            StepTitle(title: BudgetScreenWords.title(of: year), previous: "Previous year", next: "Next year",
                      canGoBack: index > 0, canGoOn: index < years.count - 1) { step in
                navigation.budgetPlace.year = years[index + step].year
            }
        }
    }
}

/// The large title of a month or a year, with a button to each side of it.
private struct StepTitle: View {
    let title: String
    let previous: LocalizedStringKey
    let next: LocalizedStringKey
    let canGoBack: Bool
    let canGoOn: Bool
    /// Goes one back (-1) or on (1).
    let go: (Int) -> Void

    var body: some View {
        HStack(spacing: Metrics.s) {
            Text(verbatim: title)
                .font(.app(.largeTitle).bold())
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .privacySensitiveInFeedback()
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Metrics.s)
            if canGoBack || canGoOn {
                step(-1, previous, "chevron.backward", isOn: canGoBack)
                step(1, next, "chevron.forward", isOn: canGoOn)
            }
        }
    }

    private func step(_ step: Int, _ label: LocalizedStringKey, _ symbol: String, isOn: Bool) -> some View {
        Button {
            go(step)
        } label: {
            Image(systemName: symbol)
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .frame(width: Calm.touchTarget, height: Calm.touchTarget)
                .background(Palette.card, in: Circle())
                .contentShape(Circle())
                .opacity(isOn ? 1 : 0.35)
        }
        .buttonStyle(.plain)
        .disabled(!isOn)
        .accessibilityLabel(label)
    }
}

/// What came in, what went out and what was kept, side by side.
struct BudgetTiles: View {
    let cameIn: Decimal
    let wentOut: Decimal
    let kept: Decimal

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: Metrics.s) { tiles }
        } else {
            EqualColumns(spacing: 6, equalHeights: true) { tiles }
        }
    }

    @ViewBuilder
    private var tiles: some View {
        BudgetTile(title: "Came in", amount: cameIn, surface: Palette.card, ink: Palette.ink,
                   label: Palette.secondaryInk)
        BudgetTile(title: "Went out", amount: wentOut, surface: Palette.card, ink: Palette.ink,
                   label: Palette.secondaryInk)
        let tint = kept < 0 ? BlockTint(.orange) : .kept
        BudgetTile(title: AmountSentence(BudgetScreenWords.keptLabel(kept)), amount: abs(kept), surface: tint.surface,
                   ink: tint.ink, label: tint.ink)
    }
}

/// A large amount under what it is, on a tile.
struct BudgetTile: View {
    let title: AmountSentence
    let amount: Decimal
    let surface: Color
    let ink: Color
    /// The title's color.
    let label: Color
    /// The amount's currency; `nil` for the library's.
    var currency: CurrencyCode?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            AmountSentenceText(title)
                .font(.app(.subheadline))
                .foregroundStyle(label)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            AmountText(amount, currency: currency, tabular: false, animatesChanges: true)
                .font(.app(.title3).bold())
                .foregroundStyle(ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, Metrics.m)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(surface, in: RoundedRectangle(cornerRadius: Calm.blockRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Notes about what the amounts above them leave out.
struct BudgetNotes: View {
    let notes: [AmountSentence]

    var body: some View {
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.s) {
                ForEach(notes, id: \.self) { note in
                    HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                        Image(systemName: "info.circle")
                            .foregroundStyle(Calm.link)
                            .accessibilityHidden(true)
                        AmountSentenceText(note)
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.app(.callout))
                }
            }
            .calmCard()
        }
    }
}

#Preview("Budget") {
    NavigationStack { BudgetScreen() }.previewEnvironment()
}

#Preview("Budget, nothing recorded") {
    NavigationStack { BudgetScreen() }.previewEnvironment(PreviewLibrary.empty)
}
