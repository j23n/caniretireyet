import Foundation
import Model
import Planner
import Testing
import TestSupport
import Tracker

/// Giving pay a job on the US example library (PROGRESS.md, "Giving pay a job").
struct PayPlanExampleTests {
    private static let library = try? Fixtures.usExampleLibrary()
    private static let november: YearMonth = "2026-11"

    private static func plan(_ jobs: PayJobs, _ library: Library) throws -> PayPlan {
        let valuator = Valuator(library: library)
        let months = valuator.budgetMonths([november], in: library)
        let document = try #require(library.plans["base"])
        let budget = try #require(document.monthBudget(for: november, accounts: [], birthDate: "1988-04-12"))
        let usual = PayPlan.usualMoves(valuator.budgetMonths(["2026-09", "2026-10", "2026-11"], in: library))
        return try #require(PayPlan(jobs, months: months, budgets: [november: budget], budget: budget, usual: usual,
                                    events: ["New car"],
                                    balance: valuator.budgetBalance(of: months[0], in: library, on: "2026-12-05"),
                                    settings: library.settings))
    }

    private static func started(_ library: Library) throws -> PayJobs {
        let valuator = Valuator(library: library)
        let month = valuator.budgetMonth(november, in: library)
        let document = try #require(library.plans["base"])
        let budget = try #require(document.monthBudget(for: november, accounts: [], birthDate: "1988-04-12"))
        return PayJobs(since: november, start: PayPlan.start(in: month, budget: budget, saved: ["travel": 1_250]))
    }

    @Test func itStartsWithWhatNovemberLeft() throws {
        let library = try #require(Self.library)
        let plan = try Self.plan(Self.started(library), library)
        #expect(plan.balance == BudgetBalance(accounts: ["checking"], amount: d("13852.15"), asOf: "2026-11-30"))
        #expect(plan.pay == 6_100)
        #expect(plan.withoutJob == 6_100)
        #expect(plan.leftToSpend == d("271.78"))
        #expect(plan.left(.group("travel")) == 1_250)
        #expect(plan.cushion == plan.balance.amount - 6_100 - 1_250 - plan.leftToSpend)
        // The transfers of November went out already.
        #expect(plan.left(.account("brokerage")) == 0)
    }

    @Test func theProposalPutsEachBackToItsBudget() throws {
        let library = try #require(Self.library)
        var jobs = try Self.started(library)
        let plan = try Self.plan(jobs, library)
        let proposal = plan.proposal()
        #expect(proposal[.group("home")] == 2_300)
        #expect(proposal[.group("travel")] == 300)
        #expect(proposal[.account("brokerage")] == 1_000)
        #expect(proposal[.account("savings")] == 400)
        #expect((plan.toGive - proposal.total).rounded(scale: 0) == 638)
        #expect(plan.beyondBudget(proposal) == 0)
        jobs[Self.november] = proposal
        let given = try Self.plan(jobs, library)
        #expect(given.spending.allSatisfy { $0.left == $0.monthly })
        #expect(given.withoutJob.rounded(scale: 0) == 638)
        #expect(given.cushion == plan.cushion)
        // Opened again, it says what was given.
        #expect(given.proposal()[.group("home")] == 2_300)
    }
}
