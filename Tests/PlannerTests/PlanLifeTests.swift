import Foundation
import Model
import Testing
import TestSupport
import Tracker
@testable import Planner

/// Your life ahead and a month at an age (PLANNER.md, "A life in three parts").
struct PlanLifeTests {
    static let start: CalendarDate = "2026-09-30"
    static let stop: CalendarDate = "2043-05-18"
    static let birthDate: CalendarDate = "1988-04-12"

    static func life(_ plan: PlanDocument, stop: CalendarDate = stop) throws -> PlanLife {
        let library = try Fixtures.exampleLibrary()
        return PlanLife(plan: plan, library: library, valuator: Valuator(library: library), stop: stop,
                        birthDate: birthDate, today: start)
    }

    static func month(_ plan: PlanDocument, on date: CalendarDate) -> LifeMonth {
        plan.lifeMonth(on: date, stop: stop, start: start, birthDate: birthDate)
    }

    static func base() throws -> PlanDocument {
        try #require(try Fixtures.exampleLibrary().plans["base"])
    }

    @Test func threePartsByWhoPays() throws {
        let life = try Self.life(Self.base())
        #expect(life.stages.map(\.payer) == [.work, .savings, .pensions])
        #expect(life.stages.map(\.from) == ["2026-09-30", "2043-05-18", "2055-04-12"])
        #expect(life.stages.map(\.until) == ["2043-05-18", "2055-04-12", "2083-04-12"])
        #expect(life.stages.map(\.years) == [17, 12, 28])
        #expect(life.stages.map(\.month.isWorking) == [true, false, false])
    }

    @Test func eventsAreInTheirPartByDate() throws {
        let stages = try Self.life(Self.base()).stages
        #expect(stages[0].events.map(\.id) == ["work-1-from", "event-1"])
        #expect(stages[0].events.map(\.date) == ["2029-01-01", "2031-04-30"])
        #expect(stages[0].events.map(\.kind) == [.workStarts(4_000), .once(-25_000)])
        #expect(stages[0].events.map(\.emoji) == [nil, "🚗"])
        #expect(stages[0].events.map(\.age) == [41, 43])
        #expect(stages[1].events.contains { $0.id == "event-0" && $0.age == 62 && $0.chance == d("0.8") })
        let pensions = stages[2].events.filter { $0.id.hasPrefix("pension-") }
        #expect(pensions.map(\.name) == ["State pension", "State pension from previous country"])
        #expect(pensions.map(\.kind) == [.pensionStarts(d("14000") / 12), .pensionStarts(400)])
        #expect(pensions.allSatisfy { $0.date == stages[2].from && $0.age == 67 })
        #expect(stages[2].events.suffix(2).map(\.kind) == [.spendingChanges(d("0.9")), .spendingChanges(d("0.8"))])
    }

    @Test func aPartOfNoLengthIsLeftOut() throws {
        var plan = try Self.base()
        #expect(try Self.life(plan, stop: "2056-01-03").stages.map(\.payer) == [.work, .pensions])
        #expect(try Self.life(plan, stop: "2020-01-06").stages.map(\.payer) == [.savings, .pensions])
        plan.pensions = []
        #expect(try Self.life(plan).stages.map(\.payer) == [.work, .savings])
        plan.pensions = [PlanPension(name: "Later", fromAge: 99, perYear: 100)]
        #expect(try Self.life(plan).stages.map(\.payer) == [.work, .savings])
    }

    @Test func aMonthWhileWorking() throws {
        let month = try Self.month(Self.base(), on: "2030-06-01")
        #expect(month.pay == 4_000)
        #expect(month.spending == 3_000)
        #expect(month.kept == 1_000)
        #expect(month.groups.map(\.amount) == [900, 500, 300, 300])
        #expect(month.rest == 1_000)
    }

    @Test func aMonthOnceYouveStopped() throws {
        let plan = try Self.base()
        let first = Self.month(plan, on: "2048-06-01")
        #expect(first.pay == 0 && first.comesIn == 0)
        #expect(first.kept == -3_000)
        // At 76 the plan spends 90%, and two pensions pay.
        let later = Self.month(plan, on: "2064-06-01")
        #expect(later.spending == 2_700)
        #expect(later.pensions == d("1566.67"))
        #expect(later.groups.first?.amount == 720)
        #expect(later.groups.reduce(later.rest) { $0 + $1.amount } == later.spending)
    }

