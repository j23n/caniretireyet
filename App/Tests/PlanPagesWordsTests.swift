import Foundation
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// What the life strip, *A month in retirement* and *Compare Plans* say
/// (UI.md, "A month in retirement" and "Compare Plans").
@MainActor
struct PlanPagesWordsTests {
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

    @Test func whoPaysInEachPart() {
        let stages = Self.life(Self.plan()).stages
        #expect(stages.map { LifeWords.payer($0.payer) } == ["Work", "Your money", "Pension too"])
        #expect(stages.map(LifeWords.length) == ["17 years", "12 years", "28 years"])
        #expect(LifeWords.strip(stages) == "17 years of work, 12 years on your money, 28 years with pensions")
    }

    @Test func aMonthsAgesAndWhatsLeft() {
        let ages = RetirementMonthWords.ages(stop: Self.stop, birthDate: Self.birthDate, endAge: 95)
        #expect(ages == 55...94)
        #expect(RetirementMonthWords.ages(stop: "2083-01-04", birthDate: Self.birthDate, endAge: 95) == 94...94)
        // It opens once the pension is paid, or ten years in without one.
        var plan = Self.plan()
        #expect(RetirementMonthWords.first(plan, ages: ages) == 68)
        plan.pensions = []
        #expect(RetirementMonthWords.first(plan, ages: ages) == 65)
        let month = Self.plan().lifeMonth(on: "2048-04-12", stop: Self.stop, start: Self.start,
                                          birthDate: Self.birthDate)
        #expect(RetirementMonthWords.goesOut(month, currency: "USD", locale: english).text == "In 2048, $3,000 goes out.")
        func point(_ date: CalendarDate) -> FanPoint {
            FanPoint(date: date.dateValue, p10: 1, p25: 2, p50: 3, p75: 4, p90: 5)
        }
        let points = [point("2046-12-31"), point("2047-12-31"), point("2048-12-31")]
        #expect(RetirementMonthWords.point(on: "2048-04-12", in: points) == points[1])
        #expect(RetirementMonthWords.point(on: "2048-04-12", in: []) == nil)
    }

    @Test func aPlanInOneLine() {
        var plan = Self.plan()
        func detail() -> String { PlansWords.detail(Self.life(plan), currency: "USD", locale: english).text }
        #expect(detail() == "$1,000 saved a month until you stop, then $3,000 spent.")
        plan.work = []
        #expect(detail() == "$3,000 spent a month once you stop.")
        #expect(PlansWords.move(0) == "Same date")
        #expect(PlansWords.move(-4, locale: english) == "4 weeks sooner")
        #expect(PlansWords.move(161, locale: english) == "3.1 years later")
    }

    @Test func theAverageMonthSaysWhatItsFrom() {
        func note(_ month: AverageMonth, goesAlong: Bool = false) -> String {
            AverageMonthWords.note(month, goesAlong: goesAlong, amount: { "$\($0)" }, locale: english).text
        }
        let year = (0..<12).map { YearMonth("2026-01").adding(months: $0) }
        #expect(note(AverageMonth(months: year, spent: 3_000), goesAlong: true)
            == "What you spent in the 12 months to Dec 2026, a month on average. "
            + "Spending in retirement goes along, as it's the same now.")
        #expect(note(AverageMonth(months: year.filter { $0.month != 5 }, spent: 3_000, leftOut: 400))
            == "What you spent in 11 of the 12 months to Dec 2026, a month on average. Without $400 a month that "
            + "your plan counts apart, such as a cost with an end or payments on a loan.")
    }
}
