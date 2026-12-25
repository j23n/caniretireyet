import Foundation
import Model
import Planner
import Testing

/// Changing a plan's budgets a step at a time (UI.md, "Change Budget").
struct BudgetChangesTests {
    /// Home 900 a month, 700 of it rent and 100 energy; groceries 500;
    /// eating out 300 now and 250 later; 700 for everything else.
    private static let saved: PlanSpending = {
        var spending = PlanSpending(working: 28_800, retired: 28_200)
        spending.lines = [
            PlanSpendingLine(id: "home", working: 10_800, retired: 10_800,
                             categories: ["rent": 8_400, "energy": 1_200]),
            PlanSpendingLine(id: "groceries", working: 6_000, retired: 6_000),
            PlanSpendingLine(id: "eating-out", working: 3_600, retired: 3_000),
        ]
        return spending
    }()

    @Test func stepsGoBackToWhereTheyBegan() {
        func step(_ amount: Decimal, _ up: Bool, _ saved: Decimal) -> Decimal {
            PlanSpending.step(amount * 12, up: up, saved: saved * 12) / 12
        }
        #expect(step(500, true, 500) == 510 && step(500, false, 500) == 490)
        #expect(step(600, true, 500) == 620 && step(620, false, 500) == 600 && step(600, false, 500) == 590)
        #expect(step(5, false, 5) == 0)
        // 83 down to 0 in steps of ten, and up again onto 83.
        #expect(step(73, true, 83) == 83 && step(80, true, 83) == 90 && step(70, true, 83) == 83)
        #expect(step(0, false, 500) == 0)
    }

    @Test func aGroupsBudgetMovesWithItsCategories() {
        var spending = Self.saved
        spending.setBudget(5_400, of: "home", from: Self.saved)
        #expect(spending.lines[0].categories == ["rent": 4_200, "energy": 600])
        #expect(spending.lines[0].retired == 5_400)
        #expect(spending.working == 23_400 && spending.retired == 22_800)
        spending.setBudget(10_800, of: "home", from: Self.saved)
        #expect(spending == Self.saved)
        // Two amounts that differ move apart.
        spending.setBudget(2_400, of: "eating-out", from: Self.saved)
        #expect(spending.lines[2].working == 2_400 && spending.lines[2].retired == 3_000)
    }

    /// Eating out steps onto what it is later, 250, and past it. That
    /// doesn't make the later budget follow, so stepping back ends the change.
    @Test func steppingPastTheLaterBudgetLeavesIt() {
        var saved = Self.saved
        saved.lines[2].categories = ["lunches": 3_600]
        saved.retired = saved.working - 1_200
        #expect(saved.rest(.retired) < saved.rest(.working))
        let later = saved.rest(.retired)
        var (group, category, rest) = (saved, saved, saved)
        for amount: Decimal in [3_000, 2_400, 3_000, 3_600] {
            group.setBudget(amount, of: "eating-out", from: saved)
            category.setBudget(amount, of: "lunches", in: "eating-out", from: saved)
            #expect(group.amount(of: "eating-out", .retired) == 3_000)
            #expect(category.amount(of: "eating-out", .retired) == 3_000)
        }
        for amount in [later, later - 120, later, saved.rest(.working)] {
            rest.setRest(amount, from: saved)
            #expect(rest.rest(.retired) == later)
        }
        #expect(group == saved && category == saved && rest == saved)
    }

    @Test func aCategoryMovesItsGroup() {
        var spending = Self.saved
        spending.setBudget(1_080, of: "energy", in: "home", from: Self.saved)
        #expect(spending.lines[0].categories == ["rent": 8_400, "energy": 1_080])
        #expect(spending.lines[0].working == 10_680 && spending.lines[0].retired == 10_680)
        #expect(spending.working == 28_680 && spending.retired == 28_080)
        // The group's next step keeps the change.
        spending.setBudget(5_340, of: "home", from: Self.saved)
        #expect(spending.lines[0].categories == ["rent": 4_200, "energy": 540])
        spending.setBudget(10_680, of: "home", from: Self.saved)
        spending.setBudget(1_200, of: "energy", in: "home", from: Self.saved)
        #expect(spending == Self.saved)
    }

    @Test func aNewCategoryAndTheUndividedPart() {
        var spending = Self.saved
        #expect(spending.budget(of: nil, in: "home") == 1_200)
        spending.setBudget(120, of: "internet", in: "home", from: Self.saved)
        #expect(spending.budget(of: "internet", in: "home") == 120)
        #expect(spending.amount(of: "home", .working) == 10_920)
        spending.setBudget(0, of: nil, in: "home", from: Self.saved)
        #expect(spending.amount(of: "home", .working) == 9_720 && spending.budget(of: nil, in: "home") == 0)
        spending.setBudget(1_200, of: nil, in: "home", from: Self.saved)
        spending.setBudget(0, of: "internet", in: "home", from: Self.saved)
        #expect(spending == Self.saved)
    }

