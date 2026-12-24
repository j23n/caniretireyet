import Foundation
import Glance
import Model
import Testing

struct LastMondayTests {
    let english = Locale(identifier: "en_GB")

    @Test func isTheMondayOnOrBeforeTheEarliestDate() throws {
        // 3 April 2051 is a Monday; 5 April a Wednesday.
        let onMonday = try #require(LastMonday(RetirementAnswer(confidence: 0.9, earliestAge: 63,
                                                                earliestDate: "2051-04-03")))
        #expect(onMonday == LastMonday(date: "2051-04-03", age: 63, confidence: 0.9))
        let midweek = try #require(LastMonday(RetirementAnswer(confidence: 0.9, earliestAge: 63,
                                                               earliestDate: "2051-04-05")))
        #expect(midweek.date == "2051-04-03")
    }

    @Test func isTheFirstMondayYouCouldStopOnWithYourAgeThen() throws {
        func lastMonday(_ monday: CalendarDate) throws -> LastMonday {
            try #require(LastMonday(RetirementAnswer(confidence: 0.9, earliestAge: 52, earliestDate: "2050-06-22",
                                                     earliestMonday: monday)))
        }
        // Weeks before the birthday the earliest age is reached on.
        #expect(try lastMonday("2050-04-18") == LastMonday(date: "2050-04-18", age: 51, confidence: 0.9))
        #expect(try lastMonday("2050-06-27").age == 52)
        // The exact search can find a birthday later than the scan's.
        #expect(try lastMonday("2051-07-03").age == 53)
        #expect(try lastMonday("2049-05-31").age == 50)
    }

    @Test func noneWithoutAnAgeOrWhenYouCouldStopToday() {
        #expect(LastMonday(RetirementAnswer(confidence: 0.9)) == nil)
        #expect(LastMonday(RetirementAnswer(confidence: 0.9, earliestAge: 63)) == nil)
        var now = RetirementAnswer(confidence: 0.9, earliestAge: 38, earliestDate: "2026-10-31")
        now.canRetireNow = true
        #expect(LastMonday(now) == nil)
    }

    @Test func readsAsADate() throws {
        let lastMonday = LastMonday(date: "2051-03-27", age: 63, confidence: 0.9)
        #expect(GlanceText.lastMonday(lastMonday.date, locale: english) == "27 March 2051")
        #expect(GlanceText.shortLastMonday(lastMonday.date, locale: english) == "27 Mar 2051")
    }
}
