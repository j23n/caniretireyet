import Foundation
import Glance
import Model
import Testing

struct SpendingTimeTests {
    /// 36.525 a year is 100 a day.
    let spending: Decimal = 36525

    @Test func picksTheLargestUnitItIsAtLeastOneOf() throws {
        #expect(try #require(SpendingTime(amount: 300, yearlySpending: spending)).text == "about 3 days")
        #expect(try #require(SpendingTime(amount: 1750, yearlySpending: spending)).text == "about 2½ weeks")
        #expect(try #require(SpendingTime(amount: 3044, yearlySpending: spending)).text == "about a month")
        #expect(try #require(SpendingTime(amount: 24350, yearlySpending: spending)).text == "about 8 months")
        #expect(try #require(SpendingTime(amount: 36525, yearlySpending: spending)).text == "about a year")
        #expect(try #require(SpendingTime(amount: 91312, yearlySpending: spending)).text == "about 2½ years")
    }

    @Test func roundsToHalvesBelowFourAndWholeFromThere() throws {
        #expect(try #require(SpendingTime(days: 3.3)).text == "about 3½ days")
        #expect(try #require(SpendingTime(days: 3.8)).text == "about 4 days")
        #expect(try #require(SpendingTime(days: 0.6)).text == "about half a day")
        // 30 days is under a month: about 4 weeks.
        #expect(try #require(SpendingTime(days: 30)).text == "about 4 weeks")
        #expect(try #require(SpendingTime(days: 200)).text == "about 7 months")
    }

    @Test func nothingWithoutAmountOrSpending() {
        #expect(SpendingTime(amount: 0, yearlySpending: spending) == nil)
        #expect(SpendingTime(amount: -500, yearlySpending: spending) == nil)
        #expect(SpendingTime(amount: 500, yearlySpending: 0) == nil)
        #expect(SpendingTime(amount: 10, yearlySpending: spending) == nil)
    }
}
