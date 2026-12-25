import Foundation
import Model
import Planner

/// The parts of a library a plan run reads: settings (birth date, base
/// currency), accounts, instruments and history (valuations, prices, FX,
/// inflation). Plans, projections and import profiles are left out, so
/// saving a headline or a baseline doesn't make a plan run again.
struct PlanRunInputs: Hashable, Sendable {
    /// The settings without what the Planner never reads, which only the
    /// screens use: the main plan and the person's name. So "Set as Main
    /// Plan" doesn't make every plan's results out of date. The inflation
    /// index stays: the pace age puts the saving pace in today's money with it.
    var settings: LibrarySettings
    var accounts: [AccountID: Account]
    var instruments: [InstrumentID: Instrument]
    var months: [YearMonth: MonthFile]

    init(_ library: Library) {
        var settings = library.settings
        settings.mainPlan = nil
        settings.person?.name = nil
        self.settings = settings
        accounts = library.accounts
        instruments = library.instruments
        months = library.months
    }
}

/// The `PlanEngine` the app uses: the Planner.
///
/// - **Modes.** `.full` runs every run the plan asks for over every
///   retirement age; `.fast` (sliders being dragged) runs
///   `PlannerOptions.defaultFastRuns` runs with the same random draws, over
///   a coarse grid of ages refined around the answer.
/// - **Cache.** Results are kept per plan, library inputs, mode and start
///   date, so going back to a plan, trying a change again or keeping it
///   doesn't run again; ``cachedResults(for:)`` looks without running.
///   An edit sheet's previews share it, two results a pause in typing, so it
///   holds 64: enough that a few edits don't push out the plan's own runs.
///   Results kept on the device from an earlier launch come back in through
///   ``remember(_:for:)``.
/// - **Progress.** The Planner's `PlannerProgress`, in a `PlanRunProgress`.
/// - **Cancellation.** Runs stop promptly when their task is cancelled
///   (`PlanStore` cancels a superseded run); cancelled runs aren't cached.
struct PlannerPlanEngine: PlanEngine {
    private let cache = PlanRunCache(capacity: 64)

    var version: String { Planner.engineVersion }

    func run(_ request: PlanRunRequest, progress: PlanProgressHandler?) async throws -> PlanResults {
        // Running never comes back empty.
        guard let results = try await resolve(request, running: true, progress: progress) else {
            throw CancellationError()
        }
        return results
    }

    func cachedResults(for request: PlanRunRequest) async -> PlanResults? {
        try? await resolve(request, running: false, progress: nil)
    }

    /// Keeps a plan's own results, as its run would have.
    func remember(_ results: PlanResults, for request: PlanRunRequest) async {
        await cache.insert(results, for: PlanRunCache.Key(plan: request.plan, inputs: PlanRunInputs(request.library),
                                                         mode: request.mode, asOf: request.asOf))
    }

    /// Each group of spending taken out on its own, with the futures the
    /// first Monday was found with.
    func groupTimes(for request: PlanRunRequest, stop: CalendarDate) async throws -> [GroupTime] {
        try await Planner.groupTimes(of: request.plan, library: request.library, stop: stop,
                                     options: Self.options(for: request.mode, asOf: request.asOf))
    }

    /// The results of `request`: from the cache, else run when `running`
    /// (else `nil`).
    private func resolve(_ request: PlanRunRequest, running: Bool, progress: PlanProgressHandler?) async throws
        -> PlanResults? {
        let key = PlanRunCache.Key(plan: request.plan, inputs: PlanRunInputs(request.library), mode: request.mode,
                                   asOf: request.asOf)
        if let cached = await cache.value(for: key) { return cached }
        guard running else { return nil }
        return try await results(for: key, library: request.library,
                                 progress: progress.map { Self.reporting($0, mode: request.mode) })
    }

    /// The Planner's progress, handed to `handler` as a `PlanRunProgress`.
    private static func reporting(_ handler: @escaping PlanProgressHandler, mode: PlanRunMode)
        -> @Sendable (PlannerProgress) -> Void {
        { handler(PlanRunProgress(mode: mode, planner: $0)) }
    }

    // MARK: Running

    /// The Planner's options for a run in `mode` starting on `asOf`.
    static func options(for mode: PlanRunMode, asOf: CalendarDate) -> PlannerOptions {
        switch mode {
        case .full:
            // With the first Monday, the coast age and the pace age, which check-ins record,
            // and the earliest age without each uncertain windfall, for the
            // plan's words.
            PlannerOptions(mode: .full, ageScan: .full, solveEarliestMonday: true, solveCoastAge: true,
                           solveWithoutWindfalls: true, solvePaceAge: true, today: asOf)
        case .fast:
            PlannerOptions(mode: .fast(runs: PlannerOptions.defaultFastRuns), ageScan: .headline, today: asOf)
        }
    }

    /// Runs the Planner for `key` and keeps the results.
    private func results(for key: PlanRunCache.Key, library: Library,
                         progress: (@Sendable (PlannerProgress) -> Void)?) async throws -> PlanResults {
        try Task.checkCancellation()
        let result: PlanResult
        do {
            result = try await Planner.run(plan: key.plan, library: library,
                                           options: Self.options(for: key.mode, asOf: key.asOf),
                                           progress: progress)
        } catch let error as PlannerError {
            throw PlanEngineError.invalidPlan(Self.message(for: error))
        }
        try Task.checkCancellation()
        let results = PlanResults(result: result, mode: key.mode,
                                  birthDate: library.settings.person?.birthDate ?? result.start.date)
        await cache.insert(results, for: key)
        return results
    }

    /// Why a plan can't run, in one sentence per error.
    static func message(for error: PlannerError) -> String {
        let errors = error.issues.filter(\.isError).map(\.message)
        return errors.isEmpty ? "The plan can't run." : errors.joined(separator: " ")
    }

    // MARK: Validation

    /// The plan's problems without running it (`Planner.validate`), off the
    /// main actor: it takes about a tenth of a second.
    static func validate(_ plan: PlanDocument, library: Library, asOf: CalendarDate) async -> [PlanIssue] {
        await Task.detached(priority: .userInitiated) {
            Planner.validate(plan: plan, library: library, options: PlannerOptions(today: asOf))
        }.value
    }
}

/// The latest results of the engine, keyed by everything that goes into a
/// run. Holds at most `capacity` results; the oldest go first.
actor PlanRunCache {
    struct Key: Hashable, Sendable {
        var plan: PlanDocument
        var inputs: PlanRunInputs
        var mode: PlanRunMode
        var asOf: CalendarDate
    }

    private let capacity: Int
    private var entries: [Key: PlanResults] = [:]
    private var order: [Key] = []

    init(capacity: Int) {
        self.capacity = max(1, capacity)
    }

    func value(for key: Key) -> PlanResults? {
        entries[key]
    }

    func insert(_ value: PlanResults, for key: Key) {
        if entries.updateValue(value, forKey: key) == nil {
            order.append(key)
        }
        while order.count > capacity {
            entries[order.removeFirst()] = nil
        }
    }
}
