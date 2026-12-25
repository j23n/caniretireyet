import Foundation
import Glance
import Model
import Planner
import SwiftUI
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

    private func words(_ year: PlanProgressYear, current: RetirementAnswer? = nil) -> SoFarYearWords {
        SoFarYearWords(year: year, currency: .eur, birthDate: "1989-01-20", current: current, locale: english)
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

        year.answerFrom = headline("2025-12-31", age: nil)
        year.answerTo = headline("2026-09-30", age: 51, monday: "2040-02-13")
        #expect(words(year).lastMonday == SoFarYearWords.Move(title: "Your last Monday, since January",
                                                              figure: "February 13, 2040",
                                                              detail: "no date worked out then"))
    }

    /// "Now" is the date Today shows, not the last check-in's; a past year
    /// ends with what its last check-in recorded.
    @Test func theLatestYearEndsWithTodaysAnswer() throws {
        var year = try latestYear()
        year.from = "2025-12-31"
        year.year = 2026
        year.answerFrom = headline("2025-12-31", age: 52, monday: "2040-07-16")
        year.answerTo = headline("2026-09-30", age: 51, monday: "2040-02-13")
        let current = RetirementAnswer(recorded: headline("2026-10-12", age: 52, monday: "2040-10-15"),
                                       birthDate: "1989-01-20")
        year.isLatest = true
        let now = try #require(words(year, current: current).lastMonday)
        #expect(now.figure == "3 months later")
        #expect(now.detail == "July 16, 2040 then, October 15, 2040 now")
        year.isLatest = false
        let past = try #require(words(year, current: current).lastMonday)
        #expect(past.detail == "July 16, 2040 then, February 13, 2040 at the year's end")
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

    @Test func marketsAreAShareOfWhatTheYearStartedWith() throws {
        var year = try latestYear()
        year.year = 2026
        year.from = "2025-12-31"
        let share = abs((year.change.market / year.change.start).doubleValue)
        let percent = AmountFormat.percent(share, digits: 1, locale: english)
        #expect(words(year).markets?.text == "\(percent) in the year")
        // A first year starts late, so a share of it says little.
        year.from = "2026-06-30"
        #expect(words(year).markets?.text == year.marketYear?.yearWords)
    }

    /// Where the year stands, over its chart.
    @Test func theYearSaysHowFarAheadOfItsPlanItIs() throws {
        var year = try #require(try progress().years.last { $0.position != nil })
        func standing(actual: Decimal) -> String? {
            year.position = PlanBaselineComparison.Position(date: year.to, actual: actual, median: 100_000,
                                                            percentile: 50, isBelowTenth: false,
                                                            isAboveNinetieth: false)
            return PlanProgressText.standing(year, currency: .eur, locale: english)?.text
        }
        let when = year.plannedIn(locale: english)
        let plan = year.baseline?.baseline.kind == .past ? "the \(when) plan" : "\(when)'s plan"
        year.isLatest = true
        #expect(standing(actual: 100_000) == "Right on \(plan)")
        #expect(standing(actual: 103_456) == "€3,456 ahead of \(plan)")
        #expect(standing(actual: 98_800) == "€1,200 behind \(plan)")
        year.isLatest = false
        #expect(standing(actual: 100_000) == "Ended right on \(plan)")
        #expect(standing(actual: 103_456) == "Ended €3,456 ahead of \(plan)")
        year.position = nil
        #expect(PlanProgressText.standing(year, currency: .eur, locale: english) == nil)
    }

    /// A little under the median is "behind", but nothing to act on.
    @Test func onlyBehindTheMiddleHalfIsAWarning() {
        func color(actual: Decimal, percentile: Double) -> Color {
            PlanBaselineComparison.Standing.color(of: PlanBaselineComparison.Position(
                date: "2026-09-30", actual: actual, median: 100_000, percentile: percentile, isBelowTenth: false,
                isAboveNinetieth: false))
        }
        #expect(color(actual: 120_000, percentile: 80) == Palette.positive)
        #expect(color(actual: 104_000, percentile: 60) == Palette.positive)
        #expect(color(actual: Decimal(999_996) / 10, percentile: 50) == Palette.positive)
        #expect(color(actual: 95_000, percentile: 40) == Palette.ink)
        #expect(color(actual: 80_000, percentile: 15) == Palette.orangeStroke)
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

    @Test func aCheckInsRowSaysHowTheDateMoved() {
        func title(_ now: Headline?, before: Headline? = nil, notes: [String] = []) -> String {
            SoFarMonth.words(now, before: before, birthDate: "1989-01-20", notes: notes, locale: english).title
        }
        let june = headline("2026-06-30", age: 51, monday: "2040-05-14")
        let sooner = headline("2026-07-31", age: 51, monday: "2040-02-13")
        let same = headline("2026-07-31", age: 51, monday: "2040-05-14")
        #expect(title(sooner, before: june) == "3 months sooner")
        #expect(title(same, before: june) == "A quiet month")
        #expect(title(same, before: june, notes: ["markets rose 5%"]) == "The same date")
        #expect(title(june) == "Your first date")
        #expect(title(headline("2026-07-31", age: nil), before: june) == "No date works out")
        #expect(title(nil, before: june) == "Checked in")

        let words = SoFarMonth.words(sooner, before: june, birthDate: "1989-01-20", notes: ["markets rose 5%"],
                                     locale: english)
        #expect(words.detail == "February 13, 2040 · markets rose 5%")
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
        // However few lie ahead, a wide page shows at most three reached.
        let wide = MilestoneStop.all(milestones, netWorth: 100_000, lastMonday: lastMonday, most: 8, text: text)
        #expect(wide.filter { $0.kind == .reached }.count <= 3)
    }

    @Test func aFifthHasAName() {
        #expect(PlanMilestoneText.shareName(1, 5) == "A fifth")
    }
}
