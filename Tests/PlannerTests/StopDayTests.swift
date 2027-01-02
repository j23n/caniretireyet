import Foundation
import Model
@testable import Planner
import Testing
import TestSupport

/// One plan's day compared with another's (PLANNER.md, "Comparing plans").
struct StopDayTests {
    static let options = {
        var options = EarliestMondayTests.options
        options.mondayRuns = 500
        return options
    }()

    @Test func theDayIsTheOneARunFindsFromAnywhere() async throws {
        let plan = EarliestMondayTests.plan(), library = EarliestMondayTests.library
        let monday = try #require(try await Sample.run(plan, library, options: Self.options).answer.earliestMonday)
        let starts: [CalendarDate?] = [nil, monday, monday.adding(days: -7), monday.adding(days: 3), "2026-01-01",
                                       "2045-01-01", "2090-01-01"]
        for near in starts {
            let day = try await Planner.stopDay(of: plan, library: library, near: near, options: Self.options)
            #expect(day == .monday(monday), "\(near?.description ?? "nowhere")")
        }
    }

    @Test func todayAndNever() async throws {
        let library = EarliestMondayTests.library
        for near: CalendarDate? in [nil, "2030-01-07"] {
            let now = try await Planner.stopDay(of: EarliestMondayTests.plan(retired: "5000"), library: library,
                                                near: near, options: Self.options)
            #expect(now == .now)
            let never = try await Planner.stopDay(of: EarliestMondayTests.plan(retired: "90000", net: "21000"),
                                                  library: library, near: near, options: Self.options)
            #expect(never == .never)
        }
        await #expect(throws: PlannerError.self) {
            _ = try await Planner.stopDay(of: EarliestMondayTests.plan(net: "-1"), library: library)
        }
    }
}
