import Foundation
import Model

/// A plan ready to simulate: the model, the shared random futures, and the
/// schedule of each retirement age prepared so far.
struct Engine: Sendable {
    let model: PlanModel
    let scenarios: MarketScenarios
    private(set) var schedules: [Int: AgeSchedule] = [:]

    /// The scenarios and the schedules of `ages` (and `maxAge`), with `runs`
    /// runs (by default the plan's).
    static func make(model: PlanModel, ages: [Int], maxAge: Int, runs: Int? = nil) async throws -> Engine {
        let scenarios = MarketScenarios(model: model.returns, fractions: model.frames.map(\.fraction),
                                        firstYear: model.firstYear, runs: runs ?? model.runs,
                                        seed: model.seed, events: model.uncertainEvents)
        var engine = Engine(model: model, scenarios: scenarios)
        try await engine.prepare(ages: Array(Set(ages + [maxAge])).sorted())
        return engine
    }

    /// Builds the schedules of the ages that don't have one yet.
    mutating func prepare(ages: [Int]) async throws {
        let missing = ages.filter { schedules[$0] == nil }
        guard !missing.isEmpty else { return }
        let model = model
        let built = try await parallelMap(missing) { age in AgeSchedule(model: model, age: age) }
        for schedule in built { schedules[schedule.retirementAge] = schedule }
    }

    // MARK: - Evaluating ages

    /// The share of runs that succeed at each age. `progress` counts the
    /// runs simulated.
    func successRates(ages: [Int], spending: Double, progress: ProgressReporter? = nil) async throws
        -> [Int: Double] {
        let engine = self
        let rates = try await parallelMap(ages) { age -> Double in
            var simulator = engine.simulator(age: age)
            var successes = 0
            for run in 0..<engine.scenarios.runs {
                if run > 0, run % Self.runsPerChunk == 0 {
                    progress?.advance(Self.runsPerChunk)
                    try await Self.pause()
                }
                if simulator.run(run, spending: spending).failure == nil { successes += 1 }
            }
            progress?.advance(Self.lastChunk(of: engine.scenarios.runs))
            return Double(successes) / Double(engine.scenarios.runs)
        }
        return Dictionary(uniqueKeysWithValues: zip(ages, rates))
    }

    /// Whether `age` (prepared) reaches the confidence level, its runs split
    /// across workers: what the scan works out, for one age. `progress`
    /// counts it as one step.
    func reaches(_ age: Int, progress: ProgressReporter? = nil) async throws -> Bool {
        let settled = try await successes(age: age, runs: Array(0..<scenarios.runs), spending: model.spending.retired)
        progress?.advance()
        return Double(settled.filter { $0 }.count) / Double(scenarios.runs) >= model.confidence
    }

    /// Whether each of `runs` succeeds at `age` (prepared) with `spending` a
    /// year, from `start` (by default the plan's own starting portfolio):
    /// the runs split across workers, which pause every ``runsPerChunk``.
    func successes(age: Int, runs: [Int], spending: Double, start: Portfolio? = nil) async throws -> [Bool] {
        try await successes(schedule: schedule(age), runs: runs, spending: spending, start: start)
    }

    /// ``successes(age:runs:spending:start:)`` with any schedule.
    func successes(schedule: AgeSchedule, runs: [Int], spending: Double, start: Portfolio? = nil) async throws
        -> [Bool] {
        let engine = self
        let chunks = Self.chunks(runs.count).map { Array(runs[$0]) }
        let settled = try await parallelMap(chunks) { chunk -> [Bool] in
            var simulator = PathSimulator(model: engine.model, schedule: schedule, scenarios: engine.scenarios,
                                          start: start ?? engine.model.portfolio)
            var succeeded: [Bool] = []
            succeeded.reserveCapacity(chunk.count)
            for (offset, run) in chunk.enumerated() {
                if offset > 0, offset % Self.runsPerChunk == 0 { try await Self.pause() }
                succeeded.append(simulator.run(run, spending: spending).failure == nil)
            }
            return succeeded
        }
        return Array(settled.joined())
    }

