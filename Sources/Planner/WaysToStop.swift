import Foundation
import Model

/// What it takes to stop on a day you pick (PLANNER.md, "Picking a day").
/// Each amount is enough on its own, in today's money, and none of them
/// changes the others.
public struct WaysToStop: Hashable, Sendable {
    /// The day you stop.
    public var day: CalendarDate
    /// The share of futures that work when nothing else changes.
    public var chance: Double
    /// Whether that reaches the plan's confidence level.
    public var works: Bool
    /// When it works: how much more a month you could spend, from today for
    /// good. `nil` when even a hundred times as much works.
    public var spendMore: Decimal?
    /// When it doesn't: how much less a month to spend, from today for good.
    /// `nil` when even spending nothing isn't enough. What the plan spends
    /// for a time only, its lines with dates, isn't cut.
    public var spendLess: Decimal?
    /// When it doesn't: how much more take-home pay a month to bring in
    /// until then. `nil` without work to come before that day, or when no
    /// pay is enough.
    public var earnMore: Decimal?
    /// When it doesn't: how much more to have today, once.
    public var moreToday: Decimal?

    public init(day: CalendarDate, chance: Double, works: Bool, spendMore: Decimal? = nil,
                spendLess: Decimal? = nil, earnMore: Decimal? = nil, moreToday: Decimal? = nil) {
        self.day = day
        self.chance = chance
        self.works = works
        self.spendMore = spendMore
        self.spendLess = spendLess
        self.earnMore = earnMore
        self.moreToday = moreToday
    }
}

extension PlanSpending {
    /// Spends `amount` a year more while working and in retirement, or less
    /// below zero. Neither total goes below zero.
    public mutating func add(_ amount: Decimal) {
        for stage in Stage.allCases { self[stage] = max(0, self[stage] + amount) }
    }
}

extension Planner {
    /// The first Monday on or after your birthday at `age`, the day picking
    /// an age stands for: never before the first Monday after `start`.
    public static func monday(atAge age: Int, birthDate: CalendarDate, start: CalendarDate) -> CalendarDate {
        max(start.adding(days: 7).mondayOnOrBefore, birthDate.adding(years: age).adding(days: 6).mondayOnOrBefore)
    }

    /// What it takes to stop on `day` with `plan`, whatever day or age the
    /// plan itself has. It uses the same 10,000 futures as
    /// ``stopDay(of:library:near:options:)``, so a plan with one of the
    /// changes can stop on `day`.
    public static func waysToStop(on day: CalendarDate, plan: PlanDocument, library: Library,
                                  options: PlannerOptions = PlannerOptions()) async throws -> WaysToStop {
        try await withTaskExecutorPreference(PlannerExecutor.shared) {
            let model = try model(of: plan, library: library, options: options)
            let engine = try await Engine.make(model: model, ages: [], maxAge: model.currentAge,
                                               runs: options.mondayRuns)
            let search = WaysSearch(day: day, plan: plan, library: library, options: options, engine: engine)
            return try await search.ways()
        }
    }
}

/// The searches behind ``WaysToStop``. Each amount is a whole number of steps.
private struct WaysSearch {
    let day: CalendarDate
    let plan: PlanDocument
    let library: Library
    let options: PlannerOptions
    /// The plan as it is.
    let engine: Engine

    /// The plan's highest spending a year.
    private var spending: Double { max(plan.spending.working, plan.spending.retired).doubleValue }

    /// The steps of amounts a month: 10, 100 from a spending of 100,000 a
    /// month on, and so on, for currencies with small units.
    private var step: Decimal {
        var step = 10
        while spending / 12 >= Double(step) * 10_000 { step *= 10 }
        return Decimal(step)
    }

    /// The most to try once: a hundred years of spending.
    private var most: Double { max(spending, step.doubleValue * 12) * 100 }

