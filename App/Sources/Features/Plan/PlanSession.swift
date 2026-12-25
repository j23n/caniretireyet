import Foundation
import Model
import Observation
import Planner
import Tracker

/// One plan on screen: its edits, its runs and what's tried on it. Created
/// by `PlanScreen` for the plan it shows; the numbers themselves live in
/// `PlanStore`, the plan in `LibraryStore` and the change being tried in
/// `TrialStore`.
///
/// - **Runs only on request.** Nothing runs after an edit. The results shown
///   stay until new ones are there (``calculate()``, ⌘R), and ``state`` says
///   when they're out of date and why. Results the engine kept for exactly
///   the current inputs are picked up without a run (``refresh()``), e.g.
///   after changing an input back.
/// - **Editing.** Edits change a draft at once and are saved to the library
///   after a short pause (and when the screen goes away). Validation
///   (`Planner.validate`, a tenth of a second) still follows every edit.
///   Editing while a run is going lets it finish; its results then show as
///   out of date.
/// - **Trying.** While a change is tried, the answer, the chart and the
///   numbers are the plan's with it (``shownPlan``). Once it rests for a
///   moment, Ahead runs it: a quick estimate with fewer runs, then the full
///   set (``runTried()``).
///
/// What the pages show that's worked out from the plan, the library and the
/// results shown (``derived(locale:)``, ``progress``,
/// ``trends(grain:lastYears:)``) is worked out once for each change of
/// them, not each time a page draws.
@Observable @MainActor
final class PlanSession {
    let planID: PlanID
    private let library: LibraryStore
    private let plans: PlanStore

    /// Edits not saved yet.
    private(set) var draft: PlanDocument?
    /// Problems found by validating the plan as shown.
    private(set) var validationIssues: [PlanIssue] = []
    /// The last save that failed, e.g. a read-only library.
    private(set) var saveError: String?

    /// The chapter selected on the map and in the chapters list, by a year
    /// it covers, so it stays put while edits renumber the chapters.
    var selectedChapterYear: Int?

    @ObservationIgnored private let progressMemo = Memo<ProgressKey, PlanProgress>()
    @ObservationIgnored private let trendsMemo = Memo<TrendsKey, PlanTrends>()
    @ObservationIgnored private let derivedMemo = Memo<DerivedKey, PlanDerived>()
    @ObservationIgnored private let baseDerivedMemo = Memo<DerivedKey, PlanDerived>()

    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var validateTask: Task<Void, Never>?
    @ObservationIgnored private var runTask: Task<Void, Never>?

    /// How long edits wait before they're saved.
    private let saveDelay: Duration = .milliseconds(700)

    init(planID: PlanID, library: LibraryStore, plans: PlanStore) {
        self.planID = planID
        self.library = library
        self.plans = plans
    }

    // MARK: The plan

    /// The plan as shown: the unsaved draft, else the library's.
    var plan: PlanDocument? {
        draft ?? library.library.plans[planID]
    }

    var canEdit: Bool { library.canEdit }

    // MARK: Progress and Trends

    /// What Progress and Trends are worked out from: the library as it is,
    /// the plan as shown, through the latest check-in.
    private struct ProgressKey: Equatable {
        var revision: Int
        var document: PlanDocument?
        var asOf: CalendarDate
    }

    private struct TrendsKey: Equatable {
        var progress: ProgressKey
        var grain: PeriodGrain
        var lastYears: Int?
    }

    private var progressKey: ProgressKey {
        ProgressKey(revision: library.revision, document: plan, asOf: library.asOfDate)
    }

    /// The plan's years, answers and milestones reached (the Planner's
    /// `PlanProgress`), which Progress and Trends both show.
    var progress: PlanProgress {
        progressMemo.value(for: progressKey) {
            PlanProgress(plan: planID, document: plan, library: library.library, valuator: library.valuator,
                         asOf: library.asOfDate)
        }
    }

