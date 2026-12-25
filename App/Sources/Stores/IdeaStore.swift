import Foundation
import Model
import Observation
import Planner

/// What ideas to change a plan do to the day you could stop (UI.md, "Today"
/// and "Try an idea"): Today's *Try a change* and Ahead's ideas show the same
/// ones. Each is worked out once for the plan and the library as they are,
/// one after the other, and kept in memory.
@Observable @MainActor
final class IdeaStore {
    /// An idea, or a smaller budget for something.
    enum Change: Hashable, Sendable {
        case idea(PlanIdea)
        case spendLess(CategoryID)
    }

    /// A plan with one of them, to work out.
    struct Trial: Sendable {
        var change: Change
        var draft: PlanDocument

        /// `option` in the plan; for one the plan has, the plan without it.
        init(_ option: PlanIdea.Option) {
            change = .idea(option.idea)
            draft = option.isIn ? option.without : option.with
        }

        init(_ less: SpendLess) {
            change = .spendLess(less.category)
            draft = less.with
        }
    }

    /// What the days are worked out from: the plan's own day, once it's known.
    struct Basis: Equatable, Sendable {
        var plan: PlanDocument
        var revision: Int
        var day: StopDay?
    }

    /// What was found, and from what.
    struct Found: Equatable {
        /// `nil` when the plan can't run with it.
        var effect: TrialEffect?
        var basis: Basis
    }

    private struct Key: Hashable {
        var plan: PlanID
        var change: Change
    }

    private var found: [Key: Found] = [:]

    @ObservationIgnored private let library: LibraryStore
    @ObservationIgnored private let find: TrialStore.Finder

    init(library: LibraryStore,
         find: @escaping TrialStore.Finder = { trial, library, before, today in
             try await Planner.effect(of: trial, library: library, before: before,
                                      options: PlannerOptions(today: today))
         }) {
        self.library = library
        self.find = find
    }

    /// The last effect found for `change` to the plan with `id`, also when
    /// it's from before the plan's latest change.
    func found(_ change: Change, in id: PlanID) -> Found? {
        found[Key(plan: id, change: change)]
    }

    /// Works out the `trials` it doesn't know yet for `basis`. Nothing
    /// before the plan's own day is known. Cancelling the calling task stops
    /// it, and what it found stays.
    func find(_ trials: [Trial], basis: Basis) async {
        guard let day = basis.day else { return }
        let snapshot = library.library, today = library.asOfDate
        for trial in trials {
            let key = Key(plan: basis.plan.id, change: trial.change)
            guard found[key]?.basis != basis else { continue }
            var draft = PlanTrial(basis.plan)
            draft.draft = trial.draft
            let effect = try? await find(draft, snapshot, day, today)
            guard !Task.isCancelled else { return }
            found[key] = Found(effect: effect, basis: basis)
        }
    }
}
