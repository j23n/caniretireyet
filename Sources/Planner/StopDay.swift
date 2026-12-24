import Foundation
import Model

/// When you could stop work (PLANNER.md, "Comparing plans").
public enum StopDay: Hashable, Sendable, Codable {
    /// Today: stopping on the plan's start date reaches the confidence level.
    case now
    /// The first Monday that reaches it.
    case monday(CalendarDate)
    /// No Monday up to the oldest age tried does.
    case never

    /// The Monday, when it's one to come.
    public var date: CalendarDate? {
        if case .monday(let date) = self { date } else { nil }
    }

    /// The weeks from this day to `later`, negative when that one is sooner,
    /// for a plan that starts on `start`. `nil` when either is never.
    public func weeks(until later: StopDay, from start: CalendarDate) -> Int? {
        func day(_ stop: StopDay) -> CalendarDate? { stop == .now ? start : stop.date }
        guard let first = day(self), let last = day(later) else { return nil }
        return first.days(to: last) / 7
    }
}

extension Planner {
    /// When you could stop with `plan`: the search for the earliest Monday
    /// without the rest of a run, for comparing one plan with another. It
    /// uses 10,000 runs whatever the plan asks for, and the same futures for
    /// every plan with the same seed.
    ///
    /// - Parameter near: where to start looking, such as the day found for
    ///   the plan before a change: the closer, the quicker.
    ///
    /// Throws ``PlannerError/invalidPlan(_:)`` when the plan has errors, and
    /// `CancellationError` when the task is cancelled.
    public static func stopDay(of plan: PlanDocument, library: Library, near: CalendarDate? = nil,
                               options: PlannerOptions = PlannerOptions()) async throws -> StopDay {
        try await withTaskExecutorPreference(PlannerExecutor.shared) {
            let model = try model(of: plan, library: library, options: options)
            let engine = try await Engine.make(model: model, ages: [], maxAge: model.currentAge,
                                               runs: options.mondayRuns)
            return try await engine.stopDay(near: near, maxAge: maxAge(of: model, options: options))
        }
    }

    /// `plan` as the engine reads it. Throws its errors.
    static func model(of plan: PlanDocument, library: Library, options: PlannerOptions) throws -> PlanModel {
        let (model, issues) = PlanInterpreter.interpret(plan: plan, library: library, options: options)
        guard let model else { throw PlannerError.invalidPlan(issues) }
        return model
    }

    /// The oldest age at which a run tries to stop.
    static func maxAge(of model: PlanModel, options: PlannerOptions) -> Int {
        max(model.currentAge, min(model.endAge - 1, max(options.maxRetirementAge, model.planAge ?? 0)))
    }
}

extension Engine {
    /// The first Monday after the start.
    var firstMonday: CalendarDate { model.startDate.adding(days: 7).mondayOnOrBefore }

    /// The first Monday on or after the birthday at `age`, none before
    /// ``firstMonday``.
    func monday(at age: Int) -> CalendarDate {
        Planner.monday(atAge: age, birthDate: model.birthDate, start: model.startDate)
    }

    /// When you could stop: out from `near` in steps that grow, from half a
    /// year, until the level is crossed, then by halving.
    func stopDay(near: CalendarDate?, maxAge: Int) async throws -> StopDay {
        let last = monday(at: maxAge)
        var trials = DayTrials(engine: self)
        var step = 26
        // Stopping on `low` misses the level, or is before the first day.
        var low: CalendarDate
        var high = min(last, max(firstMonday, near?.mondayOnOrBefore ?? last))
        if try await trials.reaches(high) {
            while true {
                low = max(model.startDate, high.adding(days: -7 * step))
                if low < firstMonday { low = model.startDate }
                guard try await trials.reaches(low) else { break }
                if low == model.startDate { return .now }
                high = low
                step *= 4
            }
        } else {
            while true {
                guard high < last else { return .never }
                low = high
                high = min(last, high.adding(days: 7 * step))
                if try await trials.reaches(high) { break }
                step *= 4
            }
        }
        return .monday(try await trials.firstMonday(after: low, through: high))
    }
}

/// The days one search has tried.
struct DayTrials {
    let engine: Engine
    var progress: ProgressReporter?
    private var tried: [(schedule: AgeSchedule, lasts: [Bool])] = []

    init(engine: Engine, progress: ProgressReporter? = nil) {
        self.engine = engine
        self.progress = progress
    }

    /// Whether stopping work on `date` reaches the confidence level.
    mutating func reaches(_ date: CalendarDate) async throws -> Bool {
        let schedule = AgeSchedule(model: engine.model, retiring: date)
        let lasts = try await engine.successes(schedule: schedule, after: tried)
        tried.append((schedule, lasts))
        progress?.advance()
        return Double(lasts.count { $0 }) / Double(lasts.count) >= engine.model.confidence
    }

    /// Halves the weeks from `low`, which misses the level, to the Monday
    /// `high`, which reaches it.
    mutating func firstMonday(after low: CalendarDate, through high: CalendarDate) async throws -> CalendarDate {
        var (low, high) = (low, high)
        while low.days(to: high) > 7 {
            let weeks = (low.days(to: high) + 6) / 7
            let middle = high.adding(days: -weeks / 2 * 7)
            if try await reaches(middle) { high = middle } else { low = middle }
        }
        return high
    }
}