    /// Trends' page by `grain` over the last `lastYears` (all of them when
    /// `nil`), from ``progress``.
    func trends(grain: PeriodGrain, lastYears: Int?) -> PlanTrends {
        let progress = self.progress
        return trendsMemo.value(for: TrendsKey(progress: progressKey, grain: grain, lastYears: lastYears)) {
            PlanTrends(progress: progress, valuator: library.valuator, grain: grain, lastYears: lastYears,
                       asOf: library.asOfDate)
        }
    }

    /// The plan's latest answer: its results, unless a check-in recorded a
    /// newer one, else its last recorded (``PlanStore/latestAnswer(of:)``).
    var latestAnswer: LatestAnswer? {
        plans.latestAnswer(of: planID)
    }

    /// Replaces the plan with an edited copy; it's saved after a pause.
    func update(_ plan: PlanDocument) {
        guard plan != self.plan else { return }
        draft = plan
        saveError = nil
        saveTask?.cancel()
        let delay = saveDelay
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
        scheduleValidation()
    }

    /// Edits the plan in place.
    func edit(_ change: (inout PlanDocument) -> Void) {
        guard var plan else { return }
        change(&plan)
        update(plan)
    }

    /// Saves the draft now, if there is one. It doesn't run the plan: the
    /// results show as out of date until the user recalculates. If the
    /// library refuses the edit (read-only, being moved), the draft stays
    /// on screen with ``saveError``, and the next save tries again.
    func saveNow() {
        saveTask?.cancel()
        saveTask = nil
        guard let draft else { return }
        do {
            try library.save(draft)
            self.draft = nil
        } catch {
            saveError = LibraryStore.describe(error)
        }
    }