    @Test func aGroupWithoutABudget() {
        var spending = Self.saved
        spending.setBudget(240, of: "coffee", in: "drinks", from: Self.saved)
        #expect(spending.lines.last == PlanSpendingLine(id: "drinks", working: 240, retired: 240,
                                                        categories: ["coffee": 240]))
        #expect(spending.working == 29_040 && spending.retired == 28_440)
        var category = spending
        category.setBudget(0, of: "coffee", in: "drinks", from: Self.saved)
        #expect(category == Self.saved)
        spending.setBudget(0, of: "drinks", from: Self.saved)
        #expect(spending == Self.saved)
        spending.setBudget(0, of: "coffee", in: "drinks", from: Self.saved)
        #expect(spending == Self.saved)
    }

    /// Two lines of one group: what the first can't give comes from the second.
    @Test func severalLinesGiveTogether() {
        var saved = Self.saved
        saved.set(PlanSpendingLine(id: "home-2", group: "home", working: 600, retired: 600))
        var spending = saved
        #expect(spending.budget(of: nil, in: "home") == 1_800)
        spending.setBudget(300, of: nil, in: "home", from: saved)
        #expect(spending.lines.first { $0.id == "home" }?.working == 9_600)
        #expect(spending.lines.first { $0.id == "home-2" }?.working == 300)
    }

    @Test func everythingElse() {
        var spending = Self.saved
        spending.setRest(7_200, from: Self.saved)
        #expect(spending.rest(.working) == 7_200 && spending.rest(.retired) == 7_200)
        #expect(spending.lines == Self.saved.lines)
        spending.setRest(8_400, from: Self.saved)
        #expect(spending == Self.saved)
        spending.setRest(6_000, .retired, from: Self.saved)
        #expect(spending.rest(.working) == 8_400 && spending.rest(.retired) == 6_000)
    }

    @Test func whatYouStopWithFollowsOrStays() {
        var spending = Self.saved
        spending.setBudget(2_400, of: "eating-out", from: Self.saved)
        spending.setRest(7_200, from: Self.saved)
        spending.setRetired(following: true, from: Self.saved)
        #expect(spending.amount(of: "eating-out", .retired) == 1_800)
        #expect(spending.amount(of: "home", .retired) == 10_800)
        #expect(spending.rest(.retired) == 7_200)
        #expect(spending.retired == 25_800)
        spending.setRetired(following: false, from: Self.saved)
        #expect(spending.retired == 28_200 && spending.amount(of: "eating-out", .retired) == 3_000)
        // Nothing left doesn't go below zero.
        spending.setBudget(0, of: "eating-out", from: Self.saved)
        spending.setRetired(following: true, from: Self.saved)
        #expect(spending.amount(of: "eating-out", .retired) == 0)
    }

    @Test func oneTotalIsDivided() {
        var spending = PlanSpending(working: 48_000, retired: 36_000)
        spending.divide(into: ["home": 1_500, "groceries": 600, "health": 0], rest: 900)
        #expect(spending.lines.map(\.id) == ["home", "groceries"])
        #expect(spending.working == 36_000 && spending.retired == 36_000)
        #expect(spending.amount(of: "home", .retired) == 18_000)
        #expect(spending.rest(.working) == 10_800 && spending.rest(.retired) == 10_800)
    }

    @Test func theLinesNeverAddUpToMoreThanTheTotal() {
        var spending = PlanSpending(working: 48_000, retired: 20_000)
        spending.divide(into: ["home": 1_000, "groceries": 1_000, "travel": 1_000], rest: 0)
        let sum = spending.lines.reduce(Decimal(0)) { $0 + $1.retired }
        #expect(sum <= 20_000 && sum > 19_999 && spending.rest(.working) == 0)
    }

    /// Something paid every month from a year on leaves a plan without
    /// budgets, and it stays when the plan gets its first ones.
    @Test func aLineWithDatesIsNoBudget() {
        var spending = PlanSpending(working: 48_000, retired: 36_000)
        #expect(!spending.hasBudgets)
        spending.lines = [PlanSpendingLine(id: "boat", working: 2_400, retired: 2_400, from: "2030-01-01")]
        #expect(!spending.hasBudgets)
        spending.divide(into: ["home": 1_500], rest: 900)
        #expect(spending.hasBudgets && spending.lines.map(\.id) == ["boat", "home"])
    }
}
