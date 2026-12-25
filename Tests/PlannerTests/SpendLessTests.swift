import Foundation
import Model
import Testing
import TestSupport
@testable import Planner

/// The smaller budget Today offers to try (UI.md, "Today").
struct SpendLessTests {
    private func plan(_ lines: [PlanSpendingLine], total: Decimal = 40_000) throws -> PlanDocument {
        let library = try Fixtures.usExampleLibrary()
        var plan = try #require(library.settings.mainPlan.flatMap { library.plans[$0] })
        plan.spending = PlanSpending(working: total, retired: total)
        for line in lines { plan.spending.set(line) }
        return plan
    }

    private func line(_ id: SpendingLineID, _ year: Decimal) -> PlanSpendingLine {
        PlanSpendingLine(id: id, working: year, retired: year)
    }

    @Test func aThirdLessRoundedDown() throws {
        // 150 a month: 50 less.
        let saved = try plan([line("eating-out", 1_800), line("travel", 6_000)])
        let less = try #require(saved.spendLess)
        #expect(less.category == "eating-out" && less.amount == 50)
        #expect(less.with.spending.amount(of: "eating-out", .working) == 1_200)
        // It goes on once you've stopped.
        #expect(less.with.spending.amount(of: "eating-out", .retired) == 1_200)
        #expect(less.with.spending.working == saved.spending.working - 600)
        // Nothing else changes.
        #expect(less.with.spending.amount(of: "travel", .working) == 6_000)
    }

    @Test func aBudgetThatIsntWholeByTheMonthStaysExact() throws {
        let less = try #require(try plan([line("eating-out", 1_250)]).spendLess)
        #expect(less.amount == 20)
        #expect(less.with.spending.amount(of: "eating-out", .working) == 1_010)
    }

    @Test func theNextOneWhenThereIsNoneOrItsTiny() throws {
        #expect(try plan([line("eating-out", 120), line("travel", 6_000)]).spendLess?.category == "travel")
        #expect(try plan([line("home", 12_000)]).spendLess == nil)
        #expect(try plan([]).spendLess == nil)
    }
}
