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
