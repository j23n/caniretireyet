import Foundation
import Model

/// When you could stop without spending anything on one group of
/// categories (PLANNER.md, "What a group costs in working time").
public struct GroupTime: Hashable, Sendable, Codable {
    public var group: CategoryID
    /// When you could stop without it.
    public var without: StopDay

    public init(group: CategoryID, without: StopDay) {
        self.group = group
        self.without = without
    }

    /// How many weeks longer you work to pay for the group, when you could
    /// stop on `day` with it. `start` is the day the plan starts from.
    public func weeks(until day: CalendarDate, from start: CalendarDate) -> Int? {
        switch without {
        case .now: start.days(to: day) / 7
        case .monday(let monday): monday.days(to: day) / 7
        case .never: nil
        }
    }
}

extension PlanSpending {
    /// The groups its lines are for, in the lines' order.
    public var groups: [CategoryID] {
        lines.reduce(into: []) { groups, line in
            if !groups.contains(line.effectiveGroup) { groups.append(line.effectiveGroup) }
        }
    }

    /// Removes every line of `group`, and its amounts from the totals.
    public mutating func removeGroup(_ group: CategoryID) {
        for line in lines where line.effectiveGroup == group { removeLine(line.id) }
    }
}

extension Planner {
    /// How much longer you work to pay for each group of spending in
    /// `plan`'s lines: when you could stop without it. `stop` is the day you
    /// could stop with all of them (``PlanAnswer/earliestMonday``).
    ///
    /// Each group is taken out on its own, so the times don't add up to
    /// anything. `found` is told each one as soon as it's known, on the
    /// planner's threads.
    public static func groupTimes(of plan: PlanDocument, library: Library, stop: CalendarDate,
                                  options: PlannerOptions = PlannerOptions(),
                                  found: (@Sendable (GroupTime) -> Void)? = nil) async throws -> [GroupTime] {
        try await withTaskExecutorPreference(PlannerExecutor.shared) {
            let model = try model(of: plan, library: library, options: options)
            guard !plan.spending.lines.isEmpty else { return [] }
            let engine = try await Engine.make(model: model, ages: [], maxAge: model.currentAge,
                                               runs: options.mondayRuns)
            var times: [GroupTime] = []
            for group in plan.spending.groups {
                try Task.checkCancellation()
                var changed = plan
                changed.spending.removeGroup(group)
                // Spending changes nothing about the markets.
                let without = Engine(model: try Self.model(of: changed, library: library, options: options),
                                     scenarios: engine.scenarios)
                let time = GroupTime(group: group, without: try await without.stopDay(
                    near: stop, maxAge: maxAge(of: model, options: options)))
                found?(time)
                times.append(time)
            }
            return times
        }
    }
}
