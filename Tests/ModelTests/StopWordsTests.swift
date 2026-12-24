import Foundation
import Model
import Testing

/// How long something takes and how far away a day is, in words.
struct StopWordsTests {
    @Test func timesInWords() {
        let english = Locale(identifier: "en_US")
        #expect(StopWords.length(ofWeeks: 1, locale: english) == "1 week")
        #expect(StopWords.length(ofWeeks: 8, short: true, locale: english) == "8\u{a0}wk")
        #expect(StopWords.length(ofWeeks: 100, locale: english) == "23 months")
        #expect(StopWords.length(ofWeeks: 100, short: true, locale: english) == "23\u{a0}mo")
        #expect(StopWords.length(ofWeeks: 250, locale: english) == "4.8 years")
        #expect(StopWords.length(ofWeeks: 250, short: true, locale: Locale(identifier: "it_IT")) == "4,8\u{a0}yr")
        #expect(StopWords.length(ofWeeks: 209, locale: english) == "4 years")
        #expect(StopWords.wait(until: "2044-03-21", from: "2026-11-30", birthDate: "1988-04-12")
                == "In 17 years, at 55")
        #expect(StopWords.wait(until: "2027-08-02", from: "2026-11-30", birthDate: "1988-04-12")
                == "In 8 months, at 39")
        #expect(StopWords.wait(until: "2026-12-07", from: "2026-11-30", birthDate: nil) == "In 1 week")
        #expect(StopWords.wait(until: "2026-11-30", from: "2026-11-30", birthDate: nil) == nil)
    }
}
