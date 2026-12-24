import Foundation
import Model

extension Engine {
    /// How many runs the search for the Monday uses, whatever the plan asks
    /// for: the schema's most. The week a plan's date falls in moves by half
    /// as much between random seeds as with 2,000 runs.
    static let mondayRuns = 10_000

    /// The first Monday on which stopping work reaches the plan's confidence
    /// level (PLANNER.md, "The earliest Monday"), searched around the
    /// birthday at `earliestAge`, the age the scan found. `nil` when no
    /// Monday up to the birthday at `maxAge` does.
    ///
    /// The scan's runs and this engine's can disagree about a birthday, so
    /// the year searched moves until its first Monday misses the level and
    /// its last one reaches it. Halving then finds the week.
    ///
    /// `progress` counts the Mondays tried.
    func earliestMonday(near earliestAge: Int, maxAge: Int, progress: ProgressReporter? = nil) async throws
        -> CalendarDate? {
        var trials = DayTrials(engine: self, progress: progress)
        var age = min(earliestAge, maxAge)
        var high = monday(at: age)
        var moved = false
        while try await !trials.reaches(high) {
            guard age < maxAge else { return nil }
            age += 1
            high = monday(at: age)
            moved = true
        }
        var low = monday(at: age - 1)
        while !moved, low < high, try await trials.reaches(low) {
            high = low
            age -= 1
            low = monday(at: age - 1)
        }
        return low < high ? try await trials.firstMonday(after: low, through: high) : high
    }

    /// Which runs last with `schedule`, simulating only those the schedules
    /// `tried` don't settle: a run that lasts with one lasts with any that
    /// is never worse, and one that fails with it fails with any it's never
    /// worse than (``AgeSchedule/isNeverWorse(than:spending:)``). Flexible
    /// spending settles nothing, since it measures from the first year of
    /// retirement.
    func successes(schedule: AgeSchedule, after tried: [(schedule: AgeSchedule, lasts: [Bool])]) async throws
        -> [Bool] {
        let spending = model.spending.retired
        var settled = [Bool?](repeating: nil, count: scenarios.runs)
        if model.spending.flexible == nil {
            for other in tried {
                let isBetter = schedule.isNeverWorse(than: other.schedule, spending: spending)
                let isWorse = other.schedule.isNeverWorse(than: schedule, spending: spending)
                for (run, lasts) in other.lasts.enumerated() where lasts ? isBetter : isWorse {
                    settled[run] = lasts
                }
            }
        }
        let open = settled.indices.filter { settled[$0] == nil }
        for (run, lasts) in zip(open, try await successes(schedule: schedule, runs: open, spending: spending)) {
            settled[run] = lasts
        }
        return settled.map { $0 ?? false }
    }
}
