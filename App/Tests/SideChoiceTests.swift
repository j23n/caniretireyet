import Foundation
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// What a page's second column begins with, and what it keeps.
struct SideChoiceTests {
    @Test func theLargestGroupComesFirst() throws {
        let library = PreviewLibrary.library
        let spending = try #require(library.plans.values.first { !$0.spending.lines.isEmpty }).spending
        let shown = try #require(SideChoice.group(nil, in: spending, hidesAmounts: false))
        let largest = spending.groups.map { spending.amount(of: $0, .working) }.max()
        #expect(spending.amount(of: shown, .working) == largest)
        // Which one is the largest is an amount given away.
        #expect(SideChoice.group(nil, in: spending, hidesAmounts: true) == spending.groups.first)
    }

    @Test func theGroupChosenStaysWhileThePlanHasIt() throws {
        let library = PreviewLibrary.library
        let spending = try #require(library.plans.values.first { !$0.spending.lines.isEmpty }).spending
        let last = try #require(spending.groups.last)
        #expect(SideChoice.group(last, in: spending, hidesAmounts: false) == last)
        #expect(SideChoice.group(last, in: spending, hidesAmounts: true) == last)
        let other = SideChoice.group("no-such-group", in: spending, hidesAmounts: false)
        #expect(other == SideChoice.group(nil, in: spending, hidesAmounts: false))
        var total = spending
        total.lines = []
        #expect(SideChoice.group(nil, in: total, hidesAmounts: false) == nil)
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
