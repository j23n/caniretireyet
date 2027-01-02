import Foundation
import Model
import Testing
import TestSupport
@testable import Planner

/// What if (PLANNER.md): what each idea changes, and taking it out again.
struct PlanIdeaTests {
    static let start: CalendarDate = "2026-09-30"
    static let birthDate: CalendarDate = "1988-05-14"

    static func plan(_ work: [WorkPhase] = [
        WorkPhase(name: "Employee", from: "2024-01-01", until: .retirement, netIncome: 40_000, netIncomeYear: 2026,
                  realGrowth: d("0.013")),
    ]) -> PlanDocument {
        PlanDocument(id: "base", name: "Base", retirement: PlanRetirement(age: .earliest), endAge: 95, work: work,
                     spending: PlanSpending(working: 33_000, retired: 30_000))
    }

    static func option(_ idea: PlanIdea, in plan: PlanDocument) throws -> PlanIdea.Option {
        try #require(plan.ideas(start: start, birthDate: birthDate).first { $0.idea == idea })
    }

    @Test func eachSaysWhatItChanges() {
        let ideas = Self.plan().ideas(start: Self.start, birthDate: Self.birthDate)
        #expect(ideas.map(\.idea) == PlanIdea.allCases)
        #expect(ideas.allSatisfy { !$0.isIn && $0.without == Self.plan() })
        #expect(ideas.map(\.change) == [
            .pay(d("-0.2"), from: 2028), .cost(400, until: 2046), .noPay(in: 2031), .income(400, until: 2041),
            .pay(d("0.1"), from: 2027), .once(70_000, in: 2036),
        ])
    }

    @Test func ideasAndPayAreTriedTogether() throws {
        let plan = Self.plan()
        func levers(_ draft: PlanDocument, saved: PlanDocument? = nil) -> PlanLevers {
            PlanLevers(saved: saved ?? plan, draft: draft, start: Self.start, birthDate: Self.birthDate)
        }
        let more = levers(plan).setting(.takeHome, to: levers(plan).planned(.takeHome) + 100)
        #expect(more.work[0].netIncome == 41_200)
        // Whichever comes first, the idea changes the pay the lever says.
        for ideas in [[PlanIdea.yearOff], [.shorterWeek], [.child, .yearOff, .betterPay]] {
            let first = ideas.reduce(more) { levers($0).toggling($1) }
            let then = ideas.reduce(plan) { levers($0).toggling($1) }
            #expect(levers(then).setting(.takeHome, to: levers(then).planned(.takeHome) + 100) == first)
            #expect(levers(first).value(.takeHome) == levers(plan).planned(.takeHome) + 100)
            #expect(Set(levers(first).triedIdeas.map(\.idea)) == Set(ideas))
            #expect(levers(first).setting(.takeHome, to: levers(plan).planned(.takeHome)) == then)
            #expect(ideas.reversed().reduce(first) { levers($0).toggling($1) } == more)
        }
        // A year off stays without pay.
        #expect(levers(more).toggling(.yearOff).work[1].netIncome == 0)
        // One the plan has is taken out.
        let has = try Self.option(.yearOff, in: plan).with
        let without = levers(has, saved: has).toggling(.yearOff)
        #expect(without == plan)
        #expect(levers(without, saved: has).triedIdeas.map(\.isIn) == [false])
        #expect(levers(has, saved: has).triedIdeas.isEmpty)
        // Without a birth date there's none to try.
        #expect(PlanLevers(saved: plan, draft: plan, start: Self.start).ideas.isEmpty)
    }

    @Test func theListSaysWhatIsTried() throws {
        let saved = Self.plan()
        func levers(_ draft: PlanDocument) -> PlanLevers {
            PlanLevers(saved: saved, draft: draft, start: Self.start, birthDate: Self.birthDate)
        }
        #expect(levers(saved).changes.isEmpty)
        var draft = levers(saved).toggling(.child)
        draft = levers(draft).toggling(.yearOff)
        draft = levers(draft).setting(.takeHome, to: levers(saved).planned(.takeHome) + 500)
        draft = levers(draft).setting(.spending, to: 2_000)
        draft = levers(draft).setting(.retirementAge, to: 50)
        let settings = LibrarySettings(baseCurrency: .eur, person: Person(birthDate: Self.birthDate))
        for rhythm in SomethingAhead.Rhythm.allCases {
            SomethingAhead(name: "A boat", rhythm: rhythm, amount: 300, year: 2030)
                .add(to: &draft, start: Self.start, settings: settings)
        }
        SomethingAhead(name: "Letting it", rhythm: .monthly, isIncome: true, amount: 100, year: 2032, lastYear: 2040)
            .add(to: &draft, start: Self.start, settings: settings)
        draft.simulation.confidence = d("0.8")
        let changes = levers(draft).changes
        #expect(changes.map(\.id) == ["stop", "idea child", "idea yearOff", "event A boat year(2030) -300",
                                      "line a-boat", "income Letting it age(44) 1200", "pay", "retired", "confidence"])
        #expect(changes.contains(.stop(age: 50)))
        #expect(changes.contains(.takeHome(from: 3_333, to: 3_833)))
        #expect(changes.contains(.retiredSpending(from: 2_500, to: 2_000)))
        #expect(draft.income.last == PlanIncome(name: "Letting it", from: .age(44), untilAge: 53, perYear: 1_200))
        // Each can go on its own, in any order.
        for order in [changes, changes.reversed()] {
            var left = draft
            for (index, change) in order.enumerated() {
                #expect(levers(left).changes.count == order.count - index)
                left = levers(left).undoing(change)
            }
            #expect(left == saved)
        }
        // Spending until you stop says what it is, with what's spent in retirement.
        draft = saved
        draft.spending.add(-600)
        #expect(levers(draft).changes == [.workingSpending(from: 2_750, to: 2_700)])
        #expect(levers(draft).undoing(.workingSpending(from: 2_750, to: 2_700)) == saved)
        draft.endAge = 90
        #expect(levers(draft).changes.last == .other)
    }

    @Test func aShorterWeekPaysLessFromItsFirstDay() throws {
        let work = try Self.option(.shorterWeek, in: Self.plan()).with.work
        #expect(work.map(\.from) == ["2024-01-01", "2028-01-01"])
        #expect(work.map(\.until) == [.date("2027-12-31"), .retirement])
        #expect(work.map(\.name) == ["Employee", "Employee, Four-day week"])
        // 40,000 grown by 1.3% twice, and a fifth less.
        #expect(work[1].netIncome == d("32837.408"))
        #expect(work[1].pay(in: 2028) == d("32837.408"))
        // The next year grows from there, as it did before.
        #expect(work[1].pay(in: 2029) == d("33264.29"))
    }

    @Test func aYearOffPausesThePay() throws {
        let work = try Self.option(.yearOff, in: Self.plan()).with.work
        #expect(work.map(\.from) == ["2024-01-01", "2031-01-01", "2032-01-01"])
        #expect(work[1].netIncome == 0 && work[1].until == .date("2031-12-31"))
        #expect(work[2].name == "Employee")
        let grown = try #require(Self.plan().work[0].pay(in: 2032)), after = try #require(work[2].netIncome)
        #expect(abs(grown - after) <= d("0.02"))
    }

    /// Whatever else was put in before or after it, taking an idea out
    /// leaves the plan as it was without it.
    @Test func takenOutInAnyOrderThePlanIsAsItWas() throws {
        let saved = Self.plan([
            WorkPhase(from: "2024-01-01", until: .date("2029-06-30"), netIncome: 38_123, realGrowth: d("0.017")),
            WorkPhase(name: "Own work", from: "2029-07-01", until: .retirement, netIncome: 45_678, netIncomeYear: 2026),
        ])
        let orders = Self.orders(PlanIdea.allCases)
        #expect(orders.count == 720)
        // Each order in, with another one out, so both go through them all.
        for (added, removed) in zip(orders, orders.dropFirst(311) + orders.prefix(311)) {
            var plan = saved
            for idea in added { plan = try Self.option(idea, in: plan).with }
            #expect(plan.overlappingWork.isEmpty)
            for idea in removed {
                let option = try Self.option(idea, in: plan)
                #expect(option.isIn && option.with == plan)
                plan = option.without
            }
            #expect(plan == saved, "in: \(added), out: \(removed)")
        }
    }

    /// Two phases the plan had apart, though the second only goes on with the
    /// first, stay apart.
    @Test(arguments: [PlanIdea.shorterWeek, .betterPay, .yearOff])
    func thePlansOwnPhasesStayApart(_ idea: PlanIdea) throws {
        let saved = Self.plan([
            WorkPhase(name: "Job", from: "2024-01-01", until: .date("2034-12-31"), netIncome: 40_000),
            WorkPhase(name: "Job", from: "2035-01-01", until: .retirement, netIncome: 40_000),
        ])
        let with = try Self.option(idea, in: saved).with
        #expect(try Self.option(idea, in: with).without == saved)
    }

    private static func orders(_ ideas: [PlanIdea]) -> [[PlanIdea]] {
        guard !ideas.isEmpty else { return [[]] }
        return ideas.indices.flatMap { index in
            var rest = ideas
            let first = rest.remove(at: index)
            return orders(rest).map { [first] + $0 }
        }
    }

    /// The year off could be taken from work that starts with it, or from
    /// work that ends with it: taken out, only the second is as it was.
    @Test func aYearOffNeedsWorkBeforeIt() throws {
        let own = WorkPhase(name: "Own work", from: "2031-01-01", until: .retirement, netIncome: 50_000)
        let before = WorkPhase(from: "2024-01-01", until: .date("2030-12-31"), netIncome: 40_000)
        for work in [[own], [before, own]] {
            let ideas = Self.plan(work).ideas(start: Self.start, birthDate: Self.birthDate).map(\.idea)
            #expect(!ideas.contains(.yearOff))
        }
        let ends = Self.plan([
            WorkPhase(from: "2024-01-01", until: .date("2031-12-31"), netIncome: 40_000),
            WorkPhase(name: "Own work", from: "2032-01-01", until: .retirement, netIncome: 50_000),
        ])
        #expect(try Self.option(.yearOff, in: Self.option(.yearOff, in: ends).with).without == ends)
    }

    /// Pay without a year is what the plan starts with, and the plan starts
    /// later after each check-in.
    @Test(arguments: [PlanIdea.shorterWeek, .betterPay, .yearOff])
    func takenOutAfterLaterCheckIns(_ idea: PlanIdea) throws {
        let saved = Self.plan([
            WorkPhase(name: "Employee", from: "2024-01-01", until: .retirement, netIncome: 40_000,
                      realGrowth: d("0.01")),
        ])
        let with = try Self.option(idea, in: saved).with
        for start: CalendarDate in ["2027-01-31", "2028-03-31", "2032-06-30"] {
            let option = try #require(with.ideas(start: start, birthDate: Self.birthDate).first { $0.idea == idea })
            #expect(option.isIn && option.without == saved, "\(start)")
        }
    }

    /// An idea is found in a saved plan too, as the plan has it now.
    @Test func aSavedIdeaIsAsThePlanHasIt() throws {
        var plan = try Self.option(.child, in: Self.plan()).with
        plan.spending.lines[0].working = 6_000
        plan.spending.lines[0].until = nil
        plan = try JSONDecoder().decode(PlanDocument.self, from: JSONEncoder().encode(plan))
        let option = try Self.option(.child, in: plan)
        #expect(option.isIn && option.change == .cost(500, until: nil))
        #expect(option.without == Self.plan())
    }

    @Test func onlyWhatFitsIsOffered() {
        func ideas(_ plan: PlanDocument, birthDate: CalendarDate = Self.birthDate) -> [PlanIdea] {
            plan.ideas(start: Self.start, birthDate: birthDate).map(\.idea)
        }
        #expect(ideas(Self.plan([])) == [.child, .room, .inheritance])
        #expect(!ideas(Self.plan(), birthDate: "1970-01-01").contains(.child))
        // Work that ends before 2028 has no shorter week and no year off.
        let short = Self.plan([WorkPhase(from: "2024-01-01", until: .date("2027-08-31"), netIncome: 40_000)])
        #expect(ideas(short) == [.child, .room, .betterPay, .inheritance])
        // A phase that starts within the year off can't pause for it.
        let next = Self.plan([
            WorkPhase(from: "2024-01-01", until: .date("2031-06-30"), netIncome: 40_000),
            WorkPhase(from: "2031-07-01", until: .retirement, netIncome: 40_000),
        ])
        #expect(!ideas(next).contains(.yearOff))
    }

    /// Every idea is a plan that runs, and moves the day the way it should.
    @Test func theDayMovesTheRightWay() async throws {
        let library = try Fixtures.exampleLibrary()
        let plan = try #require(library.plans["base"])
        let options = PlannerOptions(today: "2026-10-01")
        let saved = try await Planner.stopDay(of: plan, library: library, options: options)
        let start = plan.startDate(in: library, today: "2026-10-01")
        let birthDate = try #require(library.settings.person?.birthDate)
        let ideas = plan.ideas(start: start, birthDate: birthDate)
        #expect(ideas.count == PlanIdea.allCases.count)
        for option in ideas {
            let added = option.with.ideas(start: start, birthDate: birthDate).first { $0.idea == option.idea }
            #expect(added?.without == plan, "\(option.idea)")
            let day = try await Planner.stopDay(of: option.with, library: library, near: saved.date, options: options)
            let sooner = try #require(day.weeks(until: saved, from: start))
            switch option.idea {
            case .shorterWeek, .child, .yearOff: #expect(sooner < 0, "\(option.idea)")
            case .room, .betterPay, .inheritance: #expect(sooner > 0, "\(option.idea)")
            }
        }
    }
}