    func ways() async throws -> WaysToStop {
        let now = try await lasts(engine, Array(0..<engine.scenarios.runs))
        var ways = WaysToStop(day: day, chance: share(now), works: reaches(now))
        let monthly = step.doubleValue
        if ways.works {
            let misses = try await change(from: now, through: Int(most / 12 / monthly), guess: 8) {
                try await lasts(engine(for: spending(more: step * Decimal($0))), $1)
            }
            ways.spendMore = misses.map { step * Decimal($0 - 1) }
            return ways
        }
        ways.spendLess = try await change(from: now, through: Int((spending / 12 / monthly).rounded(.up)), guess: 16) {
            try await lasts(engine(for: spending(more: -step * Decimal($0))), $1)
        }.map { step * Decimal($0) }
        if earning(more: step) != plan {
            let months = max(1, Double(engine.model.startDate.days(to: day)) / 30.44)
            ways.earnMore = try await change(from: now, through: Int((most / months / monthly).rounded(.up)),
                                             guess: 64) {
                try await lasts(engine(for: earning(more: step * Decimal($0))), $1)
            }.map { step * Decimal($0) }
        }
        let once = step * 100
        ways.moreToday = try await change(from: now, through: Int((most / once.doubleValue).rounded(.up)), guess: 64) {
            try await lasts(engine, $1, start: engine.startPortfolio(extra: (once * Decimal($0)).doubleValue))
        }.map { once * Decimal($0) }
        return ways
    }

    private func spending(more: Decimal) -> PlanDocument {
        var changed = plan
        changed.spending.add(more * 12)
        return changed
    }

    /// The plan with more pay in each work phase, or as it is when none of
    /// them has any days left before the day.
    private func earning(more: Decimal) -> PlanDocument {
        let start = engine.model.startDate
        guard day > start, plan.work.contains(where: { $0.from < day && $0.isGoing(on: start) }) else { return plan }
        return PlanWhatIf(takeHomeChange: more).applied(to: plan, start: start)
    }

    /// Spending and pay change nothing about the markets.
    private func engine(for changed: PlanDocument) throws -> Engine {
        Engine(model: try Planner.model(of: changed, library: library, options: options), scenarios: engine.scenarios)
    }

    /// Which of `runs` last when you stop on the day.
    private func lasts(_ engine: Engine, _ runs: [Int], start: Portfolio? = nil) async throws -> [Bool] {
        try await engine.successes(schedule: AgeSchedule(model: engine.model, retiring: day), runs: runs,
                                   spending: engine.model.spending.retired, start: start)
    }

    private func share(_ lasts: [Bool]) -> Double { Double(lasts.count { $0 }) / Double(lasts.count) }

    private func reaches(_ lasts: [Bool]) -> Bool { share(lasts) >= engine.model.confidence }

    /// The smallest number of steps, through `limit`, that changes whether
    /// the plan reaches its confidence level: out from `guess` in steps that
    /// grow, then by halving. `now` says which runs last without any, and
    /// `lasts` which of the given ones do with a number of steps. `nil` when
    /// `limit` changes nothing.
    ///
    /// Steps either only help or only hurt, so a run that lasts with some of
    /// them lasts with any that help more. Only the runs the numbers tried
    /// leave open are simulated. With flexible spending, that's all of them:
    /// a cut early on can be what saves a run.
    private func change(from now: [Bool], through limit: Int, guess: Int,
                        lasts: (Int, [Int]) async throws -> [Bool]) async throws -> Int? {
        let works = reaches(now)
        let settles = engine.model.spending.flexible == nil
        // The runs settled, for every number still to try.
        var settled: [Bool?] = now.map { settles && $0 != works ? $0 : nil }
        func changes(_ steps: Int) async throws -> Bool {
            let open = settled.indices.filter { settled[$0] == nil }
            let found = try await lasts(steps, open)
            var all = settled.map { $0 ?? false }
            for (run, lasts) in zip(open, found) { all[run] = lasts }
            let changes = reaches(all) != works
            // More steps come after a number that changes nothing, fewer after one that does.
            if settles {
                for (run, lasts) in zip(open, found) where lasts == (changes == works) { settled[run] = lasts }
            }
            return changes
        }
        guard limit > 0 else { return nil }
        var low = 0
        var high = min(limit, guess)
        while try await !changes(high) {
            guard high < limit else { return nil }
            low = high
            high = min(limit, high * 2)
        }
        while high - low > 1 {
            let middle = (low + high) / 2
            if try await changes(middle) { high = middle } else { low = middle }
        }
        return high
    }
}
