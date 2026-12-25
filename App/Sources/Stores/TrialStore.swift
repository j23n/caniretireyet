import Foundation
import Model
import Observation
import Planner

/// The changes being tried (UI.md, "Undo and Keep"): a plan with changes
/// that aren't saved, and what they do to the day you could stop. The app
/// has one for every place that tries something, Budget and Ahead, so a year
/// off and a smaller budget are tried together, and the same *Undo* and
/// *Keep* (``TrialBar``) end them.
///
/// One plan is tried at a time. It's kept in memory only, so it survives
/// moving between screens but not closing the app. When the library changes
/// under it, on another device for example, it moves onto the new plan, or
/// ends when something it changed is gone (Planner's `PlanTrial`).
@Observable @MainActor
final class TrialStore {
    /// What the change does to the day you could stop.
    enum Outcome: Equatable {
        /// It's being worked out; the last one found, if any, is from
        /// before the latest change.
        case working(TrialEffect?)
        case found(TrialEffect)
        /// The plan with the change can't run, and why.
        case failed(String)

        /// The latest effect found, also while the next one is worked out.
        var effect: TrialEffect? {
            switch self {
            case .working(let last): last
            case .found(let effect): effect
            case .failed: nil
            }
        }

        var hasFailed: Bool { if case .failed = self { true } else { false } }
    }

    /// Works out a trial's effect, given the saved plan's day when it's
    /// known, for a plan that starts on a day.
    typealias Finder = @Sendable (PlanTrial, Library, StopDay?, CalendarDate) async throws -> TrialEffect

    private(set) var trial: PlanTrial?
    private(set) var outcome = Outcome.working(nil)
    /// Why the last trial ended on its own, until it's dismissed.
    var notice: String?

    @ObservationIgnored private let library: LibraryStore
    @ObservationIgnored private let plans: PlanStore
    @ObservationIgnored private let find: Finder
    @ObservationIgnored private var task: Task<Void, Never>?
    /// The saved plan's day as the last trial found it, for the library it was found in.
    @ObservationIgnored private var known: (plan: PlanDocument, revision: Int, day: StopDay)?
    /// How long a change waits before its effect is worked out, so a
    /// slider being dragged doesn't start one at every step.
    @ObservationIgnored private let delay: Duration
    /// Whether ``PlanStore`` runs the plan being tried for its chart: the
    /// app's own store's, not one a sheet makes for itself.
    @ObservationIgnored private let runsPlan: Bool

    init(library: LibraryStore, plans: PlanStore, runsPlan: Bool = false, delay: Duration = .milliseconds(150),
         find: @escaping Finder = { trial, library, before, today in
             try await Planner.effect(of: trial, library: library, before: before,
                                      options: PlannerOptions(today: today))
         }) {
        self.library = library
        self.plans = plans
        self.runsPlan = runsPlan
        self.delay = delay
        self.find = find
    }

    /// The plan with `id` as the screens show it: with the change being
    /// tried, else as it's saved.
    func plan(_ id: PlanID) -> PlanDocument? {
        if let trial, trial.saved.id == id { return trial.draft }
        return library.library.plans[id]
    }

    /// Tries a change to the plan with `id`, on top of the ones being tried.
    /// Changing it back to the saved plan ends the trial, and trying another
    /// plan throws this one's changes away.
    func change(_ id: PlanID, _ edit: (inout PlanDocument) -> Void) {
        guard library.canEdit, let saved = library.library.plans[id] else { return }
        var next = trial?.saved.id == id ? trial ?? PlanTrial(saved) : PlanTrial(saved)
        let before = next.draft
        edit(&next.draft)
        next.draft.id = id
        guard next.draft != before else { return }
        if trial?.saved.id != id { outcome = .working(nil) }
        notice = nil
        show(next)
    }

    /// Throws the changes away.
    func undo() {
        end()
    }