    /// Where each run fails with `schedule`, `nil` where it lasts, with the
    /// plan's spending: the runs split across workers.
    func failures(schedule: AgeSchedule) async throws -> [RunFailure?] {
        let engine = self
        let parts = try await parallelMap(Self.chunks(scenarios.runs)) { range -> [RunFailure?] in
            var simulator = PathSimulator(model: engine.model, schedule: schedule, scenarios: engine.scenarios,
                                          start: engine.model.portfolio)
            var failures: [RunFailure?] = []
            failures.reserveCapacity(range.count)
            for run in range {
                if run > range.lowerBound, (run - range.lowerBound) % Self.runsPerChunk == 0 { try await Self.pause() }
                failures.append(simulator.run(run, spending: engine.model.spending.retired).failure)
            }
            return failures
        }
        return Array(parts.joined())
    }

    /// Every run at one age, with year-end values (and, with flexible
    /// spending, the spending paid each year, run by run like the values;
    /// empty without it): split across workers. `progress` counts the runs
    /// simulated.
    func evaluateInDetail(age: Int, spending: Double, progress: ProgressReporter? = nil) async throws
        -> (outcomes: [RunOutcome], values: [Double], spending: [Double]) {
        let runs = scenarios.runs
        let years = model.frames.count
        let engine = self
        let chunks = Self.chunks(runs)
        let recordsSpending = model.spending.flexible != nil
        let parts = try await parallelMap(chunks) { range -> ([RunOutcome], [Double], [Double]) in
            var simulator = engine.simulator(age: age)
            var outcomes: [RunOutcome] = []
            var values: [Double] = []
            var paid: [Double] = []
            outcomes.reserveCapacity(range.count)
            values.reserveCapacity(range.count * years)
            if recordsSpending { paid.reserveCapacity(range.count * years) }
            for run in range {
                if run > range.lowerBound, (run - range.lowerBound) % Self.runsPerChunk == 0 {
                    progress?.advance(Self.runsPerChunk)
                    try await Self.pause()
                }
                outcomes.append(simulator.run(run, spending: spending, recordValues: true))
                values += simulator.yearValues
                if recordsSpending { paid += simulator.yearSpending }
            }
            progress?.advance(Self.lastChunk(of: range.count))
            return (outcomes, values, paid)
        }
        return (parts.flatMap(\.0), parts.flatMap(\.1), parts.flatMap(\.2))
    }

    /// The schedule of retiring at `age`: the one prepared, else built now.
    func schedule(_ age: Int) -> AgeSchedule {
        schedules[age] ?? AgeSchedule(model: model, age: age)
    }

    /// A simulator for one age's schedule, starting from `start` (by
    /// default the plan's own starting portfolio).
    func simulator(age: Int, start: Portfolio? = nil) -> PathSimulator {
        PathSimulator(model: model, schedule: schedule(age), scenarios: scenarios, start: start ?? model.portfolio)
    }

    // MARK: - Sustainable spending

    /// The highest yearly retirement spending that still reaches the
    /// confidence level at `age`, by bisection. Each run's success is
    /// monotone in spending, so runs already settled at a lower or higher
    /// level aren't simulated again. `progress` counts the levels tried
    /// (steps), against an estimate that grows when the search needs more.
    func sustainableSpending(age: Int, progress: ProgressReporter? = nil) async throws -> SustainableSpending? {
        let runs = scenarios.runs
        let confidence = model.confidence
        var succeedsUpTo = [Double](repeating: -.infinity, count: runs)
        var failsFrom = [Double](repeating: .infinity, count: runs)
        // Levels tried so far, for `progress`: each is a step.
        var steps = 0

        func success(at level: Double) async throws -> Double {
            let open = (0..<runs).filter { succeedsUpTo[$0] < level && level < failsFrom[$0] }
            let settled = try await successes(age: age, runs: open, spending: level)
            for (run, succeeded) in zip(open, settled) {
                if succeeded { succeedsUpTo[run] = level } else { failsFrom[run] = level }
            }
            steps += 1
            progress?.advance()
            return Double((0..<runs).filter { succeedsUpTo[$0] >= level }.count) / Double(runs)
        }

        var high = max(1000, model.spending.retired * 1.5)
        // Zero, the first upper bound, the bisection and the final check.
        progress?.begin(.sustainableSpending, total: 3 + Self.bisectionSteps(low: 0, high: high))
        guard try await success(at: 0) >= confidence else { return nil }
        var low = 0.0
        while try await success(at: high) >= confidence {
            low = high
            high *= 2
            if high > 1e8 { break }
            progress?.extend(to: steps + 2 + Self.bisectionSteps(low: low, high: high))
        }
        progress?.extend(to: steps + 1 + Self.bisectionSteps(low: low, high: high))
        for _ in 0..<60 where high - low > max(10, low * 0.0005) {
            let mid = (low + high) / 2
            if try await success(at: mid) >= confidence { low = mid } else { high = mid }
        }
        let perYear = (low / 10).rounded(.down) * 10
        return SustainableSpending(age: age, perYear: perYear, success: try await success(at: perYear))
    }

