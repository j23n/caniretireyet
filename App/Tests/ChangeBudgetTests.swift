import Foundation
import Model
import Planner
import Testing
@testable import CanIRetireYet

/// Changing the budget in the new design (UI.md, "Changing the budget").
@MainActor
struct ChangeBudgetTests {
    private let english = Locale(identifier: "en_US")

    @Test func whatABudgetWasOrUsuallyIs() {
        func words(_ amount: Decimal, _ saved: Decimal, _ average: Decimal?) -> String? {
            ChangeBudgetWords.detail(amount, saved: saved, average: average, currency: "USD", locale: english)?
                .text.text
        }
        #expect(words(200, 260, 220) == "was $260")
        #expect(words(520, 520, Decimal(523)) == "$523 on average")
        #expect(words(50, 0, 52) == "$52 on average")
        #expect(words(50, 50, nil) == nil && words(50, 50, 0) == nil)
        let change = ChangeBudgetWords.detail(200, saved: 260, average: nil, currency: "USD", locale: english)
        #expect(change?.isChange == true)
    }

    @Test func whatThereIsToSpend() {
        #expect(ChangeBudgetWords.toSpend(of: 4030, currency: "USD", locale: english).text == "To spend, of $4,030")
        #expect(ChangeBudgetWords.keptLabel(10) == "You keep")
        #expect(ChangeBudgetWords.keptLabel(-10) == "More than comes in")
    }

    @Test func bigThingsAhead() {
        var plan = PlanDocument(id: "plan", name: "Plan", retirement: PlanRetirement(age: .earliest),
                                spending: PlanSpending(working: 30_000, retired: 30_000))
        plan.events = [PlanEvent(name: "Car", timing: .year(2030), amount: -24_000),
                       PlanEvent(name: "Roof", timing: .year(2026), amount: -900, month: 12)]
        let ahead = plan.expensesAhead(in: Library(), birthDate: "1988-03-12", today: "2026-11-30")
        #expect(ahead.map { ChangeBudgetWords.ahead($0, currency: "USD", locale: english).text }
            == ["$900 in 2026", "$24,000 in 2030, $558 a month until then"])
    }

    @Test func aLineOnTopOfABudget() {
        let line = PlanSpendingLine(id: "mortgage", name: "Mortgage", working: 9_360, retired: 6_000,
                                    until: "2045-01-31")
        #expect(BudgetWords.dated(line, name: "Home", currency: "USD", locale: english).text
            == "Mortgage: $780 a month until Jan 31, 2045")
        #expect(BudgetWords.dated(line, .retired, name: "Home", currency: "USD", locale: english).text
            == "Mortgage: $500 a month until Jan 31, 2045")
    }

    /// A step down tries the change, and a step up from there ends it.
    @Test func aStepBackEndsTheTrial() throws {
        let model = AppModel.preview(defaults: "change-budget-tests")
        let saved = try #require(model.library.mainPlan).spending
        let budget = saved.amount(of: "groceries", .working)
        func step(up: Bool) {
            model.trials.change("base") { plan in
                let next = PlanSpending.step(plan.spending.amount(of: "groceries", .working), up: up, saved: budget)
                plan.spending.setBudget(next, of: "groceries", from: saved)
            }
        }
        step(up: false)
        #expect(model.trials.trial?.draft.spending.amount(of: "groceries", .working) == budget - 120)
        step(up: true)
        #expect(model.trials.trial == nil)
    }
}
