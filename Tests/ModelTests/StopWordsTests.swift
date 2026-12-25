import Foundation
import Model
import Testing

/// How long something takes, in words.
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
    }
}
