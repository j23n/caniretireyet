import Foundation
import Glance
import Model
import Planner
import Testing
@testable import CanIRetireYet

/// So far's words (UI.md, "So far"): the year's tiles, its check-ins and the
/// milestones' stops, on the example library (``PreviewLibrary``).
@MainActor
struct SoFarTests {
    private let english = Locale(identifier: "en_US")

    private func progress() throws -> PlanProgress {
        let library = PreviewLibrary.library
        let plan = try #require(library.plans["base"])
        return PlanProgress(plan: "base", document: plan, library: library, valuator: PreviewLibrary.valuator,
                            asOf: PreviewLibrary.latestCheckIn)
    }

    private func latestYear() throws -> PlanProgressYear {
        try #require(try progress().years.last)
    }

    private func headline(_ date: CalendarDate, age: Int?, monday: CalendarDate? = nil) -> Headline {
        Headline(date: date, earliestAge: age, earliestMonday: monday, engine: "test", planHash: "")
    }

    private func words(_ year: PlanProgressYear) -> SoFarYearWords {
        SoFarYearWords(year: year, currency: .eur, birthDate: "1989-01-20", locale: english)
    }

    // MARK: Tiles

    @Test func theDateMovesSinceJanuary() throws {
        var year = try latestYear()
        year.from = "2025-12-31"
        year.year = 2026
        year.answerFrom = headline("2025-12-31", age: 52, monday: "2040-07-16")
        year.answerTo = headline("2026-09-30", age: 51, monday: "2040-02-13")
        let move = try #require(words(year).lastMonday)
        #expect(move.title == "Your last Monday, since January")
        #expect(move.figure == "5 months sooner")
        #expect(move.detail == "July 16, 2040 then, February 13, 2040 now")

        year.answerTo = headline("2026-09-30", age: 52, monday: "2040-07-16")
        #expect(words(year).lastMonday?.figure == "The same")
        year.answerTo = headline("2026-09-30", age: nil)
        #expect(words(year).lastMonday?.figure == "No date works out")
        year.answerTo = nil
        #expect(words(year).lastMonday == nil)
    }

    @Test func aFirstAnswerHasNothingToCompareWith() throws {
        var year = try latestYear()
        year.answerFrom = nil
        year.answerTo = headline("2026-09-30", age: 51, monday: "2040-02-13")
        #expect(words(year).lastMonday == SoFarYearWords.Move(title: "Your last Monday", figure: "February 13, 2040",
                                                              detail: "your first answer"))
    }

    @Test func savedSaysHowMuchOfThePay() throws {
        let year = try latestYear()
        let rate = try #require(year.pay?.rate)
        let percent = AmountFormat.percent(rate, digits: 0, locale: english)
        #expect(words(year).saved?.text.hasPrefix("\(percent) of your pay") == true)
    }

    // MARK: Month by month

    @Test func everyCheckInHasARowNewestFirst() throws {
        let library = PreviewLibrary.library
        let cards = PlanProgressTimeline(try progress(), text: PlanMilestoneText(currency: .eur, locale: english)).cards
        for card in cards {
            let rows = SoFarMonth.all(card, headlines: library.headlines(for: "base"),
                                      birthDate: library.settings.person?.birthDate, valuator: PreviewLibrary.valuator,
                                      locale: english)
            #expect(rows.count == PlanYearCheckIn.rows(of: card.year, valuator: PreviewLibrary.valuator).count)
            #expect(rows.map(\.date) == rows.map(\.date).sorted(by: >))
            #expect(rows.allSatisfy { !$0.title.isEmpty })
            // What the check-ins changed is what the year did.
            if let last = rows.first, last.date == card.year.to {
                #expect(rows.reduce(Decimal(0)) { $0 + $1.change } == card.year.change.change)
            }
        }
    }

    // MARK: Milestones

    @Test func theStopsRunFromReachedToTheLastMonday() throws {
        let library = PreviewLibrary.library
        let plan = try #require(library.plans["base"])
        let progress = try progress()
        let milestones = PlanMilestones(plan: plan, library: library, valuator: PreviewLibrary.valuator,
                                        asOf: PreviewLibrary.latestCheckIn, results: nil, reached: progress.reached)
        try #require(!milestones.reached.isEmpty)
        let text = PlanMilestoneText(currency: .eur, locale: english)
        let lastMonday = LastMonday(date: "2040-02-13", age: 51, confidence: 0.9)
        let all = MilestoneStop.all(milestones, netWorth: 100_000, lastMonday: lastMonday, text: text)
        #expect(all.filter { $0.kind == .reached }.count == milestones.reached.count)
        #expect(all.filter { $0.kind == .now }.count == 1)
        #expect(all.filter { $0.kind == .lastMonday }.map(\.detail) == ["at 51"])
        #expect(Set(all.map(\.id)).count == all.count)

        let few = MilestoneStop.all(milestones, netWorth: 100_000, lastMonday: lastMonday, most: 3, text: text)
        #expect(few.map(\.kind) == [.reached, .now, .lastMonday])
        #expect(few.first?.id == all.last { $0.kind == .reached }?.id)
    }

    @Test func aFifthHasAName() {
        #expect(PlanMilestoneText.shareName(1, 5) == "A fifth")
    }
}
