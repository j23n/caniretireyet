import Foundation
import Model
@testable import Planner
import Testing
import TestSupport

/// What stopping on a picked day takes (PLANNER.md, "Picking a day").
struct WaysToStopTests {
    /// Without growth or tax: 100,000 saved, 20,000 a year spent for the 16
    /// years 2026 to 2041, 320,000 in all, and pay of 50,000 a year.
    static func plan(work: [WorkPhase] = [Sample.work(from: "2026-01-01", net: "50000")]) -> PlanDocument {
        Sample.plan(retire: .earliest, endAge: 65, working: "20000", retired: "20000", equityReturn: "0", work: work,
                    runs: 20)
    }

    static let library = Sample.library(birth: "1976-05-20", on: "2025-12-31",
                                        [SampleAccount(id: "broker", balance: 100_000)])

    /// Stopping after two years of work leaves 120,000 missing: 7,500 a year
    /// less over 16 years, 60,000 a year more over two.
    @Test func amountsWorkedOutByHand() async throws {
        let ways = try await Planner.waysToStop(on: "2028-01-01", plan: Self.plan(), library: Self.library,
                                                options: StopDayTests.options)
        #expect(ways == WaysToStop(day: "2028-01-01", chance: 0, works: false, spendLess: 630, earnMore: 5_000,
                                   moreToday: 120_000))
        // Five years bring 30,000 more than it takes: 1,875 a year, 156.25 a month.
        let later = try await Planner.waysToStop(on: "2031-01-01", plan: Self.plan(), library: Self.library,
                                                 options: StopDayTests.options)
        #expect(later == WaysToStop(day: "2031-01-01", chance: 1, works: true, spendMore: 150))
    }

    @Test func payNeedsWorkBeforeTheDay() async throws {
        let over = Sample.work(from: "2020-01-01", until: .date("2024-12-31"), net: "50000")
        for (day, plan): (CalendarDate, PlanDocument) in [
            ("2025-12-31", Self.plan()),
            ("2028-01-01", Self.plan(work: [])),
            ("2028-01-01", Self.plan(work: [Sample.work(from: "2029-01-01", net: "50000")])),
            ("2028-01-01", Self.plan(work: [over])),
        ] {
            let ways = try await Planner.waysToStop(on: day, plan: plan, library: Self.library,
                                                    options: StopDayTests.options)
            #expect(ways.earnMore == nil && ways.spendLess != nil && ways.moreToday != nil, "\(day) \(plan.work)")
        }
    }

    /// An expense no saving pays for.
    @Test func spendingNothingMayNotBeEnough() async throws {
        var plan = Self.plan()
        plan.events = [PlanEvent(name: "Boat", timing: .year(2028), amount: -900_000)]
        let ways = try await Planner.waysToStop(on: "2028-01-01", plan: plan, library: Self.library,
                                                options: StopDayTests.options)
        #expect(ways.spendLess == nil && ways.moreToday == 1_020_000)
    }

    /// Each amount makes the day work and one step less doesn't, also with
    /// flexible spending, which no future is settled for.
    @Test(arguments: [false, true]) func eachAmountIsTheSmallestThatIsEnough(flexible: Bool) async throws {
        var plan = EarliestMondayTests.plan()
        if flexible { plan.spending.flexible = FlexibleSpending() }
        let library = EarliestMondayTests.library, options = StopDayTests.options
        let day: CalendarDate = "2029-01-01"
        func works(_ plan: PlanDocument) async throws -> Bool {
            try await Planner.waysToStop(on: day, plan: plan, library: library, options: options).works
        }
        let ways = try await Planner.waysToStop(on: day, plan: plan, library: library, options: options)
        #expect(!ways.works)
        let less = try #require(ways.spendLess), more = try #require(ways.earnMore)
        for (amount, enough) in [(less, true), (less - 10, false)] {
            var changed = plan
            changed.spending.add(-amount * 12)
            #expect(try await works(changed) == enough)
            // A plan with the change can stop then.
            guard enough, case .monday(let monday) = try await Planner.stopDay(of: changed, library: library,
                                                                               options: options) else { continue }
            #expect(monday <= day)
        }
        for (amount, enough) in [(more, true), (more - 10, false)] {
            let changed = PlanWhatIf(takeHomeChange: amount).applied(to: plan, start: "2025-12-31")
            #expect(try await works(changed) == enough)
        }
        let later: CalendarDate = "2036-01-07"
        let room = try await Planner.waysToStop(on: later, plan: plan, library: library, options: options)
        let spare = try #require(room.spendMore)
        for (amount, enough) in [(spare, true), (spare + 10, false)] {
            var changed = plan
            changed.spending.add(amount * 12)
            #expect(try await Planner.waysToStop(on: later, plan: changed, library: library, options: options).works
                == enough)
        }
    }

    @Test func anAgeStandsForTheMondayFromItsBirthday() {
        // 20 May 2026 is a Wednesday.
        #expect(Planner.monday(atAge: 50, birthDate: "1976-05-20", start: "2025-12-31") == "2026-05-25")
        #expect(Planner.monday(atAge: 49, birthDate: "1976-05-20", start: "2025-12-31") == "2026-01-05")
        // 20 May 2030 is a Monday.
        #expect(Planner.monday(atAge: 54, birthDate: "1976-05-20", start: "2025-12-31") == "2030-05-20")
    }
}
