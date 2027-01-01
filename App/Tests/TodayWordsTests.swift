import Foundation
import Glance
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// Today's words (UI.md, "Today"): the line under the date, how the date
/// moved, what moved it, and what's coming up.
struct TodayWordsTests {
    private let english = Locale(identifier: "en_US")

    @Test func theDuskSaysHowFarAway() {
        let lastMonday = LastMonday(date: "2051-04-03", age: 63, confidence: 0.9)
        #expect(TodayText.ageAndFutures(lastMonday) == "At 63 · in 9 of 10 futures")
        // 24 years and 5 months away: rounded to the nearest year.
        #expect(TodayText.away(lastMonday, today: "2026-10-24") == "about 24 years from now")
        // 24 years and 6 months away reads 25.
        #expect(TodayText.away(lastMonday, today: "2026-10-03") == "about 25 years from now")
        #expect(TodayText.away(lastMonday, today: "2050-10-01") == "6 months from now")
        #expect(TodayText.away(lastMonday, today: "2051-05-01") == nil)
    }

    @Test func whatMovedNamesTheMonthItCovers() {
        #expect(TodayText.payTitle(from: "2026-08-31", to: "2026-09-30", today: "2026-10-24",
                                   locale: english) == "Your pay in September")
        #expect(TodayText.netWorthMovedTitle(from: "2026-08-31", to: "2026-09-30", today: "2026-10-24",
                                             locale: english) == "Your net worth in September")
        #expect(TodayText.payTitle(from: "2026-08-15", to: "2026-09-30", today: "2026-10-24",
                                   locale: english).hasPrefix("Your pay since "))
        #expect(TodayText.whatChangedTitle(from: "2026-08-31", to: "2026-09-30", today: "2026-10-24",
                                           locale: english) == "What changed in September")
    }
}