    /// The levers, the ideas and what's tried in the plan with `id`.
    func levers(_ id: PlanID) -> PlanLevers? {
        guard let plan = library.library.plans[id] else { return nil }
        let saved = trial?.saved.id == id ? trial?.saved ?? plan : plan
        return PlanLevers(saved: saved, draft: self.plan(id) ?? saved, results: plans.results(of: id),
                          start: saved.startDate(in: library.library, today: library.asOfDate),
                          birthDate: library.settings.person?.birthDate)
    }

    /// Tries the plan with `id` with what `edit` makes of its levers.
    func move(_ id: PlanID, _ edit: (PlanLevers) -> PlanDocument) {
        guard let levers = levers(id) else { return }
        let moved = edit(levers)
        change(id) { $0 = moved }
    }

    /// Saves the plan with the changes as a new plan named `name`, and
    /// leaves the one they were tried on as it was. Returns the new plan's
    /// ID; `nil` when nothing is tried anymore.
    func keepAsNewPlan(named name: String) throws -> PlanID? {
        guard let trial else { return nil }
        let id = try library.saveCopy(of: trial.draft, named: name)
        end()
        return id
    }

    /// Saves the plan with the changes. When the library refuses it, the
    /// trial goes on, and the library's error shows.
    func keep() {
        guard let trial else { return }
        let day: StopDay? = if case .found(let effect) = outcome { effect.after } else { nil }
        do {
            // The library changes with the save, so the trial ends first.
            end()
            try library.save(trial.draft)
            // The day it showed is the plan's, until the plan is calculated again.
            known = day.map { (trial.draft, library.revision, $0) }
        } catch {
            show(trial)
            notice = LibraryStore.describe(error)
        }
    }

    /// Moves the trial onto the library's plan after any change to the
    /// library, and works its effect out again: what you have may have changed.
    func libraryChanged() {
        guard var trial else { return }
        guard let saved = library.library.plans[trial.saved.id] else {
            end()
            notice = "The plan you were changing is gone."
            return
        }
        guard trial.rebase(onto: saved) else {
            end()
            notice = "What you were changing is gone from the plan, so nothing was kept."
            return
        }
        show(trial)
    }

    private func end() {
        task?.cancel()
        task = nil
        trial = nil
        outcome = .working(nil)
        if runsPlan { plans.setTried(nil) }
    }

    private func show(_ next: PlanTrial) {
        guard !next.isEmpty else {
            end()
            return
        }
        trial = next
        if runsPlan { plans.setTried(next.draft) }
        outcome = .working(outcome.effect)
        task?.cancel()
        task = Task { [weak self, delay] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.work(out: next)
        }
    }

    private func work(out trial: PlanTrial) async {
        let snapshot = library.library
        let revision = library.revision
        let result: Outcome
        do {
            let effect = try await find(trial, snapshot, savedDay(of: trial.saved), library.asOfDate)
            known = (trial.saved, revision, effect.before)
            result = .found(effect)
        } catch let error as PlannerError {
            result = .failed(PlannerPlanEngine.message(for: error))
        } catch is CancellationError {
            return
        } catch {
            result = .failed(PlanStore.describe(error))
        }
        guard !Task.isCancelled, self.trial == trial else { return }
        outcome = result
    }

    /// The day the library's plan with `id` could stop, when it's been
    /// found for the library as it is.
    func day(of id: PlanID) -> StopDay? {
        library.library.plans[id].flatMap { savedDay(of: $0) }
    }

    /// The day the saved plan could stop, when it's been found for the
    /// library as it is: by the last trial, or by the plan's own full run.
    private func savedDay(of plan: PlanDocument) -> StopDay? {
        if let known, known.plan == plan, known.revision == library.revision { return known.day }
        guard let answer = plans.results(of: plan.id)?.headline,
              plans.staleReasons(of: plan.id, plan: plan).isEmpty else { return nil }
        if answer.canRetireNow { return .now }
        return answer.earliestMonday.map(StopDay.monday)
    }
}
