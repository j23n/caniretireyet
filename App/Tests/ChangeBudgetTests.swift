import Foundation
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// Changing the plan's budgets (UI.md, "Change Budget").
@MainActor
struct ChangeBudgetTests {
    private let words = BudgetWords(settings: LibrarySettings(), currency: "USD", locale: Locale(identifier: "en_US"),
                                    today: "2026-11-30")

    @Test func aLineOnTopOfABudget() {
        let line = PlanSpendingLine(id: "mortgage", name: "Mortgage", working: 9_360, retired: 6_000,
                                    until: "2045-01-31")
        #expect(words.dated(line, .working, name: "Home").text
            == "Mortgage: $780 a month until Jan 31, 2045")
        #expect(words.dated(line, .retired, name: "Home").text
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

    /// The spending after you stop goes along from the start only while it's
    /// the same, and in a change being tried as that has it.
    @Test func whetherTheSpendingAfterYouStopGoesAlong() throws {
        let library = PreviewLibrary.us
        var same = try #require(library.plans["base"])
        same.spending.retired = same.spending.working
        var differs = same
        differs.spending.retired -= 1_200
        #expect(AfterYouStop.starts(nil, saved: same) && !AfterYouStop.starts(nil, saved: differs))
        var trial = PlanTrial(same)
        trial.draft.spending.working -= 120
        #expect(!AfterYouStop.starts(trial, saved: same))
        trial.draft.spending.retired -= 120
        #expect(AfterYouStop.starts(trial, saved: same))
        // Another plan's trial says nothing.
        differs.id = "other"
        trial = PlanTrial(differs)
        #expect(AfterYouStop.starts(trial, saved: same))
    }

    // MARK: Budget's words

    private func month(_ spent: [CategoryID: Decimal], budgets: [CategoryID: Decimal]) -> [BudgetRow] {
        budgets.keys.sorted().map { BudgetRow($0, BudgetUse(spent: spent[$0] ?? 0, budget: budgets[$0] ?? 0)) }
    }

    @Test func aRowAgainstItsBudget() {
        let rows = month(["bills": 342, "groceries": 400], budgets: ["bills": 300, "groceries": 520])
        #expect(rows.map(\.note) == [.over(42), nil])
        #expect(rows.first?.note.map { words.note($0).text } == "$42 over")
        // Without a budget, the bar is against the largest.
        let free = BudgetRow(nil, BudgetUse(spent: 50, budget: 0))
        #expect(free.of == nil && free.bar(largest: 200).within == 0.25 && free.bar(largest: 200).over == 0)
        #expect(words.name(nil) == "Everything else")
    }

    @Test func whatIsLeft() {
        #expect(words.leftOver(271).text == "$271 left over" && words.leftOver(-42).text == "$42 over")
        #expect(words.leftOver(Decimal(string: "0.3") ?? 0).text == "Right on budget")
    }

    @Test func whatThePlanUses() {
        #expect(words.plan(4_333, stop: .monday("2040-02-13"), hasStopped: false).text
            == "$4,333 a month until your last Monday, February 13, 2040. Change it and the date moves with it.")
        #expect(words.plan(4_333, stop: nil, hasStopped: false).text
            == "$4,333 a month until you stop working. Change it and your date moves with it.")
        #expect(words.plan(4_333, stop: .now, hasStopped: true).text
            == "$4,333 a month, for as long as your plan lasts.")
    }

    @Test func aMonthsName() {
        #expect(words.month("2026-11") == "November" && words.month("2025-11") == "November 2025")
        #expect(BudgetWords.letter("2026-11", locale: words.locale) == "N")
    }
}
