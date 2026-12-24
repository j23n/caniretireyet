import Foundation
import Model

/// How sure stopping on a day is (PLANNER.md, "How sure a day is").
public struct StopChance: Hashable, Sendable {
    /// The day it's for: the one asked about, or the last one tried when no
    /// day reaches the plan's level.
    public var day: CalendarDate
    /// The share of futures the plan works in.
    public var chance: Double
    /// The median age the money runs out at in the others; `nil` when there are none.
    public var runsOutAt: Int?

    public init(day: CalendarDate, chance: Double, runsOutAt: Int?) {
        self.day = day
        self.chance = chance
        self.runsOutAt = runsOutAt
    }

    /// The futures it works in of 100, rounded down, so it never says more than was found.
    public var worksOf100: Int { min(100, max(0, Int((chance * 100 + 1e-9).rounded(.down)))) }
}

extension StopDay {
    /// The day in an answer, `nil` for one recorded before answers had days
    /// that has an age.
    public init?(_ answer: RetirementAnswer) {
        if answer.canRetireNow {
            self = .now
        } else if let monday = answer.earliestMonday {
            self = .monday(monday)
        } else if answer.earliestAge == nil {
            self = .never
        } else {
            return nil
        }
    }
}

extension Planner {
    /// How sure stopping on `stop` is with `plan`, whatever day or age the
    /// plan itself has, with the 10,000 futures of
    /// ``stopDay(of:library:near:options:)``. For `.never` it's the last day tried.
    public static func chance(ofStopping stop: StopDay, plan: PlanDocument, library: Library,
                              options: PlannerOptions = PlannerOptions()) async throws -> StopChance {
        try await withTaskExecutorPreference(PlannerExecutor.shared) {
            let model = try model(of: plan, library: library, options: options)
            let engine = try await Engine.make(model: model, ages: [], maxAge: model.currentAge,
                                               runs: options.mondayRuns)
            let day = switch stop {
            case .now: model.startDate
            case .monday(let date): date
            case .never: engine.monday(at: maxAge(of: model, options: options))
            }
            let failures = try await engine.failures(schedule: AgeSchedule(model: model, retiring: day))
            let ages = failures.compactMap { $0?.age }.sorted()
            return StopChance(day: day, chance: 1 - Double(ages.count) / Double(failures.count),
                              runsOutAt: ages.isEmpty ? nil : ages[(ages.count - 1) / 2])
        }
    }
}
