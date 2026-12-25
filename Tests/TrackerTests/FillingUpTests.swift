import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// Groups that save up, and a month's result (PROGRESS.md, "Filling up").
struct FillingUpTests {
    private static func travel(_ spent: [Decimal], budget: Decimal = 300, fullAt: Decimal? = nil) -> FillingUp {
        FillingUp(months: spent.enumerated().map { offset, spent in
            (YearMonth("2026-01").adding(months: offset), budget, spent)
        }, fullAt: fullAt)
    }

    @Test func whatABudgetLeavesIsKept() {
        let travel = Self.travel([0, 60, 0])
        #expect(travel.months.map(\.saved) == [300, 540, 840])
        #expect(travel.months.map(\.putAside) == [300, 240, 300])
        #expect(travel.months.allSatisfy { $0.over == 0 && $0.taken == 0 && $0.leftOver == 0 })
        #expect(travel.saved == 840)
        #expect(!travel.isFull)
        #expect(travel.fullIn == nil)
    }

    @Test func aTripIsPaidFromWhatsSaved() {
        let travel = Self.travel([0, 0, 0, 1_000])
        let july = travel.months[3]
        #expect(july.before == 900)
        #expect(july.saved == 200)
        #expect(july.taken == 700)
        #expect(july.putAside == 0)
        #expect(july.over == 0)
    }

    @Test func aTripThatCostsMoreGoesOver() {
        let travel = Self.travel([0, 700, 0])
        #expect(travel.months[1].over == 100)
        #expect(travel.months.map(\.saved) == [300, 0, 300])
    }

    @Test func itStopsWhenItsFull() {
        let travel = Self.travel([0, 0, 0], fullAt: 700)
        #expect(travel.months.map(\.saved) == [300, 600, 700])
        #expect(travel.months[2].putAside == 100)
        #expect(travel.months[2].leftOver == 200)
        #expect(travel.isFull)
        #expect(travel.fullIn == nil)
    }

    @Test func itSaysWhenItsFull() {
        #expect(Self.travel([0], fullAt: 2_000).fullIn == "2026-07")
        #expect(Self.travel([0], fullAt: 600).fullIn == "2026-02")
        #expect(Self.travel([0], budget: 0, fullAt: 600).fullIn == nil)
        // More months than a number can count.
        #expect(Self.travel([0], budget: Decimal(string: "0.0000001")!, fullAt: 1_000_000_000_000).fullIn == nil)
        #expect(Self.travel([], fullAt: 600).fullIn == nil)
    }

    /// Money that comes back, such as a canceled flight, is saved too.
    @Test func refundsAreKept() {
        #expect(Self.travel([100, -80]).saved == 580)
    }

    // MARK: A month's result

    private static func month(_ amounts: [CategoryID: Decimal], unsorted: Decimal = 0) -> BudgetMonth {
        var library = Library(accounts: [
            Account(id: "bank", name: "Bank", kind: .cash, currency: .eur, opened: "2020-01-01"),
        ])
        for (offset, entry) in amounts.sorted(by: { $0.key < $1.key }).enumerated() {
            library.upsert(BankLine(account: "bank", date: "2026-01-10", id: BankLineID(rawValue: "l\(offset)"),
                                    amount: -entry.value, statementClass: .spending, category: entry.key))
        }
        if unsorted > 0 {
            library.upsert(BankLine(account: "bank", date: "2026-01-11", id: "rest", amount: -unsorted,
                                    statementClass: .spending))
        }
        return Valuator(library: library).budgetMonth("2026-01", in: library)
    }

    private static let budget = MonthBudget(month: "2026-01", amounts: ["home": 1_000, "bills": 300, "travel": 300],
                                            rest: 200, accounts: ["bank"])

    @Test func whatsPutAsideIsntLeftOver() {
        let filling = Self.travel([0]).months[0]
        let result = BudgetResult(Self.month(["home": 900, "bills": 342], unsorted: 50), budget: Self.budget,
                                  filling: ["travel": filling])
        #expect(result.rows.map(\.category) == ["home", "bills", "travel", nil])
        #expect(result.budget == 1_800)
        #expect(result.spent == 1_292)
        #expect(result.putAside == 300)
        #expect(result.savedFor == ["travel"])
        #expect(result.leftOver == 208)
        #expect(result.mostOver?.category == "bills")
        #expect(result.mostOver?.amount == 42)
    }

    @Test func whatWasSavedDoesntCountAgainstTheMonth() {
        let filling = Self.travel([0, 0, 800]).months[2]
        let result = BudgetResult(Self.month(["home": 1_000, "travel": 800]), budget: Self.budget,
                                  filling: ["travel": filling])
        #expect(result.taken == 500)
        #expect(result.leftOver == 500)
        #expect(result.mostOver == nil)
    }

    @Test func withoutSavingUpItsTheBudgetLessWhatWasSpent() {
        let result = BudgetResult(Self.month(["home": 1_000, "travel": 800, "bills": 310]), budget: Self.budget)
        #expect(result.leftOver == -310)
        #expect(result.mostOver?.category == "travel")
        // About on budget isn't over.
        #expect(result.rows.first { $0.category == "bills" }?.over == 0)
    }
}
