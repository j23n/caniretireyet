import Foundation
import Glance
import Model
import Observation
import Planner
import Tracker
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Keeps the widgets' snapshot (UI.md, "Widgets") in step with the library
/// and the main plan's answer. The widget extension never opens the library:
/// it draws the snapshot this store writes into the App Group's container
/// (``AppGroup``), and redraws when asked to.
///
/// `AppModel` calls ``refresh()`` a second after ``inputs`` change: the library
/// loads or changes (here or on the other device), or the main plan gets new
/// results. An unchanged snapshot isn't written again.
@Observable @MainActor
final class WidgetStore {
    /// Where the snapshot is written; `nil` in previews and in a build
    /// without the App Group, where nothing is written.
    @ObservationIgnored let snapshotURL: URL?
    @ObservationIgnored private let library: LibraryStore
    @ObservationIgnored private let plans: PlanStore
    @ObservationIgnored private let budgets: BudgetStore
    @ObservationIgnored private let preferences: AppPreferences
    /// The snapshot last written.
    @ObservationIgnored private var written: GlanceSnapshot?

    init(library: LibraryStore, plans: PlanStore, budgets: BudgetStore, preferences: AppPreferences,
         snapshotURL: URL?) {
        self.library = library
        self.plans = plans
        self.budgets = budgets
        self.preferences = preferences
        self.snapshotURL = snapshotURL
    }

    /// What the snapshot is made from: when it changes, so may the snapshot.
    struct Inputs: Hashable {
        var isReady: Bool
        var revision: Int
        var answer: RetirementAnswer?
        var usesNewDesign: Bool
    }

    var inputs: Inputs {
        Inputs(isReady: library.phase == .ready, revision: library.revision, answer: plans.mainHeadline,
               usesNewDesign: preferences.usesNewDesign)
    }

    /// The snapshot of the library as it is; `nil` until it's loaded. The
    /// answer is the main plan's latest (``PlanStore/mainAnswer``), as on
    /// Today, with its amounts in the base currency, as the snapshot's.
    func snapshot(today: CalendarDate = .today()) -> GlanceSnapshot? {
        guard library.phase == .ready else { return nil }
        let checkIn = CheckInGlance(last: library.latestCheckIn, today: today)
        let answer = plans.mainHeadline
        // Net worth today, as Today has it.
        var snapshot = GlanceSnapshot(library: library.library, valuator: library.valuator, asOf: today,
                                      answer: answer, checkIn: checkIn)
        snapshot.milestone = nextMilestone()
        snapshot.journey = journey(asOf: today)
        snapshot.budget = budget()
        snapshot.usesNewDesign = preferences.usesNewDesign
        return snapshot
    }

    /// The day you could stop with the main plan, as the widgets of the new
    /// design say it, for the Mac's menu bar. `nil` before there's an answer.
    func stop(on today: CalendarDate = .today(), locale: Locale) -> StopGlance? {
        guard library.phase == .ready, let answer = plans.mainHeadline else { return nil }
        return StopGlance(answer, birthDate: library.settings.person?.birthDate, today: today, locale: locale)
    }

    /// The month Budget opens on, against the main plan's budget or the
    /// first one's, without a change that's only being tried.
    private func budget() -> BudgetGlance? {
        let month = budgets.month(budgets.latestMonth)
        let plan = library.mainPlan ?? library.sortedPlans.first
        return BudgetGlance(month, budget: budgets.budget(for: month.month, plan: plan), settings: library.settings,
                            plan: plan)
    }

    /// The way there so far (UI.md, "Notifications"): the main plan's
    /// answers, the milestones it reached, and what the last two years added.
    private func journey(asOf today: CalendarDate) -> JourneyGlance {
        var reached: [CalendarDate] = []
        var spending: Decimal?
        if let main = library.settings.mainPlan, let plan = library.library.plans[main] {
            reached = plans.planProgress(of: main, document: plan).reached.map(\.date)
            spending = MilestoneLadder.spending(of: plan)
        }
        return JourneyGlance(library: library.library, valuator: library.valuator, asOf: today, reached: reached,
                             yearlySpending: spending)
    }

    /// The main plan's next milestone, as Progress shows it (UI.md,
    /// "Milestones"), from the same results as the answer; `nil` without a
    /// main plan or a milestone ahead.
    private func nextMilestone() -> MilestoneGlance? {
        guard let main = library.settings.mainPlan, let plan = library.library.plans[main] else { return nil }
        let milestones = PlanMilestones(plan: plan, library: library.library, valuator: library.valuator,
                                        asOf: library.asOfDate, results: plans.latestResults(of: main),
                                        reached: plans.planProgress(of: main, document: plan).reached)
        guard let next = milestones.next else { return nil }
        return MilestoneGlance(next.milestone, progress: next.progress, typically: milestones.nextDate)
    }

    /// Writes the snapshot if it changed, off the main thread, then asks the
    /// widgets to redraw. A failed write is tried again at the next change.
    func refresh() async {
        guard let url = snapshotURL, let snapshot = snapshot(), snapshot != written else { return }
        written = snapshot
        do {
            try await Task.detached(priority: .utility) {
                try GlanceFile.write(snapshot, to: url)
            }.value
        } catch {
            written = nil
            return
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }
}

extension MilestoneGlance {
    /// A Planner milestone, as the widgets read it.
    init(_ milestone: Milestone, progress: Double, typically: CalendarDate?) {
        switch milestone.kind {
        case .yearsOfSpending(let years):
            self.init(kind: .yearsOfSpending, amount: milestone.amount, years: years, progress: progress,
                      typically: typically)
        case .shareOfNeeded:
            self.init(kind: .shareOfNeeded, amount: milestone.amount, share: milestone.share, progress: progress,
                      typically: typically)
        case .crossover:
            self.init(kind: .crossover, amount: milestone.amount, progress: progress, typically: typically)
        case .roundAmount, .coastPoint:
            self.init(kind: .roundAmount, amount: milestone.amount, progress: progress, typically: typically)
        }
    }
}
