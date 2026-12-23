import Foundation
import Glance
import Model
import Testing

struct RetirementCountdownTests {
    @Test func countsWholeMonths() throws {
        let countdown = try #require(RetirementCountdown(from: "2026-10-05", to: "2042-04-12"))
        #expect(countdown == RetirementCountdown(years: 15, months: 6))
        #expect(countdown.totalMonths == 186)
        // The 5th of the month isn't reached yet.
        #expect(RetirementCountdown(from: "2026-10-05", to: "2042-04-03") == RetirementCountdown(years: 15, months: 5))
        #expect(RetirementCountdown(from: "2026-10-05", to: "2042-04-05") == RetirementCountdown(years: 15, months: 6))
    }

    @Test func theEndOfAShorterMonthCounts() {
        #expect(RetirementCountdown(from: "2026-01-31", to: "2026-02-28") == RetirementCountdown(years: 0, months: 1))
        #expect(RetirementCountdown(from: "2026-01-31", to: "2026-03-30") == RetirementCountdown(years: 0, months: 1))
    }

    @Test func nothingWhenTheDateIsReached() {
        #expect(RetirementCountdown(from: "2042-04-12", to: "2042-04-12") == nil)
        #expect(RetirementCountdown(from: "2042-05-01", to: "2042-04-12") == nil)
        #expect(RetirementCountdown(from: "2042-04-01", to: "2042-04-12") == RetirementCountdown(years: 0, months: 0))
    }

    /// The Overview's headline: rounded to the nearest year from two years on.
    @Test func readsAsAHeadline() {
        #expect(RetirementCountdown(years: 15, months: 5).headlineText == "In 15 years")
        #expect(RetirementCountdown(years: 15, months: 6).headlineText == "In 16 years")
        #expect(RetirementCountdown(years: 2, months: 0).headlineText == "In 2 years")
        #expect(RetirementCountdown(years: 1, months: 6).headlineText == "In 18 months")
        #expect(RetirementCountdown(years: 0, months: 1).headlineText == "In 1 month")
        #expect(RetirementCountdown(years: 0, months: 0).headlineText == "In under a month")
    }
}

struct CheckInGlanceTests {
    let checkIn = CheckInGlance(last: "2026-09-30", next: "2026-10-31")

    @Test func countsTheDaysToTheNextCheckIn() {
        #expect(checkIn.daysUntilDue(on: "2026-10-05") == 26)
        #expect(!checkIn.isDue(on: "2026-10-05"))
        #expect(checkIn.isDue(on: "2026-10-28"))
        #expect(checkIn.isDue(on: "2026-11-02"))
        #expect(checkIn.daysUntilDue(on: "2026-11-02") == -2)
    }

    @Test func saysHowMuchOfTheMonthHasPassed() {
        #expect(abs(checkIn.elapsed(on: "2026-10-05") - 5.0 / 31) < 1e-12)
        #expect(checkIn.elapsed(on: "2026-09-01") == 0)
        #expect(checkIn.elapsed(on: "2026-12-01") == 1)
        #expect(CheckInGlance(last: nil, next: "2026-10-05").elapsed(on: "2026-10-05") == 1)
    }

    @Test func theFirstCheckInIsAlwaysDue() {
        #expect(CheckInGlance(last: nil, next: "2026-10-05").isDue(on: "2026-09-01"))
        #expect(CheckInGlance(last: nil, today: "2026-10-05").next == "2026-10-05")
    }

    @Test func aLateCheckInIsForTheDayItStartsOn() {
        #expect(checkIn.day(on: "2026-10-05") == "2026-10-31")
        #expect(checkIn.day(on: "2026-10-31") == "2026-10-31")
        // In the next month's first days, still for the month's end.
        #expect(checkIn.day(on: "2026-11-07") == "2026-10-31")
        // Later, for that day, and it covers the months missed.
        #expect(checkIn.day(on: "2026-11-08") == "2026-11-08")
        #expect(checkIn.day(on: "2026-12-23") == "2026-12-23")
        #expect(checkIn.day(on: "2027-01-03") == "2026-12-31")
        #expect(checkIn.isDue(on: "2026-12-23"))
    }

