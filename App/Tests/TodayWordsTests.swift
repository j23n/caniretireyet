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

    /// What's to do names the month of the check-in it opens.
    @Test func aCheckInAfterMissedMonthsIsForToday() {
        let status = CheckInSchedule.status(today: "2026-12-23", lastCheckIn: "2026-09-30")
        #expect(status.nextCheckIn == CheckInDates.suggested(today: "2026-12-23", lastCheckIn: "2026-09-30"))
        #expect(status.isDue)
        #expect(status.toDoWords(locale: english).title == "December check-in")
        #expect(status.toDoWords(locale: english).detail == "Ready, about 5 minutes")
        #expect(status.tileWords(locale: english).caption == "ready to start")
        let early = CheckInSchedule.status(today: "2026-11-02", lastCheckIn: "2026-09-30")
        #expect(early.toDoWords(locale: english).title == "October check-in")
    }

    @Test func whatsToDoSaysWhenItsDue() {
        var status = CheckInStatus(lastCheckIn: "2026-09-30", nextCheckIn: "2026-10-31", daysUntilDue: 3, isDue: true)
        #expect(status.needsYou)
        #expect(status.toDoWords(locale: english).title == "October check-in")
        #expect(status.toDoWords(locale: english).detail == "Due in 3 days, about 5 minutes")
        status.daysUntilDue = 0
        #expect(status.toDoWords(locale: english).detail == "Due today, about 5 minutes")
        status.openDate = "2026-10-31"
        #expect(status.toDoWords(locale: english).detail == "Under way")
        #expect(status.toDoWords(toGo: (2, 5), locale: english).detail == "2 of 5 accounts to go")
        #expect(status.toDoWords(toGo: (5, 5), locale: english).detail == "5 accounts to go")
        #expect(status.toDoWords(toGo: (0, 5), locale: english).detail == "Every number is in")
        // The first one is the import's.
        #expect(!CheckInStatus(nextCheckIn: "2026-10-31", daysUntilDue: 0, isDue: true).needsYou)
    }

    @Test func theCheckInTileSaysWhenItsDue() {
        let status = CheckInStatus(lastCheckIn: "2026-09-30", nextCheckIn: "2026-10-31", daysUntilDue: 7,
                                   isDue: false)
        #expect(status.tileWords(locale: english).figure == AmountFormat.shortDate("2026-10-31", locale: english))
        #expect(status.tileWords(locale: english).caption == "in 7 days, for October")
        let tomorrow = CheckInStatus(lastCheckIn: "2026-09-30", nextCheckIn: "2026-10-31", daysUntilDue: 1, isDue: true)
        #expect(tomorrow.tileWords(locale: english).caption == "tomorrow")
        let passed = CheckInStatus(lastCheckIn: "2026-09-30", nextCheckIn: "2026-10-31", daysUntilDue: -2, isDue: true)
        #expect(passed.tileWords(locale: english).caption == "ready to start")
        let open = CheckInStatus(lastCheckIn: "2026-09-30", nextCheckIn: "2026-10-31", daysUntilDue: 7,
                                 isDue: false, openDate: "2026-10-31")
        #expect(open.tileWords(locale: english).figure == "Under way")
        #expect(open.tileWords(locale: english).caption == "Continue")
    }
}
