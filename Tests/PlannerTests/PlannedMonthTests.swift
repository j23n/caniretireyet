import Foundation
import Model
import Planner
import Testing
import TestSupport
import Tracker

/// What the plan has for a month that's over (PLANNER.md, "A month that's
/// over").
struct PlannedMonthTests {
    private static func library(mortgage: Decimal = 0, mortgageInPlan: Bool = true) -> Library {
        var library = Library(
            settings: LibrarySettings(baseCurrency: .eur),
            accounts: [
                Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
                Account(id: "mutuo", name: "Mutuo", kind: .mortgage, currency: .eur, opened: "2020-01-01",
                        includeIn: IncludeIn(plan: mortgageInPlan)),
            ])
        library.upsert(BankLine(account: "conto", date: "2026-12-10", id: "shop", amount: -2_000,
                                statementClass: .spending))
        if mortgage > 0 {
            library.upsert(BankLine(account: "conto", date: "2026-12-15", id: "debt", amount: -mortgage,
                                    statementClass: .transfer, otherAccount: "mutuo"))
        }
        return library
    }

    private static func planned(_ library: Library, _ spending: PlanSpending, stopping age: AgeChoice = .age(55),
                                born: CalendarDate? = "1985-05-01", events: [PlanEvent] = []) throws -> Decimal {
        var plan = try #require(Fixtures.exampleLibrary().plans["base"])
        plan.spending = spending
        plan.events = events
        plan.retirement.age = age
        plan.portfolio.exclude = []
        let valuator = Valuator(library: library)
        return plan.plannedSpending(in: valuator.spendingMonth("2026-12", in: library), accounts: valuator.accounts,
                                    birthDate: born)
    }

    @Test func itsATwelfthOfTheYear() throws {
        let spending = PlanSpending(working: 40_000, retired: 30_000)
        #expect(try Self.planned(Self.library(), spending) == Decimal(string: "3333.33")!)
    }

    @Test func aCostWithDatesCountsWhileItsInForce() throws {
        func spending(until: CalendarDate) -> PlanSpending {
            PlanSpending(working: 24_000, retired: 24_000, lines: [
                PlanSpendingLine(id: "nursery", working: 6_000, retired: 6_000, until: until),
                // One without dates is only a part of the total.
                PlanSpendingLine(id: "groceries", working: 4_800, retired: 4_800),
            ])
        }
        #expect(try Self.planned(Self.library(), spending(until: "2027-06-30")) == 2_500)
        #expect(try Self.planned(Self.library(), spending(until: "2026-11-30")) == 2_000)
    }

    @Test func onceStoppedItsWhatRetirementSpends() throws {
        let spending = PlanSpending(working: 40_000, retired: 30_000, phases: [SpendingPhase(fromAge: 75, factor: 0.8)])
        #expect(try Self.planned(Self.library(), spending, born: "1965-05-01") == 2_500)
        #expect(try Self.planned(Self.library(), spending, born: "1950-05-01") == 2_000)
    }

    /// A cost the plan has in the month is part of what was planned, unless
    /// the month didn't spend it.
    @Test func anEventInTheMonthIsPlanned() throws {
        func planned(_ amount: Decimal, month: Int?) throws -> Decimal {
            try Self.planned(Self.library(), PlanSpending(working: 24_000, retired: 24_000),
                             events: [PlanEvent(name: "Bike", timing: .year(2026), amount: amount, month: month)])
        }
        #expect(try planned(-1_500, month: 12) == 3_500)
        #expect(try planned(-1_500, month: 11) == 2_000)
        #expect(try planned(-1_500, month: nil) == 2_000)
        #expect(try planned(-9_000, month: 12) == 2_000)
        #expect(try planned(1_500, month: 12) == 2_000)
    }

    /// The month counts the payment as spent, so what was planned has it too.
    @Test func aMortgageThePlanPaysIsPlanned() throws {
        let spending = PlanSpending(working: 24_000, retired: 24_000)
        #expect(try Self.planned(Self.library(mortgage: 900), spending) == 2_900)
        #expect(try Self.planned(Self.library(mortgage: 900, mortgageInPlan: false), spending) == 2_000)
    }
}
