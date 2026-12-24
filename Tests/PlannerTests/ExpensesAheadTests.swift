import Foundation
import Model
import Planner
import Testing

/// What a plan pays for once (UI.md, "Changing the budget").
struct ExpensesAheadTests {
    @Test func whatEachComesToAMonth() {
        var plan = PlanDocument(id: "base", name: "Base", retirement: PlanRetirement(age: .earliest), endAge: 95,
                                work: [], spending: PlanSpending(working: 33_000, retired: 30_000))
        plan.events = [
            PlanEvent(name: "A car", timing: .age(45), amount: -24_000),
            PlanEvent(name: "An inheritance", timing: .year(2030), amount: 50_000),
            PlanEvent(name: "A roof", timing: .year(2027), amount: -12_000, month: 11),
            PlanEvent(name: "A trip", timing: .year(2026), amount: -3_000),
            PlanEvent(name: "After the plan", timing: .year(2090), amount: -3_000),
            PlanEvent(name: "Gone", timing: .year(2026), amount: -3_000, month: 10),
        ]
        let library = Library()
        let ahead = plan.expensesAhead(in: library, birthDate: "1988-05-14", today: "2026-11-20")
        #expect(ahead.map(\.event.name) == ["A trip", "A roof", "A car"])
        #expect(ahead.map(\.date) == ["2026-12-31", "2027-11-30", "2033-05-14"])
        #expect(ahead.map(\.perMonth) == [3_000, 1_000, Decimal(string: "307.69")])
        #expect(ahead.map(\.amount) == [3_000, 12_000, 24_000])
        #expect(ahead.map(\.index) == [3, 2, 0])
    }
}
