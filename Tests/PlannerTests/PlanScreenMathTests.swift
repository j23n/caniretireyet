import Foundation
import Model
import Planner
import Testing
import TestSupport
import Tracker

/// The plan screen's math (UI.md, "Plan"), on the example library's base
/// plan (born 12 April 1988, retiring at 55, two pensions from 67, an
/// inheritance at 62 and a car in 2031): the chapters, their money and
/// events, the strip's scale, the what-if sliders, the target mix and
/// whether you're on track.
struct PlanScreenMathTests {
    let library: Library
    let valuator: Valuator
    let plan: PlanDocument
    private let today: CalendarDate = "2026-10-14"
    private let birthDate: CalendarDate = "1988-04-12"

    init() throws {
        library = try Fixtures.exampleLibrary()
        valuator = Valuator(library: library)
        plan = try #require(library.plans["base"])
    }

    private func chapters(recordedAge: Int? = nil) throws -> PlanChaptersModel {
        try #require(PlanChaptersModel(plan: plan, library: library, results: nil,
                                       recordedAge: recordedAge, today: today))
    }

    // MARK: Chapters

    /// A work phase added in a working chapter starts on a day no phase
    /// starts, so adding it leaves no overlap: in the Self-employed chapter,
    /// which starts the day that phase does, it starts in the middle year.
    @Test func aWorkPhaseAddedInAChapterOverlapsNothing() throws {
        let model = try chapters()
        let working = model.chapters.chapters.filter { !$0.isRetired }
        #expect(working.count >= 2)
        for chapter in working {
            let from = model.newWorkPhaseStart(in: chapter)
            #expect(!plan.work.map(\.from).contains(from))
            var added = plan
            added.work = plan.work(adding: WorkPhase(from: from, until: .retirement, netIncome: 1))
            #expect(added.overlappingWork.isEmpty)
        }
    }

    /// While the plan stops as early as it can, work stops on the answer's
    /// Monday, before the birthday its age is reached on, and every age and
    /// amount beside that day goes by it.
    @Test func theChaptersNameTheAgeOnTheDayYouStop() throws {
        var earliest = plan
        earliest.retirement.age = .earliest
        func model(monday: CalendarDate?, plan: PlanDocument) throws -> PlanChaptersModel {
            let answer = RetirementAnswer(confidence: 0.9, earliestAge: 55, earliestDate: "2043-04-12",
                                          earliestMonday: monday)
            let results = PlanResults.made(start: today, answer: answer)
            return try #require(PlanChaptersModel(plan: plan, library: library, results: results, today: today))
        }
        let early = try model(monday: "2042-11-10", plan: earliest)
        let retired = try #require(early.chapters.chapters.firstIndex { $0.isRetired })
        #expect(early.stopDay == "2042-11-10")
        #expect(early.stopAge == 54)
        #expect(early.stopYear == 2042)
        #expect(early.retirementAge == 55)
        #expect(early.startAge(ofChapterAt: retired) == 54)
        #expect(early.startYear(ofChapterAt: retired) == 2042)
        #expect(early.agesAroundStop == (54, 55))
        // On the birthday or after it, before results have a day, at an age
        // set in the plan, it's the age itself.
        let after = try model(monday: "2043-04-13", plan: earliest)
        #expect(after.agesAroundStop == (55, 56))
        #expect(try model(monday: nil, plan: earliest).agesAroundStop == (54, 56))
        for other in [after, try model(monday: nil, plan: earliest),
                      try model(monday: "2042-11-10", plan: plan)] {
            #expect(other.stopAge == 55)
            #expect(other.stopYear == 2043)
            #expect(other.startAge(ofChapterAt: retired) == 55)
            #expect(other.startYear(ofChapterAt: retired) == 2043)
        }
    }

    /// A day outside the chapters beside it, such as one just after a
    /// birthday at the year's end, never ends a chapter before it starts.
    @Test func noChapterEndsBeforeItStarts() throws {
        var library = library
        library.settings.person?.birthDate = "1988-12-29"
        var plan = plan
        plan.retirement.age = .earliest
        plan.pensions = [PlanPension(name: "Pension", fromAge: 56, perYear: 12_000)]
        plan.work = [WorkPhase(from: "2024-01-01", until: .date("2041-12-31"), netIncome: 48_000),
                     WorkPhase(from: "2042-01-01", until: .retirement, netIncome: 24_000)]
        for monday: CalendarDate in ["2044-01-04", "2040-12-03", "2043-12-28"] {
            let answer = RetirementAnswer(confidence: 0.9, earliestAge: 55, earliestDate: "2043-12-29",
                                          earliestMonday: monday)
            let model = try #require(PlanChaptersModel(plan: plan, library: library,
                                                       results: .made(start: today, answer: answer), today: today))
            let all = model.chapters.chapters.indices
            #expect(model.stopDay == monday)
            for index in all.dropFirst() {
                #expect(model.startYear(ofChapterAt: index - 1) <= model.startYear(ofChapterAt: index))
                #expect(model.startAge(ofChapterAt: index - 1) <= model.startAge(ofChapterAt: index))
                #expect(model.startYear(ofChapterAt: index) <= model.chapters.chapters[index].years.upperBound)
            }
        }
    }

    /// The money when you stop is the futures' at the nearest year's end.
    @Test func theMoneyWhenYouStopIsTheNearestYearEnd() throws {
        let points = (2041...2044).map { year in
            FanPoint(date: PlanChaptersModel.lastDay(of: year).dateValue, p10: 1, p25: 2, p50: Double(year), p75: 4,
                     p90: 5)
        }
        let results = PlanResults.made(start: today, portfolio: points)
        #expect(results.money(nearest: "2043-04-12")?.p50 == 2042)
        #expect(results.money(nearest: "2043-11-09")?.p50 == 2043)
        #expect(PlanResults.made(start: today).money(nearest: "2043-04-12") == nil)
    }

    @Test func theChaptersAreCutAtTheAgeChosenFirst() throws {
        #expect(try chapters().ageSource == .plan)
        #expect(try chapters().retirementAge == 55)
        var earliest = plan
        earliest.retirement.age = .earliest
        func cut(results: Int? = nil, recorded: Int?) -> PlanChaptersModel.AgeSource {
            PlanChaptersModel.retirementAge(plan: earliest, resultsAge: results, recordedAge: recorded,
                                            currentAge: 38).1
        }
        #expect(cut(recorded: 53) == .recorded)
        #expect(cut(results: 52, recorded: 53) == .results)
        #expect(cut(recorded: nil) == .assumed)
        #expect(PlanChaptersModel.retirementAge(plan: earliest, resultsAge: nil, recordedAge: nil,
                                                currentAge: 38).0 == PlanChaptersModel.assumedAge)
    }

    @Test func eachChapterRunsFromTheEndOfTheYearBeforeIt() throws {
        let model = try chapters()
        let all = model.chapters.chapters
        #expect(all.count > 1)
        for index in all.indices {
            let dates = model.dates(ofChapterAt: index)
            #expect(dates.upperBound == PlanChaptersModel.lastDay(of: all[index].years.upperBound).dateValue)
            if index > 0 {
                #expect(dates.lowerBound == PlanChaptersModel.lastDay(of: all[index].years.lowerBound - 1).dateValue)
            }
        }
        #expect(model.dates(ofChapterAt: 0).lowerBound == model.start.dateValue)
        #expect(model.halfYears(ofChapterAt: 0).truncatingRemainder(dividingBy: 0.5) == 0)
        #expect(model.hasPensions)
        #expect(model.outcomes.isEmpty)
    }

    @Test func eventsFallInsideTheirChapter() throws {
        let model = try chapters()
        var kinds: [PlanChapterEvent.Kind] = []
        for index in model.chapters.chapters.indices {
            let dates = model.dates(ofChapterAt: index)
            let events = model.events(inChapterAt: index, birthDate: birthDate)
            #expect(events.map(\.date) == events.map(\.date).sorted())
            #expect(events.allSatisfy { dates.contains($0.date) })
            kinds += events.map(\.kind)
            for tick in model.ageTicks(inChapterAt: index, birthDate: birthDate) {
                #expect(tick.age % 5 == 0)
                #expect(dates.contains(tick.date))
            }
        }
        // The car in 2031 and the inheritance at 62.
        #expect(kinds.contains(.event(1)))
        #expect(kinds.contains(.event(0)))
        #expect(PlanChaptersModel.birthday(birthDate, age: 62) == CalendarDate("2050-04-12").dateValue)
    }

    // MARK: A chapter's money

    @Test func pensionsAndIncomeArePaidFromTheYearTheyStart() {
        // Both pensions from 67, in 2055.
        #expect(PlanChapterMoney.pensionsPaid(at: 2054, plan: plan, birthYear: 1988) == 0)
        #expect(PlanChapterMoney.pensionsPaid(at: 2055, plan: plan, birthYear: 1988) == 18_800)
        var withIncome = plan
        withIncome.income = [PlanIncome(from: .retirement, untilAge: 60, perYear: 12_000)]
        #expect(PlanChapterMoney.otherIncomePaid(at: 2042, retirementYear: 2043, plan: withIncome,
                                                 birthYear: 1988) == 0)
        #expect(PlanChapterMoney.otherIncomePaid(at: 2043, retirementYear: 2043, plan: withIncome,
                                                 birthYear: 1988) == 12_000)
        // Stopped at 60, in 2048.
        #expect(PlanChapterMoney.otherIncomePaid(at: 2048, retirementYear: 2043, plan: withIncome,
                                                 birthYear: 1988) == 0)
    }

    /// The tax a month is the median run's average over a chapter's retired
    /// years, not its first year's: the tax grows as the gain share of
    /// what's sold does.
    @Test func theTaxAMonthIsTheChaptersAverage() throws {
        let all = try chapters().chapters.chapters
        // Retiring at 55 in 2043, both pensions from 67 in 2055.
        let bridge = try #require(all.first { $0.kind == .bridge })
        #expect(bridge.years == 2043...2054)
        #expect(bridge.items.contains(.retirement))
        let pensions = try #require(all.first { $0.kind == .pensions })
        #expect(pensions.years.lowerBound == 2055)

        func tax(_ year: Int, _ amount: Double, _ source: String = "Tax on investments") -> IncomeSegment {
            IncomeSegment(year: year, source: source, amount: amount, color: .series(0))
        }
        // The retirement year pays a lot, and is left out; then 1.200 € more
        // tax each year from 2044 to 2053, wealth tax in 2050, none in 2054.
        var results = PlanResults.made(start: today)
        results.spending = (2043...2056).map { YearValue(year: $0, value: 36_000) }
        results.taxes = [tax(2043, 13_200)]
        results.taxes += (2044...2053).map { year in tax(year, Double(year - 2043) * 1_200) }
        results.taxes += [tax(2050, 1_320, "Wealth tax"), tax(2055, 2_400), tax(2056, 2_400)]
        // 67.320 € over the 11 years from 2044 to 2054, against 100 € a month
        // in 2044 alone.
        #expect(PlanChapterMoney.monthlyTax(in: bridge, results: results) == 510)
        // A chapter that starts after retirement counts its first year.
        #expect(PlanChapterMoney.monthlyTax(in: pensions, results: results) == 200)

        // Run out in 2054: the results keep the year the run fails in, with
        // its spending and no tax (`Simulator.fail`), so it counts as a year
        // without tax; the years after it aren't counted.
        var ranOut = results
        ranOut.spending.removeAll { $0.year >= 2055 }
        #expect(PlanChapterMoney.monthlyTax(in: bridge, results: ranOut) == 510)
        #expect(PlanChapterMoney.monthlyTax(in: pensions, results: ranOut) == nil)
        #expect(PlanChapterMoney.monthlyTax(in: bridge, results: nil) == nil)
    }

    // MARK: The strip's scale

    @Test func theStripScaleFitsTheValuesOnRoundSteps() throws {
        let scale = try #require(PlanStripScale(values: [210_000, 260_000, 300_000]))
        #expect(scale.domain.lowerBound <= 210_000)
        #expect(scale.domain.upperBound >= 300_000)
        #expect(scale.ticks.first == scale.domain.lowerBound)
        #expect(zip(scale.ticks, scale.ticks.dropFirst()).allSatisfy { abs($1 - $0 - scale.step) < 1e-6 })
        #expect([1.0, 2, 5].contains(scale.step / pow(10, log10(scale.step).rounded(.down))))
        // Never below zero when no value is.
        #expect(try #require(PlanStripScale(values: [0, 1_000])).domain.lowerBound == 0)
        #expect(PlanStripScale(values: [.nan]) == nil)
    }

    @Test func aWindowOfWholeCardsSpansThemAll() {
        let window = PlanStripWindow(wholeCards: [2, 3, 4])
        #expect(window.cards[2] == 0...1)
        #expect(window.cards[4] == 2...3)
        #expect(window.onScreen == 0...3)
    }

    // MARK: What if

    private func levers(_ saved: PlanDocument, _ draft: PlanDocument? = nil, start: CalendarDate = "2026-06-30")
        -> PlanLevers {
        PlanLevers(saved: saved, draft: draft ?? saved, start: start)
    }

    @Test func aLeverBackAtThePlansValueLeavesThePlanAsItIs() {
        let model = levers(plan)
        #expect(model.plannedRetirementAge == 55)
        #expect(model.value(.spending) == 3_000)
        let moved = model.setting(.spending, to: 3_520)
        // Snapped to 50 a month, kept a year.
        #expect(moved.spending.retired == 42_000)
        #expect(levers(plan, moved).isChanged(.spending) && levers(plan, moved).value(.spending) == 3_500)
        #expect(levers(plan, moved).setting(.spending, to: 3_010) == plan)
        #expect(model.setting(.retirementAge, to: 55.3) == plan)
        let later = model.setting(.retirementAge, to: 57)
        #expect(later.retirement.age == .age(57) && levers(plan, later).value(.retirementAge) == 57)
        let own = model.planned(.takeHome)
        #expect(model.setting(.takeHome, to: own + 20) == plan)
        #expect(levers(plan, model.setting(.takeHome, to: own + 520)).value(.takeHome) == own + 500)
    }

    /// Leave now and a job later, with a year off kept: the lever is the
    /// job's pay, and the phases that pay nothing stay so.
    @Test func phasesWithoutPayStayOutOfTheTakeHomeLever() {
        var plan = plan
        plan.work = [
            WorkPhase(name: "Leave", from: "2026-01-01", until: .date("2027-12-31"), netIncome: 0),
            WorkPhase(name: "Employee", from: "2028-01-01", until: .date("2031-12-31"), netIncome: 12_000),
            WorkPhase(name: "A year off", from: "2032-01-01", until: .date("2032-12-31"), netIncome: 0),
            WorkPhase(name: "Employee", from: "2033-01-01", until: .retirement, netIncome: 60_000),
        ]
        let model = levers(plan)
        #expect(model.plannedTakeHome == [1_000, 5_000])
        let more = model.setting(.takeHome, to: 1_500)
        #expect(more.work.map(\.netIncome) == [0, 18_000, 0, 66_000])
        #expect(levers(plan, more).value(.takeHome) == 1_500)
        #expect(levers(plan, more).changes == [.takeHome(from: 1_000, to: 1_500)])
        // Down to nothing, it's still the same phase's.
        let none = levers(plan, more).setting(.takeHome, to: 0)
        #expect(none.work.map(\.netIncome) == [0, 0, 0, 48_000])
        #expect(levers(plan, none).value(.takeHome) == 0)
        #expect(levers(plan, none).isChanged(.takeHome))
        #expect(levers(plan, none).undoing(.takeHome(from: 1_000, to: 0)) == plan)
        // Nothing to move without any pay.
        plan.work.removeAll { $0.netIncome != 0 }
        #expect(!levers(plan).isAvailable(.takeHome))
    }

    @Test func takeHomePayMovesEveryWorkPhaseWithPay() {
        var plan = plan
        plan.work = [
            WorkPhase(name: "Employee", from: "2026-01-01", until: .date("2030-12-31"), netIncome: 50_400),
            WorkPhase(name: "Self-employed", from: "2031-01-01", until: .retirement, netIncome: 60_000),
            WorkPhase(name: "Sabbatical", from: "2032-01-01", until: .retirement, netIncome: nil),
            WorkPhase(name: "A year off", from: "2033-01-01", until: .date("2033-12-31"), netIncome: 0),
        ]
        let model = levers(plan)
        #expect(model.plannedTakeHome == [4_200, 5_000])
        #expect(model.isAvailable(.takeHome))
        // Half the highest pay either way, in hundreds.
        #expect(model.range(.takeHome) == 1_700...6_700)
        let more = model.setting(.takeHome, to: 4_700)
        #expect(more.work.map(\.netIncome) == [56_400, 66_000, nil, 0])
        #expect(levers(plan, more).setting(.takeHome, to: 4_200) == plan)
        // Never below zero, and back again.
        let less = plan.changingTakeHome(by: -4_500, start: "2026-06-30")
        #expect(less.work.map(\.netIncome) == [0, 6_000, nil, 0])
        // A phase that ended before the plan starts keeps its pay.
        let later = levers(plan, start: "2031-06-30")
        #expect(later.plannedTakeHome == [5_000])
        #expect(later.setting(.takeHome, to: 5_500).work.map(\.netIncome) == [50_400, 66_000, nil, 0])
        // A pay from an earlier year is raised first.
        plan.work = [WorkPhase(from: "2025-01-01", until: .retirement, netIncome: 40_000, netIncomeYear: 2025,
                               realGrowth: d("0.02"))]
        let raised = plan.changingTakeHome(by: 100, start: "2026-06-30").work[0]
        #expect(raised.netIncome == 42_000 && raised.netIncomeYear == 2026)
        #expect(levers(plan).plannedTakeHome == [3_400])
        plan.work = [WorkPhase(from: "2020-01-01", until: .date("2024-12-31"), netIncome: 50_400)]
        #expect(!levers(plan).isAvailable(.takeHome))
        plan.work = []
        #expect(!levers(plan).isAvailable(.takeHome))
    }

    @Test func aSmallPayIsNeverBelowZeroOnItsLever() {
        var plan = plan
        plan.work = [WorkPhase(from: "2026-01-01", until: .retirement, netIncome: 5_100)]
        #expect(levers(plan).range(.takeHome) == 25...1_425)
    }

    // MARK: Target mix

    @Test func wholePercentagesAddUpToAHundred() {
        let mix = PlanTargetMixModel.wholePercentages([.equity: 2, .bonds: 1, .cash: 0])
        #expect(mix.total == 1)
        #expect(mix.shares[.equity] == Decimal(string: "0.67"))
        #expect(mix.shares[.bonds] == Decimal(string: "0.33"))
        #expect(mix.shares[.cash] == nil)
        #expect(PlanTargetMixModel.wholePercentages([:]).shares.isEmpty)
    }

    @Test func theStandardClassesComeFirst() throws {
        let model = PlanTargetMixModel(plan: plan, library: library, today: today)
        #expect(Array(model.rows.map(\.assetClass).prefix(6)) == PlanTargetMixModel.standardClasses)
        #expect(model.currentAge == 38)
        #expect(model.retirementAge == 55)
        let step = PlanTargetMixModel.newStep(in: plan, currentAge: 38)
        #expect(step.fromAge == .retirement)
    }

    // MARK: On track

    @Test func onTrackMeasuresTheLatestCheckInAgainstItsYearsBaseline() throws {
        let onTrack = PlanOnTrack(plan: plan, library: library, valuator: valuator, asOf: "2026-09-30",
                                  results: nil, canRetireNow: false)
        #expect(onTrack.checkIn == "2026-09-30")
        #expect(onTrack.baseline?.baseline.kind == .yearly)
        #expect(onTrack.position == PlanProgressYear.latestPosition(for: "base", library: library,
                                                                    valuator: valuator, asOf: "2026-09-30"))
        // Retiring now: no coast age to show.
        let now = PlanOnTrack(plan: plan, library: library, valuator: valuator, asOf: "2026-09-30",
                              results: nil, canRetireNow: true)
        #expect(now.coastAge == nil)
    }
}
