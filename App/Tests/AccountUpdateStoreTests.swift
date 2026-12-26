import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Answering an account's update and taking it back (UI.md, "Update"), on
/// the US example library.
@MainActor
struct AccountUpdateStoreTests {
    private let today = CalendarDate.today()

    private func model() async -> AppModel {
        let model = AppModel.preview(PreviewLibrary.us, defaults: "account-update-tests")
        await model.start()
        return model
    }

    @Test func anAnswerShowsTodayAndUndoTakesItBack() async throws {
        let model = await model()
        let before = model.library.library
        try model.updates.recordNoTransactions(of: "brokerage", on: today)
        try model.updates.recordBalance(31000, change: 200, of: "savings", on: today)
        try model.updates.askAgain(about: "401k", on: today)
        #expect(model.updates.done(on: today).map(\.account) == ["brokerage", "savings", "401k"])
        #expect(model.updates.done(on: today).map(\.isWaiting) == [false, false, true])
        #expect(model.library.valuator.upToDateThrough(of: "brokerage", on: today) == today)
        #expect(model.library.valuator.upToDateThrough(of: "savings", on: today) == today)
        // An update isn't a check-in.
        #expect(model.library.library.checkInDates == before.checkInDates)
        #expect(model.updates.done(on: today.adding(days: 1)).isEmpty)

        for done in model.updates.done(on: today) { try model.updates.undo(done) }
        #expect(model.updates.done(on: today).isEmpty)
        let after = model.library.library
        #expect(after.accounts == before.accounts)
        // A month left empty stays in memory, but has no file.
        #expect(after.months.compactMapValues(\.written) == before.months.compactMapValues(\.written))
    }

    @Test func whatIsUpdatedLeavesWhatsToDo() async throws {
        let model = await model()
        func old() -> [AccountID] {
            TodayAttention.items(library: model.library.library, valuator: model.library.valuator, on: today,
                                 stalenessThreshold: 0)
                .compactMap { if case .update(let id) = $0.target { id } else { nil } }
        }
        #expect(old().contains("savings") && old().contains("401k"))
        try model.updates.recordBalance(31000, change: 200, of: "savings", on: today)
        try model.updates.askAgain(about: "401k", on: today)
        #expect(!old().contains("savings") && !old().contains("401k"))
    }
}
