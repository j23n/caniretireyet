import Model
import Planner
import SwiftUI

/// The Plan screen's one suggestion: a group you usually spend less on than
/// its budget, and how many Mondays sooner you could stop by counting on it
/// (`PlanSpending.spareBudget(_:)`). Nothing while there's none, or it
/// moves nothing.
struct PlanSuggestionCard: View {
    let planID: PlanID

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(TrialStore.self) private var trials
    @Environment(\.locale) private var locale
    @State private var found: Found?

    private struct Found: Equatable {
        var spare: SpareBudget
        var mondays: Int
    }

    /// What the suggestion is worked out from.
    private struct Basis: Equatable {
        var plan: PlanDocument?
        var revision: Int
        var day: StopDay?
    }

    var body: some View {
        let basis = Basis(plan: library.library.plans[planID], revision: library.revision, day: trials.day(of: planID))
        Group {
            if let found {
                card(found)
            }
        }
        .task(id: basis) { await find(basis) }
    }

    private func card(_ found: Found) -> some View {
        let category = library.settings.category(found.spare.group)
        let amount = AmountFormat.amount(found.spare.spare, currency: library.settings.baseCurrency, locale: locale)
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: category.effectiveEmoji, tint: BlockTint(category))
            AmountSentenceText("""
                \(category.name) runs \(amount: amount) a month under budget. Count on it and stop \
                \(Wording.count(found.mondays, "Monday")) sooner.
                """)
                .font(.app(.callout))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button("Use It") {
                trials.change(planID) { $0.spending.countOn(found.spare) }
            }
            .buttonStyle(.calm(.quiet))
            .disabled(!library.canEdit)
        }
        .calmCard()
    }

    /// Looks once the plan's day is known, so it's only one more search.
    private func find(_ basis: Basis) async {
        guard let plan = basis.plan, case .monday = basis.day, let habits = budgets.spendingHabits,
              let spare = plan.spending.spareBudget(habits) else {
            found = nil
            return
        }
        var trial = PlanTrial(plan)
        trial.draft.spending.countOn(spare)
        let effect = try? await Planner.effect(of: trial, library: library.library, before: basis.day,
                                               options: PlannerOptions(today: library.asOfDate))
        guard !Task.isCancelled else { return }
        found = effect?.mondaysSooner.flatMap { $0 > 0 ? Found(spare: spare, mondays: $0) : nil }
    }
}
