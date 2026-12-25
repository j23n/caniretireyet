import Foundation
import Model
import Planner
import Testing
import TestSupport
import Tracker

/// What you usually spend on each group (PLANNER.md, "What you usually
/// spend"), and what the plan can take from it.
struct SpendingHabitsTests {
    private static func line(_ month: YearMonth, _ id: String, _ amount: Decimal, _ category: CategoryID?) -> BankLine {
        BankLine(account: "conto", date: month.firstDay.adding(days: 9), id: BankLineID(rawValue: id), amount: -amount,
                 statementClass: .spending, category: category)
    }

    /// A current account with check-ins at the end of each month from
    /// January 2026, and lines whose balances they add up to.
    private static func library(_ months: [[BankLine]]) -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2025-12-01"),
        ])
        var balance: Decimal = 50_000
        library.upsert(Valuation(account: "conto", date: "2025-12-31", balance: balance))
        for (index, lines) in months.enumerated() {
            let month = YearMonth("2026-01").adding(months: index)
            balance += lines.reduce(0) { $0 + $1.amount }
            library.upsert(Valuation(account: "conto", date: month.lastDay, balance: balance))
            lines.forEach { library.upsert($0) }
        }
        return library
    }

    private static func habits(_ library: Library) -> SpendingHabits? {
        Valuator(library: library).spendingHabits(in: library)
    }

    @Test func averagesTheMonthsThatAreSorted() throws {
        let months: [YearMonth] = ["2026-01", "2026-02", "2026-03", "2026-04"]
        var lines = months.map { month in
            [Self.line(month, "a\(month)", 300, "supermarket"), Self.line(month, "b\(month)", 60, "groceries")]
        }
        lines[2].append(Self.line("2026-03", "trip", 600, "travel"))
        // More than a tenth of February isn't sorted.
        lines[1].append(Self.line("2026-02", "what", 100, nil))
        let habits = try #require(Self.habits(Self.library(lines)))
        #expect(habits.months == ["2026-01", "2026-03", "2026-04"])
        #expect(habits.groups == ["groceries": 360, "travel": 200])
        #expect(habits.categories == ["supermarket": 300])
    }

    @Test func twoMonthsSayNothing() {
        let lines = [YearMonth("2026-01"), "2026-02"].map { [Self.line($0, "a\($0)", 300, "groceries")] }
        #expect(Self.habits(Self.library(lines)) == nil)
        #expect(Self.habits(Library()) == nil)
    }

    @Test func aGroupsAmountMovesTheTotals() {
        var spending = PlanSpending(working: 30_000, retired: 25_000, lines: [
            PlanSpendingLine(id: "home", working: 9_000, retired: 6_000, categories: ["rent": 6_000]),
            PlanSpendingLine(id: "garden", group: "home", working: 1_000, retired: 0),
            PlanSpendingLine(id: "mortgage", group: "home", working: 5_000, retired: 5_000, until: "2040-01-31"),
        ])
        #expect(spending.amount(of: "home", .working) == 10_000)
        spending.setAmount(5_000, of: "home", .working)
        #expect(spending.lines.map(\.working) == [4_500, 500, 5_000])
        #expect(spending.lines[0].categories == ["rent": 3_000])
        #expect(spending.working == 25_000)
        #expect(spending.retired == 25_000)
        spending.setAmount(7_000, of: "home", .retired)
        #expect(spending.lines.map(\.retired) == [7_000, 0, 5_000])
        #expect(spending.retired == 26_000)
        // A group without a line gets one, and back.
        spending.setAmount(1_200, of: "travel", .working)
        #expect(spending.lines.last?.id == "travel")
        #expect(spending.working == 26_200)
        spending.setAmount(0, of: "travel", .working)
        #expect(spending.working == 25_000)
        #expect(spending.amount(of: "travel", .working) == 0)
    }

    /// A budget dragged to zero and back is the saved one again.
    @Test func aBudgetComesBackFromZero() {
        let saved = PlanSpending(working: 30_000, retired: 25_000, lines: [
            PlanSpendingLine(id: "home", working: 8_999, retired: 6_000, categories: ["rent": 6_001, "bills": 700]),
            PlanSpendingLine(id: "garden", group: "home", working: 1_001, retired: 0),
        ])
        var draft = saved
        for amount: Decimal in [7_770, 10, 0, 40, 5_000] {
            draft.setAmount(amount, of: "home", .working, from: saved)
            #expect(draft.amount(of: "home", .working) == amount && draft.working == 20_000 + amount)
        }
        #expect(draft.lines.map(\.working) == [4_499.5, 500.5])
        #expect(draft.lines[0].categories == ["rent": 3_000.5, "bills": 350])
        draft.setAmount(10_000, of: "home", .working, from: saved)
        #expect(draft == saved)
        draft.setAmount(0, of: "home", .retired, from: saved)
        draft.setAmount(6_000, of: "home", .retired, from: saved)
        #expect(draft == saved)
        // A line made for a group goes once it spends nothing.
        draft.setAmount(1_200, of: "travel", .working, from: saved)
        draft.setAmount(600, of: "travel", .retired, from: saved)
        draft.setAmount(0, of: "travel", .working, from: saved)
        #expect(draft.lines.count == 3)
        draft.setAmount(0, of: "travel", .retired, from: saved)
        #expect(draft == saved)
    }

    @Test func aGroupWhoseIDALineWithDatesHas() {
        var spending = PlanSpending(working: 30_000, retired: 25_000, lines: [
            PlanSpendingLine(id: "home", working: 5_000, retired: 5_000, until: "2040-01-31"),
        ])
        spending.setAmount(1_200, of: "home", .working)
        #expect(spending.lines.map(\.id) == ["home", "home-2"])
        #expect(spending.amount(of: "home", .working) == 1_200)
        #expect(spending.lines[0].working == 5_000)
    }

    @Test func theMostToSpare() throws {
        var spending = PlanSpending(working: 24_000, retired: 24_000, lines: [
            PlanSpendingLine(id: "groceries", working: 6_000, retired: 6_000),
            PlanSpendingLine(id: "travel", working: 3_600, retired: 7_200),
            PlanSpendingLine(id: "health", working: 1_200, retired: 1_200),
            PlanSpendingLine(id: "home", working: 6_000, retired: 0, until: "2030-12-31"),
        ])
        // Groceries are 20 under, too little to say; nothing was spent on health; a line of home ends.
        let habits = SpendingHabits(months: [], groups: ["groceries": 480, "travel": 265, "home": 100])
        let spare = try #require(spending.spareBudget(habits))
        #expect(spare == SpareBudget(group: "travel", budget: 300, usual: 265))
        #expect(spare.spare == 35)
        spending.countOn(spare)
        #expect(spending.amount(of: "travel", .working) == 3_180)
        #expect(spending.amount(of: "travel", .retired) == 6_360)
        #expect(spending.working == 23_580)
        #expect(spending.spareBudget(habits) == nil)
    }

    @Test func everythingElseCanHaveTheMostToSpare() throws {
        var spending = PlanSpending(working: 12_000, retired: 9_000, lines: [
            PlanSpendingLine(id: "groceries", working: 6_000, retired: 6_000),
        ])
        let habits = SpendingHabits(months: [], groups: ["groceries": 490, "gifts": 50], notSorted: 200)
        #expect(habits.rest(outside: ["groceries"]) == 250)
        let spare = try #require(spending.spareBudget(habits))
        #expect(spare == SpareBudget(group: nil, budget: 500, usual: 250))
        spending.countOn(spare)
        #expect(spending.rest(.working) == 3_000 && spending.rest(.retired) == 1_500)
        #expect(spending.working == 9_000 && spending.retired == 7_500)
    }

    /// Until a line with dates starts, what's spent on its group comes out
    /// of everything else, so that isn't as spare as it looks.
    @Test func aLineThatStartsLaterIsNothingToSpare() {
        let spending = PlanSpending(working: 30_000, retired: 30_000, lines: [
            PlanSpendingLine(id: "home", working: 18_000, retired: 18_000),
            PlanSpendingLine(id: "car", working: 3_600, retired: 3_600, from: "2030-01-01"),
        ])
        let habits = SpendingHabits(months: [], groups: ["home": 1_500, "car": 300, "gifts": 500])
        #expect(spending.spareBudget(habits) == nil)
    }
}
