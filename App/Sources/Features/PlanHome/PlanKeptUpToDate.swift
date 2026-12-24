import Model
import SwiftUI

// Plan's pages show the same results as Plan does, which isn't on screen
// while one of them covers it. So whichever is shown keeps them up to date.

extension View {
    /// Calculates `session`'s plan when its results are missing or out of
    /// date, then how much longer you work for each group of its spending,
    /// while the view is on screen.
    func keepsUpToDate(_ session: PlanSession) -> some View {
        modifier(PlanKeptUpToDate(session: session))
    }

    /// The same for the main plan, or the first, for a page without a session.
    func keepsMainPlanUpToDate() -> some View {
        background { MainPlanKeptUpToDate() }
    }
}

private struct PlanKeptUpToDate: ViewModifier {
    let session: PlanSession

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans

    /// What decides whether the plan needs calculating.
    private struct Calculation: Equatable {
        var revision: Int
        var isUpToDate: Bool
        var isRunning: Bool
    }

    func body(content: Content) -> some View {
        let calculation = Calculation(revision: library.revision, isUpToDate: session.baseIsUpToDate,
                                      isRunning: session.isRunning)
        content.task(id: calculation) {
            // A moment's pause, so a burst of changes runs once.
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await session.refresh()
            guard !Task.isCancelled else { return }
            if session.baseIsUpToDate {
                await plans.findGroupTimes(of: session.planID)
            } else {
                session.calculateIfNeeded()
            }
        }
    }
}

private struct MainPlanKeptUpToDate: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans

    var body: some View {
        if let plan = library.mainPlan ?? library.sortedPlans.first {
            Keeper(planID: plan.id, library: library, plans: plans)
                .id(plan.id)
        }
    }

    private struct Keeper: View {
        @State private var session: PlanSession

        init(planID: PlanID, library: LibraryStore, plans: PlanStore) {
            _session = State(initialValue: PlanSession(planID: planID, library: library, plans: plans))
        }

        var body: some View {
            Color.clear
                .accessibilityHidden(true)
                .keepsUpToDate(session)
        }
    }
}