/// Something ahead (PLANNER.md): once is an event, every month a line.
struct SomethingAheadTests {
    static let settings = LibrarySettings(baseCurrency: "EUR")

    @Test func onceIsAnEvent() {
        var plan = PlanIdeaTests.plan()
        SomethingAhead(name: "A small boat", emoji: "⛵️", rhythm: .once, amount: 12_000, year: 2034)
            .add(to: &plan, start: PlanIdeaTests.start, settings: Self.settings)
        SomethingAhead(name: "A ring", rhythm: .once, amount: 900, year: 2026)
            .add(to: &plan, start: PlanIdeaTests.start, settings: Self.settings)
        #expect(plan.events == [
            PlanEvent(name: "A small boat", timing: .year(2034), amount: -12_000, emoji: "⛵️"),
            PlanEvent(name: "A ring", timing: .year(2026), amount: -900, month: 12),
        ])
    }

    @Test func everyMonthIsALineOnTop() {
        var plan = PlanIdeaTests.plan()
        let dog = SomethingAhead(name: "A dog", emoji: "🐕", rhythm: .monthly, amount: 90, year: 2028)
        dog.add(to: &plan, start: PlanIdeaTests.start, settings: Self.settings)
        dog.add(to: &plan, start: "2028-03-31", settings: Self.settings)
        #expect(plan.spending.lines == [
            PlanSpendingLine(id: "a-dog", name: "A dog", emoji: "🐕", working: 1080, retired: 1080,
                             from: "2028-01-01"),
            PlanSpendingLine(id: "a-dog-2", name: "A dog", emoji: "🐕", working: 1080, retired: 1080,
                             from: "2028-04-01"),
        ])
        #expect(plan.spending.working == 33_000)
    }

    @Test func moneyInIsAnEventOrOtherIncome() {
        let settings = LibrarySettings(baseCurrency: "EUR", person: Person(birthDate: "1988-05-14"))
        var plan = PlanIdeaTests.plan()
        SomethingAhead(name: "An inheritance", rhythm: .once, isIncome: true, amount: 20_000, year: 2034)
            .add(to: &plan, start: PlanIdeaTests.start, settings: settings)
        SomethingAhead(name: "A side job", rhythm: .monthly, isIncome: true, amount: 300, year: 2030, lastYear: 2034)
            .add(to: &plan, start: PlanIdeaTests.start, settings: settings)
        #expect(plan.events == [PlanEvent(name: "An inheritance", timing: .year(2034), amount: 20_000)])
        #expect(plan.income == [PlanIncome(name: "A side job", from: .age(42), untilAge: 47, perYear: 3_600)])
    }

    @Test func somethingMonthlyCanEnd() {
        var plan = PlanIdeaTests.plan()
        SomethingAhead(name: "Piano lessons", rhythm: .monthly, amount: 90, year: 2028, lastYear: 2033)
            .add(to: &plan, start: PlanIdeaTests.start, settings: Self.settings)
        #expect(plan.spending.lines.map(\.until) == ["2033-12-31"])
    }

    /// Each part comes out on its own, and one that's gone changes nothing.
    @Test func eachPartComesOutAgain() {
        let settings = LibrarySettings(baseCurrency: "EUR", person: Person(birthDate: "1988-05-14"))
        let before = PlanIdeaTests.plan()
        var plan = before
        let parts = SomethingAhead.Rhythm.allCases.flatMap { rhythm in
            [false, true].map { isIncome in
                SomethingAhead(name: "Something", rhythm: rhythm, isIncome: isIncome, amount: 100, year: 2030)
                    .add(to: &plan, start: PlanIdeaTests.start, settings: settings)
            }
        }
        #expect(Set(PlanLevers(saved: before, draft: plan, start: PlanIdeaTests.start,
                               birthDate: "1988-05-14").changes.map(\.id)).count == 4)
        for part in parts + parts { part.remove(from: &plan) }
        #expect(plan == before)
    }

    /// A line named like a group of the library isn't one of the group's.
    @Test func aNameLikeAGroupsStaysApart() throws {
        var plan = PlanIdeaTests.plan()
        SomethingAhead(name: "Travel", emoji: "🛶", rhythm: .monthly, amount: 90, year: 2028)
            .add(to: &plan, start: PlanIdeaTests.start, settings: Self.settings)
        let group = try #require(plan.spending.lines.first?.effectiveGroup)
        #expect(group == "travel-2")
        #expect(Self.settings.category(group, in: plan.spending).emoji == "🛶")
    }

    @Test func theYearsAreThePlans() {
        let plan = PlanIdeaTests.plan()
        #expect(SomethingAhead.years(for: plan, start: "2026-09-30", birthDate: "1988-05-14") == 2026...2082)
        #expect(SomethingAhead.years(for: plan, start: "2026-12-15", birthDate: "1988-05-14") == 2027...2082)
    }
}