    // MARK: Assets needed to retire today

    /// The plan assets at the start that make retiring at `age` reach the
    /// confidence level (PLANNER.md, "Assets needed to retire today").
    ///
    /// It adds extra money X to the taxable money you can draw now, bucket
    /// 0, not to pre-tax accounts (``startPortfolio(extra:)``: split by the
    /// target mix in force at today's age, with no unrealised gain), or takes
    /// money out of bucket 0 and the pre-tax buckets open now in proportion
    /// (X < 0, never below zero). It searches the plan assets S + X as a
    /// multiple of today's S: from 1 it doubles (or halves) until the
    /// confidence level is crossed, between ``AssetsNeeded/maximumScale``
    /// and the larger of 1 / ``AssetsNeeded/maximumScale`` and what's locked
    /// away, then bisects on a log scale until the bracket is narrower than
    /// ``AssetsNeeded/tolerance``. Every amount uses the same random draws,
    /// and a run is taken to succeed with every amount above one it
    /// succeeded with (more money to draw doesn't make it fail), so runs
    /// already settled aren't simulated again and the success rate never
    /// falls as the amount rises. At X = 0 the runs are the scan's own, so
    /// the result reaches 100% (`readiness` ≥ 1) exactly when retiring today
    /// does. `progress` counts the amounts tried (steps).
    ///
    /// - Parameters:
    ///   - startAssets: today's plan assets (``PlanStart/planAssets``), S.
    ///   - successToday: the scan's chance of success at `age`, used when
    ///     there are no plan assets.
    func assetsNeeded(age: Int, startAssets: Double, successToday: Double,
                      progress: ProgressReporter? = nil) async throws -> AssetsNeeded {
        let runs = scenarios.runs
        let confidence = model.confidence
        let spending = model.spending.retired
        let maximum = AssetsNeeded.maximumScale
        guard startAssets > 0, model.portfolio.totalValue > 1e-6 else {
            let enough = successToday >= confidence
            return AssetsNeeded(age: age, outcome: .noPlanAssets, amount: enough ? 0 : nil,
                                success: enough ? successToday : nil, readiness: enough ? nil : 0)
        }
        // What can be taken out: the accessible money, down to 1 / maximum of today's plan assets.
        let accessible = model.portfolio.accessibleValue
        let lowest = max(startAssets / maximum, startAssets - accessible)
        let floor = min(1, lowest / startAssets)
        let fewest = min(0, lowest - startAssets)
        // The extra money at a multiple of today's plan assets.
        func extra(at scale: Double) -> Double {
            scale <= floor ? fewest : scale == 1 ? 0 : (scale - 1) * startAssets
        }

        // Per run, the smallest multiple it succeeded at and the largest it failed at.
        var succeedsFrom = [Double](repeating: .infinity, count: runs)
        var failsUpTo = [Double](repeating: -.infinity, count: runs)
        var steps = 0

        func success(at scale: Double) async throws -> Double {
            let open = (0..<runs).filter { failsUpTo[$0] < scale && scale < succeedsFrom[$0] }
            let settled = try await successes(age: age, runs: open, spending: spending,
                                              start: startPortfolio(extra: extra(at: scale)))
            for (run, succeeded) in zip(open, settled) {
                if succeeded { succeedsFrom[run] = scale } else { failsUpTo[run] = scale }
            }
            steps += 1
            progress?.advance()
            return rate(at: scale)
        }

        func rate(at scale: Double) -> Double {
            Double((0..<runs).filter { succeedsFrom[$0] <= scale }.count) / Double(runs)
        }

        // Today's assets, a step out, the bisection over a doubling.
        progress?.begin(.assetsNeeded, total: 2 + Self.logBisectionSteps(low: 1, high: 2))
        var low = 1.0
        var high = 1.0
        if try await success(at: 1) >= confidence {
            while true {
                guard high > floor else {
                    return AssetsNeeded(age: age, outcome: .atMost, scale: floor, amount: startAssets + fewest,
                                        success: rate(at: floor), readiness: 1 / floor, extra: fewest,
                                        accessible: accessible)
                }
                low = max(floor, high / 2)
                guard try await success(at: low) >= confidence else { break }
                high = low
                progress?.extend(to: steps + 1 + Self.logBisectionSteps(low: max(floor, high / 2), high: high))
            }
        } else {
            high = 2
            while try await success(at: high) < confidence {
                low = high
                if high >= maximum {
                    return AssetsNeeded(age: age, outcome: .moreThanMaximum, scale: maximum,
                                        extra: extra(at: maximum), accessible: accessible)
                }
                high = min(maximum, high * 2)
                progress?.extend(to: steps + 1 + Self.logBisectionSteps(low: low, high: high))
            }
        }
        progress?.extend(to: steps + Self.logBisectionSteps(low: low, high: high))
        while high / low > 1 + AssetsNeeded.tolerance {
            let middle = (low * high).squareRoot()
            if try await success(at: middle) >= confidence { high = middle } else { low = middle }
        }
        let needed = extra(at: high)
        return AssetsNeeded(age: age, outcome: .found, scale: high, amount: startAssets + needed,
                            success: rate(at: high), readiness: startAssets / (startAssets + needed), extra: needed,
                            accessible: accessible)
    }