    @Test func whatsPaidToYouPaysFirst() throws {
        var plan = try Self.base()
        func paid(_ date: CalendarDate) -> [LifeMonth.Source: Decimal] {
            Dictionary(uniqueKeysWithValues: Self.month(plan, on: date).paidBy.map { ($0.source, $0.amount) })
        }
        #expect(paid("2030-06-01") == [.pay: 3_000])
        #expect(paid("2048-06-01") == [.savings: 3_000])
        #expect(paid("2064-06-01") == [.pensions: d("1566.67"), .savings: d("1133.33")])
        plan.income = [PlanIncome(name: "Room", from: .retirement, perYear: 12_000)]
        #expect(paid("2064-06-01") == [.pensions: d("1566.67"), .income: 1_000, .savings: d("133.33")])
        // More than enough: the income pays only what's left to pay.
        plan.income[0].perYear = 36_000
        #expect(paid("2064-06-01") == [.pensions: d("1566.67"), .income: d("1133.33")])
    }

    @Test func datedCostsComeOnTopWhileTheyRun() throws {
        var plan = try Self.base()
        plan.spending.lines.append(PlanSpendingLine(id: "child", name: "A child", emoji: "👶", working: 4_800,
                                                    retired: 2_400, from: "2031-01-01", until: "2048-12-31"))
        #expect(Self.month(plan, on: "2030-12-31").spending == 3_000)
        #expect(Self.month(plan, on: "2031-01-01").spending == 3_400)
        #expect(Self.month(plan, on: "2048-12-31").spending == 3_200)
        #expect(Self.month(plan, on: "2049-01-01").spending == 3_000)
        let events = try Self.life(plan).stages.flatMap(\.events).filter { $0.name == "A child" }
        #expect(events.map(\.kind) == [.costStarts(400), .costEnds(200)])
        #expect(events.map(\.date) == ["2031-01-01", "2049-01-01"])
        #expect(events.map(\.emoji) == ["👶", "👶"])
    }

    @Test func aYearOffEndsWorkAndStartsItAgain() throws {
        var plan = try Self.base()
        plan.work = [
            WorkPhase(from: "2024-01-01", until: .date("2030-12-31"), netIncome: 36_000),
            WorkPhase(from: "2032-01-01", until: .retirement, netIncome: 48_000),
        ]
        #expect(Self.month(plan, on: "2031-06-01").pay == 0)
        let events = try Self.life(plan).stages[0].events.filter { $0.id.hasPrefix("work") }
        #expect(events.map(\.kind) == [.workEnds(3_000), .workStarts(4_000)])
        #expect(events.map(\.date) == ["2031-01-01", "2032-01-01"])
    }

    /// Pay without a year grows from the plan's start, for the event as for
    /// the month.
    @Test func workEndsWithThePayItHasGrownTo() throws {
        var plan = try Self.base()
        plan.work = [WorkPhase(from: "2024-01-01", until: .date("2030-12-31"), netIncome: 36_000,
                               realGrowth: Decimal(string: "0.1"))]
        let events = try Self.life(plan).stages.flatMap(\.events).filter { $0.id.hasPrefix("work") }
        guard case .workEnds(let pay)? = events.first?.kind else {
            Issue.record("no end of work")
            return
        }
        // Four or five years at 10%, whichever year the plan starts in.
        #expect(pay > 4_300)
    }

    @Test func incomesWithoutNamesAreNumbered() throws {
        var plan = try Self.base()
        plan.income = [PlanIncome(from: .age(60), perYear: 1_200), PlanIncome(from: .age(61), perYear: 2_400)]
        let names = try Self.life(plan).stages.flatMap(\.events).filter { $0.id.hasPrefix("income") }.map(\.name)
        #expect(names == ["Other income 1", "Other income 2"])
    }

    @Test func otherIncomePaysWhileItRuns() throws {
        var plan = try Self.base()
        plan.income = [PlanIncome(name: "Room", from: .retirement, untilAge: 60, perYear: 4_800)]
        #expect(Self.month(plan, on: "2043-05-17").income == 0)
        #expect(Self.month(plan, on: "2043-05-18").income == 400)
        #expect(Self.month(plan, on: "2048-04-12").income == 0)
        let ends = try Self.life(plan).stages[1].events.filter { $0.name == "Room" }
        #expect(ends.map(\.kind) == [.incomeStarts(400), .incomeEnds(400)])
    }

    @Test func anAccountThatOpensLaterIsAnEvent() throws {
        let events = try Self.life(Self.base()).stages.flatMap(\.events)
        let opens = events.filter { if case .accountOpens = $0.kind { true } else { false } }
        #expect(!opens.isEmpty)
        var plan = try Self.base()
        plan.portfolio.exclude = opens.map { AccountID(rawValue: String($0.id.dropFirst("account-".count))) }
        let left = try Self.life(plan).stages.flatMap(\.events).map(\.id)
        #expect(!left.contains { $0.hasPrefix("account-") })
    }
}
