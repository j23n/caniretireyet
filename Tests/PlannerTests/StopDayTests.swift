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

    /// The plan of ``EarliestMondayTests/theDayWorkedOutByHand()``, whose
    /// 20,000 a year hold 2,000 for eating out. Without it 16 years cost
    /// 288,000, the pay has to bring 187,900: three years and 277 days
    /// (276.7) of 2029, which end on Thursday 4 October.
    @Test func aGroupsTimeWorkedOutByHand() async throws {
        let library = Sample.library(birth: "1976-05-20", on: "2025-12-31",
                                     [SampleAccount(id: "broker", balance: 100_100)])
        var plan = Sample.plan(retire: .earliest, endAge: 65, working: "20000", retired: "20000", equityReturn: "0",
                               work: [Sample.work(from: "2026-01-01", net: "50000")], runs: 20)
        plan.spending.lines = [PlanSpendingLine(id: "eating-out", working: 2_000, retired: 2_000)]
        let times = try await Planner.groupTimes(of: plan, library: library, stop: "2030-05-27", options: Self.options)
        #expect(times == [GroupTime(group: "eating-out", without: .monday("2029-10-08"))])
        #expect(times[0].weeks(until: "2030-05-27", from: "2025-12-31") == 33)
    }

    /// A group's lines all go, those with dates too, and only what they
    /// held in the totals.
    @Test func aGroupIsTakenOutWithAllItsLines() {
        var spending = PlanSpending(working: 30_000, retired: 24_000, lines: [
            PlanSpendingLine(id: "home", working: 9_000, retired: 6_000),
            PlanSpendingLine(id: "mortgage", group: "home", working: 12_000, retired: 12_000, until: "2040-06-30"),
            PlanSpendingLine(id: "travel", working: 3_000, retired: 4_000),
        ])
        #expect(spending.groups == ["home", "travel"])
        spending.removeGroup("home")
        #expect(spending.lines.map(\.id) == ["travel"])
        #expect(spending.working == 21_000 && spending.retired == 18_000)
    }

    @Test func everyGroupOfTheExampleLibraryIsWorkedFor() async throws {
        let library = try Fixtures.exampleLibrary()
        let plan = try #require(library.plans["base"])
        let options = PlannerOptions()
        guard case .monday(let stop) = try await Planner.stopDay(of: plan, library: library, options: options) else {
            Issue.record("no day")
            return
        }
        let times = try await Planner.groupTimes(of: plan, library: library, stop: stop, options: options)
        #expect(times.map(\.group) == plan.spending.groups)
        for time in times {
            #expect(try #require(time.weeks(until: stop, from: "2026-09-30")) > 0, "\(time)")
        }
    }
}
