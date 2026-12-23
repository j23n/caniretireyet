import Foundation
import Model

/// A trial of an answer to the week: a plan ready to be asked how it does
/// when work stops on any Monday, on one fixed set of random futures.
public struct MondayTrial: Sendable {
    let engine: Engine

    /// `nil` when the plan has errors. `runs` and `seed` replace the plan's.
    public init?(plan: PlanDocument, library: Library, runs: Int? = nil, seed: Int? = nil,
                 drawsByCalendarYear: Bool = false) async throws {
        var plan = plan
        if let runs { plan.simulation.runs = runs }
        if let seed { plan.simulation.seed = UInt64(seed) }
        guard let model = PlanInterpreter.interpret(plan: plan, library: library, options: PlannerOptions()).0 else {
            return nil
        }
        engine = try await withTaskExecutorPreference(PlannerExecutor.shared) {
            try await Engine.make(model: model, ages: [], maxAge: model.currentAge,
                                  drawsByCalendarYear: drawsByCalendarYear)
        }
    }

    public var confidence: Double { engine.model.confidence }
    public var startDate: CalendarDate { engine.model.startDate }
    public var currentAge: Int { engine.model.currentAge }
    public var runs: Int { engine.scenarios.runs }

    public func birthday(_ age: Int) -> CalendarDate { engine.model.retirementDate(forAge: age) }

    /// Which runs succeed when work stops on `date`.
    public func successes(on date: CalendarDate, of runs: [Int]? = nil) async throws -> [Bool] {
        let engine = engine
        let runs = runs ?? Array(0..<engine.scenarios.runs)
        let schedule = AgeSchedule(model: engine.model, retiring: date)
        return try await withTaskExecutorPreference(PlannerExecutor.shared) {
            let parts = try await parallelMap(Engine.chunks(runs.count)) { range -> [Bool] in
                var simulator = PathSimulator(model: engine.model, schedule: schedule, scenarios: engine.scenarios,
                                              start: engine.model.portfolio)
                return range.map { simulator.run(runs[$0], spending: engine.model.spending.retired).failure == nil }
            }
            return Array(parts.joined())
        }
    }

    public func rate(on date: CalendarDate) async throws -> Double {
        let settled = try await successes(on: date)
        return Double(settled.filter { $0 }.count) / Double(settled.count)
    }

    /// The first Monday found by halving that reaches the confidence level,
    /// after `low`, a Monday taken to miss it, and no later than `high`, one
    /// checked first; and how many dates it simulated.
    public func search(after low: CalendarDate, upTo high: CalendarDate) async throws -> (date: CalendarDate?, steps: Int) {
        guard try await rate(on: high) >= confidence else { return (nil, 1) }
        var top = max(1, low.days(to: high) / 7), below = 0, steps = 1
        let first = high.adding(days: -7 * top)
        while top - below > 1 {
            let middle = (below + top) / 2
            steps += 1
            if try await rate(on: first.adding(days: 7 * middle)) >= confidence { top = middle } else { below = middle }
        }
        return (first.adding(days: 7 * top), steps)
    }

    /// ``search(after:upTo:)`` simulating each run only while it's open: one
    /// that succeeds stopping on a Monday is taken to succeed on every later
    /// one, and one that fails to fail on every earlier one.
    public func settledSearch(after low: CalendarDate, upTo high: CalendarDate) async throws
        -> (date: CalendarDate?, simulated: Int) {
        let needed = (confidence * Double(runs)).rounded(.up)
        let atHigh = try await successes(on: high)
        guard Double(atHigh.filter { $0 }.count) >= needed else { return (nil, runs) }
        var top = max(1, low.days(to: high) / 7), below = 0
        let first = high.adding(days: -7 * top)
        let atLow = try await successes(on: first)
        // Runs that succeed from the earlier end on, and those still open.
        var settled = atLow.filter { $0 }.count
        var open = atHigh.indices.filter { atHigh[$0] && !atLow[$0] }
        var simulated = 2 * runs
        while top - below > 1 {
            let middle = (below + top) / 2
            let hits = try await successes(on: first.adding(days: 7 * middle), of: open)
            simulated += open.count
            let count = hits.filter { $0 }.count
            if Double(settled + count) >= needed {
                top = middle
                open = zip(open, hits).filter { $1 }.map { $0.0 }
            } else {
                below = middle
                settled += count
                open = zip(open, hits).filter { !$1 }.map { $0.0 }
            }
        }
        return (first.adding(days: 7 * top), simulated)
    }
}
