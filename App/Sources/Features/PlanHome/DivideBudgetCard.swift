import Model
import Planner
import SwiftUI

/// For a plan with one total for all its spending: offers to divide it by
/// what's usually spent, which leaves the date as it is. Before there's
/// enough spending to go by, it says so.
struct DivideBudgetCard: View {
    let plan: PlanDocument
    let title: LocalizedStringKey

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(TrialStore.self) private var trials

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text(title)
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
            Text(verbatim: words)
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            if let habits = budgets.spendingHabits {
                Button("Divide It") {
                    let groups = library.settings.categoryGroups
                    trials.change(plan.id) { $0.spending.addLines(from: habits) { groups[$0] ?? $0 } }
                }
                .buttonStyle(.calm(.quiet))
                .disabled(!library.canEdit)
            }
        }
        .calmCard()
    }

    private var words: String {
        guard let habits = budgets.spendingHabits else {
            return "Your plan has one total for all your spending. Once "
                + "\(Wording.count(SpendingHabits.fewestMonths, "month")) of it are sorted, you can divide it by them."
        }
        return "Your plan has one total for all your spending. Divide it by what you spent in "
            + "\(Wording.count(habits.months.count, "month")), and see how much longer you work for each group. "
            + "The date stays the same."
    }
}
