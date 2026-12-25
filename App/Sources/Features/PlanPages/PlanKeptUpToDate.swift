import Model
import SwiftUI

// Budget and the pages behind Ahead show the same results as Ahead, which
// isn't on screen while one of them is. So whichever is shown keeps them up
// to date.

extension View {
    /// Calculates `session`'s plan when its results are missing or out of
    /// date, then how much longer you work for each group of its spending,
    /// while the view is on screen.
    func keepsUpToDate(_ session: PlanSession) -> some View {
        modifier(PlanKeptUpToDate(session: session))
    }

    /// The same for a page without a session: for the plan with `id`, or
    /// the main one, or the first.
    func keepsPlanUpToDate(_ id: PlanID? = nil) -> some View {
        background { PlanKeeper(planID: id) }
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

private struct PlanKeeper: View {
    let planID: PlanID?

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans

    var body: some View {
        let asked = planID.flatMap { library.library.plans[$0] }
        if let plan = asked ?? library.mainPlan ?? library.sortedPlans.first {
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
