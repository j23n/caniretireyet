import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// What a page's second column begins with, and what it keeps.
struct SideChoiceTests {
    private let groups = [
        SideChoice.Group(id: "home", area: 5), SideChoice.Group(id: "groceries", area: 9),
        SideChoice.Group(id: "travel", area: 9), SideChoice.Group(id: "health", area: 1),
    ]

    @Test func theLargestGroupComesFirst() {
        #expect(SideChoice.group(nil, in: groups, hidesAmounts: false) == "groceries")
        // Which one is the largest is an amount given away.
        #expect(SideChoice.group(nil, in: groups, hidesAmounts: true) == "home")
        #expect(SideChoice.group(nil, in: [], hidesAmounts: false) == nil)
    }

    @Test func theGroupChosenStaysWhileItHasABlock() {
        #expect(SideChoice.group("health", in: groups, hidesAmounts: false) == "health")
        #expect(SideChoice.group("health", in: groups, hidesAmounts: true) == "health")
        #expect(SideChoice.group("no-such-group", in: groups, hidesAmounts: false) == "groceries")
    }

    @Test func theTransactionChosenStaysWhileTheListHasIt() throws {
        let library = PreviewLibrary.library
        let valuator = Valuator(library: library)
        let month = try #require(library.allLines.map(\.date.yearMonth).max())
        let lines = valuator.budgetMonth(month, in: library).lines(.all)
        let first = try #require(lines.first), last = try #require(lines.last)
        #expect(SideChoice.line(nil, in: lines) == first.id)
        #expect(SideChoice.line(last.id, in: lines) == last.id)
        #expect(SideChoice.line(last.id, in: lines.filter { $0.id != last.id }) == first.id)
        #expect(SideChoice.line(first.id, in: []) == nil)
    }
}