    /// Checks the plan as shown, off the main actor, after a short pause.
    func scheduleValidation(after delay: Duration = .milliseconds(250)) {
        validateTask?.cancel()
        guard let plan else { return }
        let snapshot = library.library
        let asOf = library.asOfDate
        validateTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            let issues = await PlannerPlanEngine.validate(plan, library: snapshot, asOf: asOf)
            guard !Task.isCancelled else { return }
            self?.validationIssues = issues
        }
    }

    /// Every issue to show on Inputs: validation, and warnings from the
    /// latest run of the plan as shown, in words for the screen
    /// (``PlanIssueText``).
    var inputIssues: PlanInputIssues {
        var issues = validationIssues
        if let results = baseResults, results.details.planHash == plan.map({ Planner.planHash($0) }) {
            issues += results.details.issues
        }
        return PlanInputIssues(PlanIssueText.humanized(issues, plan: plan, library: library.library))
    }

    /// The warnings of the results shown, in words for the screen, each once.
    var resultWarnings: [PlanIssue] {
        PlanResultsText.warnings(PlanIssueText.humanized(shownResults?.details.issues ?? [], plan: plan,
                                                         library: library.library))
    }

    /// The currency of the plan's amounts: the library's base currency.
    var currency: CurrencyCode { library.settings.baseCurrency }

    // MARK: What's shown

    /// The plan with the changes being tried (``PlanStore/tried(_:)``);
    /// `nil` when none are.
    var tried: PlanDocument? { plans.tried(planID) }

    /// The plan as the page shows it: with the changes being tried.
    var shownPlan: PlanDocument? { tried ?? plan }

    /// The plan's own results.
    var baseResults: PlanResults? { plans.results(of: planID) }

    /// Whether the plan's own results fit the plan and library as they are.
    var baseIsUpToDate: Bool {
        baseResults != nil && plans.staleReasons(of: planID, .base, plan: plan).isEmpty
    }

    /// The results the charts show and why they're out of date: those of the
    /// plan with what's tried while there's something, else the plan's own.
    /// Until what's tried has run, the plan's own show, out of date.
    private var shown: (results: PlanResults, reasons: [PlanStaleReason])? {
        let base = baseResults.map { ($0, plans.staleReasons(of: planID, .base, plan: plan)) }
        guard tried != nil else { return base }
        if let results = plans.results(of: planID, .tried) {
            return (results, plans.staleReasons(of: planID, .tried))
        }
        return base.map { ($0.0, $0.1 + [.trying]) }
    }

    /// The results the charts show (see ``state`` for whether
    /// they're out of date).
    var shownResults: PlanResults? { shown?.results }

    /// What the results area shows: results (maybe out of date), else the
    /// answer recorded at the last check-in, else nothing; whether a run is
    /// going; and the button that brings it up to date. Not how far along
    /// the run is (``runProgress``, which only the progress card reads), so
    /// the views don't redraw with every progress update (on the Mac, the
    /// toolbar and the results redrawing ten times a second while the
    /// window laid itself out could loop).
    var state: PlanResultsState {
        let content: PlanResultsState.Content
        var reasons: [PlanStaleReason] = []
        if let shown {
            content = .results(shown.results)
            reasons = shown.reasons
        } else if let recorded = plans.recordedHeadlines(for: planID).last {
            let changed = plan.map { recorded.planHash != Planner.planHash($0) } ?? false
            content = .recorded(RetirementAnswer(recorded: recorded, birthDate: library.settings.person?.birthDate),
                                planChanged: changed)
        } else {
            content = .nothing
        }
        return PlanResultsState(content: content, staleReasons: reasons, canCancel: canCancelRun,
                                isRunning: isRunning)
    }

    /// Whether a run of this plan is in progress (also a check-in's).
    var isRunning: Bool { plans.isRunning(planID) }

    /// Where the run the screen waits for is: that of what's tried, the
    /// plan's own, or a check-in's recording the month's answer.
    var runProgress: PlanRunProgress? {
        for kind in [PlanRunKey.Kind.tried, .base, .checkIn] {
            if let progress = plans.progress(of: planID, kind) { return progress }
        }
        return nil
    }

    /// Whether the plan with what's tried is running.
    var isRunningTried: Bool { plans.isRunning(planID, .tried) }

    /// Whether the run in progress is only a check-in's, which can't be cancelled here.
    var isCheckInRun: Bool {
        plans.isRunning(planID, .checkIn) && !canCancelRun
    }

    private var canCancelRun: Bool {
        [PlanRunKey.Kind.tried, .base].contains { plans.isRunning(planID, $0) }
    }

    /// Why the latest run failed.
    var runError: String? { plans.errors[planID] }

    // MARK: Running

    /// Shows what's already calculated for the plan and library as they are
    /// now (results the engine kept), and validates the plan. Never runs it:
    /// on appear and whenever the library changes.
    func refresh() async {
        guard draft == nil, library.library.plans[planID] != nil else { return }
        scheduleValidation(after: .zero)
        if !baseIsUpToDate {
            await plans.lookUp(planID)
        }
    }

    /// Calculate, Recalculate (⌘R): saves any pending edit, then runs what
    /// the screen shows that's missing or out of date: the plan's own
    /// results, then the plan with what's tried. Up-to-date results aren't
    /// run again.
    func calculate() {
        saveNow()
        runTask?.cancel()
        runTask = Task { [weak self] in
            guard let self else { return }
            if !baseIsUpToDate {
                guard await plans.run(planID) != nil, !Task.isCancelled else { return }
            }
            await runTried()
        }
    }

    /// Runs the plan with what's tried, unless its full results are there:
    /// a quick estimate with fewer runs, then every run, with the same
    /// random draws (PLANNER.md, "Engine details"). Cancelling the calling
    /// task, or trying something else, stops it.
    func runTried() async {
        guard let tried else { return }
        for mode in [PlanRunMode.fast, .full] {
            if await plans.lookUp(planID, .tried) { return }
            guard !Task.isCancelled, self.tried == tried,
                  await plans.run(planID, .tried, mode: mode) != nil,
                  !Task.isCancelled, self.tried == tried else { return }
        }
    }

    /// Stops the runs this screen started; results stay as they were. A
    /// check-in's run goes on: it records the month's answer.
    func cancel() {
        runTask?.cancel()
        runTask = nil
        plans.cancel(planID)
    }

    // MARK: Derived

    /// What ``derived(locale:)`` is worked out from.
    private struct DerivedKey: Equatable {
        var revision: Int
        var document: PlanDocument?
        var results: PlanResults?
        var asOf: CalendarDate
        var locale: Locale
    }

    /// What the plan's pages show that's worked out from the plan as shown,
    /// with what's tried, the library and the results shown, in `locale`'s
    /// words: worked out once for each change of them.
    func derived(locale: Locale) -> PlanDerived {
        let key = DerivedKey(revision: library.revision, document: shownPlan, results: shownResults,
                             asOf: library.asOfDate, locale: locale)
        return derivedMemo.value(for: key) { derived(for: key) }
    }

    /// The same, for the plan as it is and its own results: what *Your life
    /// ahead* and the plan's inputs show.
    func baseDerived(locale: Locale) -> PlanDerived {
        let key = DerivedKey(revision: library.revision, document: plan, results: baseResults,
                             asOf: library.asOfDate, locale: locale)
        return baseDerivedMemo.value(for: key) { derived(for: key) }
    }

    private func derived(for key: DerivedKey) -> PlanDerived {
        PlanDerived(plan: key.document, library: library.library, valuator: library.valuator,
                    results: key.results, asOf: key.asOf, reached: progress.reached, locale: key.locale)
    }

    // MARK: Chapters

    /// The index of the selected chapter in `chapters`.
    func selectedChapter(in chapters: PlanChaptersModel) -> Int? {
        selectedChapterYear.flatMap { chapters.chapterIndex(nearest: $0) }
    }

    /// Selects the chapter at `index` of `chapters`, by its first year.
    func selectChapter(_ index: Int?, in chapters: PlanChaptersModel) {
        guard let index, chapters.chapters.chapters.indices.contains(index) else {
            selectedChapterYear = nil
            return
        }
        selectedChapterYear = chapters.chapters.chapters[index].years.lowerBound
    }

    /// Saves `document`, this plan with a change, as a new plan named `name`
    /// ("Base case, changed" when it's empty); this plan stays as it was.
    /// Returns the new plan's ID.
    func saveAsNewPlan(_ document: PlanDocument, named name: String) throws -> PlanID {
        saveNow()
        return try library.saveCopy(of: document, named: name)
    }

    // MARK: Previews

    /// The results of the plan with a change not made yet
    /// (``PlanStore/preview(_:mode:)``): an editor's *With this change*.
    func preview(_ document: PlanDocument, mode: PlanRunMode) async throws -> PlanResults {
        try await plans.preview(document, mode: mode)
    }

    /// The results of `document` already calculated, full ones first.
    func cachedPreview(_ document: PlanDocument) async -> PlanResults? {
        await plans.cachedPreview(document, modes: [.full, .fast])
    }

    /// Calculates the plan when its own results are missing or out of
    /// date and nothing runs: the plan screen does it on its own, in the
    /// background, so there's no *Calculate* to press. A plan whose last
    /// run failed waits for *Try Again*.
    func calculateIfNeeded() {
        guard canEdit, !isRunning, runError == nil, plan != nil, !baseIsUpToDate else { return }
        calculate()
    }

    // MARK: Bindings

    /// The plan for the editors (`$session.editablePlan`): reads the plan
    /// shown, and an edit replaces it (saved after a pause).
    var editablePlan: PlanDocument {
        get {
            plan ?? PlanDocument(id: planID, name: "", retirement: PlanRetirement(age: .earliest),
                                 spending: PlanSpending(working: 0, retired: 0))
        }
        set { update(newValue) }
    }
}