    @Test func theNextCheckInIsAMonthEndAfterTheLast() {
        // At a month's end: the next month's end.
        #expect(CheckInGlance(last: "2026-09-30", today: "2026-10-05").next == "2026-10-31")
        // A week or more before its month's end: that month's end.
        #expect(CheckInGlance(last: "2026-10-03", today: "2026-10-05").next == "2026-10-31")
        #expect(CheckInGlance(last: "2026-10-24", today: "2026-10-25").next == "2026-10-31")
        // Later in the month: the next month's end.
        #expect(CheckInGlance(last: "2026-10-25", today: "2026-10-26").next == "2026-11-30")
        #expect(CheckInGlance(last: "2026-10-25", today: "2026-10-26").last == "2026-10-25")
    }
}

struct GlanceLinkTests {
    @Test func roundTrips() throws {
        for link in GlanceLink.allCases {
            #expect(GlanceLink(url: link.url) == link)
        }
        #expect(GlanceLink.checkIn.url.absoluteString == "caniretireyet://check-in")
        #expect(GlanceLink(url: try #require(URL(string: "caniretireyet://overview"))) == .today)
        #expect(GlanceLink(stored: "overview") == .today)
        #expect(GlanceLink(stored: "check-in") == .checkIn)
        #expect(GlanceLink(stored: "elsewhere") == nil)
    }

    @Test func otherURLsAreNotLinks() throws {
        #expect(GlanceLink(url: URL(fileURLWithPath: "/tmp/statement.csv")) == nil)
        #expect(GlanceLink(url: try #require(URL(string: "caniretireyet://settings"))) == nil)
        #expect(GlanceLink(url: try #require(URL(string: "https://overview"))) == nil)
    }
}

struct GlanceTextTests {
    let english = Locale(identifier: "en_GB")

    @Test func confidenceAsAFraction() {
        #expect(GlanceText.futures(0.9) == "9 of 10")
        #expect(GlanceText.futures(0.95) == "19 of 20")
        #expect(GlanceText.futures(0.75) == "3 of 4")
        #expect(GlanceText.futures(0.873) == "87 of 100")
        // All or none: out of 10, not "2 of 2".
        #expect(GlanceText.futures(1) == "10 of 10")
        #expect(GlanceText.futures(0) == "0 of 10")
        #expect(GlanceText.futures(0.5) == "1 of 2")
    }

    @Test func dates() {
        #expect(GlanceText.month("2026-06-30", relativeTo: "2026-10-05", locale: english) == "June")
        #expect(GlanceText.month("2025-06-30", relativeTo: "2026-10-05", locale: english) == "June 2025")
        #expect(GlanceText.monthAndYear("2042-04-12", locale: english) == "April 2042")
        #expect(GlanceText.shortMonth("2026-09-30", locale: english) == "Sep")
        #expect(GlanceText.shortMonth("2026-01-31", relativeTo: "2026-10-05", locale: english) == "Jan")
        #expect(GlanceText.shortMonth("2025-01-31", relativeTo: "2026-10-05", locale: english) == "Jan 2025")
        #expect(GlanceText.shortMonthAndYear("2042-04-12", locale: english) == "Apr 2042")
        #expect(GlanceText.weekdayAndDate("2026-10-31", locale: english) == "Saturday 31 October")
    }

    @Test func whenAChangeHappened() {
        #expect(GlanceText.coveredMonth(from: "2026-08-31", to: "2026-09-30") == "2026-09-30")
        #expect(GlanceText.coveredMonth(from: "2026-07-31", to: "2026-09-15") == nil)
        #expect(GlanceText.period(from: "2026-08-31", to: "2026-09-30", relativeTo: "2026-10-08", locale: english)
            == "in September")
        #expect(GlanceText.period(from: "2025-11-30", to: "2025-12-31", relativeTo: "2026-01-05", locale: english)
            == "in December 2025")
        #expect(GlanceText.period(from: "2026-07-31", to: "2026-09-15", relativeTo: "2026-10-08", locale: english)
            == "31 Jul – 15 Sep")
        #expect(GlanceText.period(from: "2025-12-15", to: "2026-01-20", relativeTo: "2026-10-08", locale: english)
            == "15 Dec 2025 – 20 Jan")
    }
}
