import Foundation
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// What the new design's Your life ahead, A month once you stop and Plans
/// side by side say (UI.md, the three sections of those names).
@MainActor
struct PlanLifeWordsTests {
    private let english = Locale(identifier: "en_US")
    private static let start: CalendarDate = "2026-09-30"
    private static let stop: CalendarDate = "2043-05-18"
    private static let birthDate: CalendarDate = "1988-04-12"

    /// 4,000 a month in pay, 3,000 out, and a pension of 1,000 from 67.
    private static func plan() -> PlanDocument {
        PlanDocument(id: "base", name: "Base", retirement: PlanRetirement(age: .earliest), endAge: 95,
                     work: [WorkPhase(from: "2024-01-01", until: .retirement, netIncome: 48_000)],
                     spending: PlanSpending(working: 36_000, retired: 36_000),
                     pensions: [PlanPension(name: "State pension", fromAge: 67, perYear: 12_000)])
    }

    private static func life(_ plan: PlanDocument) -> PlanLife {
        PlanLife(plan: plan, library: PreviewLibrary.library, valuator: PreviewLibrary.valuator, stop: stop,
                 birthDate: birthDate, today: start)
    }

    private func months(_ plan: PlanDocument) -> [String] {
        Self.life(plan).stages.map { LifeWords.month($0, currency: "USD", locale: english).text }
    }

    @Test func eachPartSaysWhoPays() {
        var plan = Self.plan()
        #expect(Self.life(plan).stages.map(LifeWords.title)
            == ["Work pays · 17 years", "Your money pays · 12 years", "Pensions help · 28 years"])
        #expect(months(plan) == [
            "$4,000 comes in each month, $1,000 of it is kept.", "$3,000 a month from what you put away.",
            "$1,000 of $3,000 a month is pensions.",
        ])
        plan.work[0].netIncome = 30_000
        plan.pensions[0].perYear = 48_000
        plan.income = [PlanIncome(name: "Room", from: .retirement, untilAge: 67, perYear: 6_000)]
        #expect(months(plan) == [
            "$2,500 comes in each month, and $3,000 goes out.", "$2,500 of $3,000 a month from what you put away.",
            "$4,000 a month in pensions, enough for the $3,000 that goes out.",
        ])
        plan.work = []
        plan.income[0].perYear = 36_000
        #expect(months(plan).prefix(2) == [
            "$3,000 goes out each month.", "$3,000 comes in each month, enough for the $3,000 that goes out.",
        ])
    }

    @Test func anEventInWords() throws {
        func detail(_ kind: PlanLife.Event.Kind, chance: Decimal = 1) throws -> String {
            var event = try #require(Self.life(Self.plan()).stages.last?.events.first)
            event.kind = kind
            event.chance = chance
            return LifeWords.detail(event, currency: "USD", locale: english).text
        }
        #expect(try detail(.once(-25_000)) == "$25,000 once")
        #expect(try detail(.once(150_000), chance: Decimal(8) / 10) == "$150,000 comes in once, 80% likely")
        #expect(try detail(.costStarts(400)) == "$400 a month from then")
        #expect(try detail(.costEnds(400)) == "$400 a month less to pay")
        #expect(try detail(.spendingChanges(Decimal(9) / 10)) == "To 90% of the plan's spending once you stop")
        #expect(try detail(.accountOpens(18_450)) == "You can use it from then. It holds $18,450 today")
    }

    @Test func aStripReadAloud() {
        #expect(LifeWords.strip(Self.life(Self.plan()).stages)
            == "17 years of work, 12 years on your money, 28 years with pensions")
    }

    /// Plan's row counts the years as the page it opens does.
    @Test func theYearsAddUpToThePages() {
        let stages = Self.life(Self.plan()).stages
        #expect(LifeWords.years(stages) == "17 years of work, then 40 of your own")
        #expect(LifeWords.years(Array(stages.prefix(1))) == nil)
    }

    @Test func withoutADay() {
        #expect(LifeWords.noDay(StopDayShown(day: .never)).hasPrefix("With this plan there's no date yet"))
        #expect(LifeWords.noDay(StopDayShown(isWorking: true)) == "Working out the date…")
        #expect(LifeWords.noDay(StopDayShown()).hasPrefix("The plan needs calculating"))
        #expect(StopDay.now.date(orNow: Self.start) == Self.start && StopDay.never.date(orNow: Self.start) == nil)
    }

    @Test func aMonthsAgesAndWhatsLeft() {
        #expect(LaterMonthWords.ages(stop: Self.stop, birthDate: Self.birthDate, endAge: 95) == 55...94)
        #expect(LaterMonthWords.ages(stop: "2083-01-04", birthDate: Self.birthDate, endAge: 95) == 94...94)
        let month = Self.plan().lifeMonth(on: "2048-04-12", stop: Self.stop, start: Self.start,
                                          birthDate: Self.birthDate)
        #expect(LaterMonthWords.goesOut(month, currency: "USD", locale: english).text == "In 2048, $3,000 goes out.")
        func point(_ date: CalendarDate) -> FanPoint {
            FanPoint(date: date.dateValue, p10: 1, p25: 2, p50: 3, p75: 4, p90: 5)
        }
        let points = [point("2046-12-31"), point("2047-12-31"), point("2048-12-31")]
        #expect(LaterMonthWords.point(on: "2048-04-12", in: points) == points[1])
        #expect(LaterMonthWords.point(on: "2048-04-12", in: []) == nil)
    }

    @Test func aPlanInOneLine() {
        var plan = Self.plan()
        func detail() -> String {
            PlansWords.detail(Self.life(plan), birthDate: Self.birthDate, currency: "USD", locale: english).text
        }
        #expect(detail() == "$1,000 kept a month, stops at 55")
        plan.work = []
        #expect(detail() == "Stops at 55")
        #expect(PlansWords.count(4) == "4 saved")
        #expect(PlansWords.count(1) == "Compare your plan with another")
    }
}