    /// The starting portfolio with `extra` more money you can draw (less,
    /// when negative), as the search for the assets needed tries it
    /// (``Portfolio/withExtra(_:mix:)``): new money is invested at the target
    /// mix in force in the first year of retiring today, so a `retirement`
    /// step of the plan's target mix applies.
    func startPortfolio(extra: Double) -> Portfolio {
        model.portfolio.withExtra(extra, mix: schedule(model.currentAge).accessibleMix[0])
    }

    /// How many halvings of the log of `high / low` the search for the
    /// assets needed takes to get within ``AssetsNeeded/tolerance``.
    static func logBisectionSteps(low: Double, high: Double) -> Int {
        var steps = 0
        var ratio = high / low
        while steps < 60, ratio > 1 + AssetsNeeded.tolerance {
            ratio = ratio.squareRoot()
            steps += 1
        }
        return steps
    }

    /// At most how many halvings the bisection between `low` and `high`
    /// takes: its tolerance only grows as `low` does.
    static func bisectionSteps(low: Double, high: Double) -> Int {
        var steps = 0
        var gap = high - low
        while steps < 60, gap > max(10, low * 0.0005) {
            gap /= 2
            steps += 1
        }
        return steps
    }

    // MARK: - Helpers

    /// How many runs a task simulates between pauses (``pause()``).
    static let runsPerChunk = 64

    /// The runs of a loop of `count` after its last pause: what's left to
    /// count for progress once it ends.
    static func lastChunk(of count: Int) -> Int {
        guard count > 0 else { return 0 }
        return count - (count - 1) / runsPerChunk * runsPerChunk
    }

    /// Between chunks of work: stops if the run was cancelled, and lets the
    /// other jobs waiting for the planner's threads go first.
    static func pause() async throws {
        try Task.checkCancellation()
        await Task.yield()
    }

    /// Splits `count` items into one range per planner thread.
    static func chunks(_ count: Int) -> [Range<Int>] {
        let workers = max(1, min(PlannerExecutor.shared.threadCount, count))
        guard count > 0 else { return [] }
        let size = (count + workers - 1) / workers
        return stride(from: 0, to: count, by: size).map { $0..<min(count, $0 + size) }
    }
}

/// Maps `items` concurrently, keeping their order. Each item is a child
/// task, on the planner's threads when the caller prefers them; an item
/// doesn't start once the task is cancelled.
func parallelMap<Item: Sendable, Result: Sendable>(
    _ items: [Item], _ transform: @escaping @Sendable (Item) async throws -> Result
) async throws -> [Result] {
    try await withThrowingTaskGroup(of: (Int, Result).self) { group in
        for (index, item) in items.enumerated() {
            group.addTask {
                try Task.checkCancellation()
                return (index, try await transform(item))
            }
        }
        var results = [Result?](repeating: nil, count: items.count)
        for try await (index, result) in group { results[index] = result }
        return results.map { $0! }
    }
}
