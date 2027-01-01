import Foundation
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// A check-in from its missing numbers to its save (UI.md, "Check-in"), on the
/// example library.
@MainActor
struct CheckInStoreTests {
    private func app(_ name: String, outlook: StopDay = .monday("2048-04-06")) -> (AppModel, CheckInStore) {
        let model = AppModel.preview(defaults: "check-in-store-\(name)")
        model.preferences.fetchPricesOnCheckIn = false
        let store = CheckInStore(library: model.library, prices: model.prices, plans: model.plans,
                                 preferences: model.preferences, find: { _, _, _, _ in outlook })
        return (model, store)
    }

    private var nextDate: CalendarDate { PreviewLibrary.latestCheckIn.adding(days: 1).endOfMonth }

    /// The example library's numbers, each as it was.
    private func record(_ missing: MissingNumber, in store: CheckInStore) async throws {
        try await store.record(TypedNumber(worth: missing.worth), for: missing)
    }

    @Test func itOpensWithTheNumbersThatAreMissing() throws {
        let (_, store) = app("opens")
        store.begin(on: nextDate)
        let missing = try #require(store.missing)
        #expect(!missing.isEmpty)
        #expect(!store.canSave)
        #expect(store.toGo?.left == missing.count)
        // Your date isn't worked out from half of them.
        store.updateOutlook()
        #expect(store.outlook == .none)
    }

    /// A check-in is saved only once every number is in.
    @Test func itSavesOnlyOnceNothingIsMissing() async throws {
        let (model, store) = app("saves")
        store.begin(on: nextDate)
        let count = try #require(store.missing?.count)
        await #expect(throws: CheckInStoreError.numbersMissing(count)) { try await store.save() }
        #expect(store.date == nextDate)
        for _ in 0..<count {
            let next = try #require(store.missing?.first)
            try await record(next, in: store)
            #expect(store.missing?.contains { $0.account == next.account } == false)
        }
        #expect(store.canSave)
        let result = try await store.save()
        #expect(result.date == nextDate)
        #expect(store.date == nil)
        #expect(model.preferences.unfinishedCheckIn == nil)
        #expect(model.library.latestCheckIn == nextDate)
    }

    /// Closed with some of its numbers in, it goes on where it was.
    @Test func aClosedCheckInGoesOnWhereItWas() async throws {
        let (_, store) = app("goes-on")
        store.begin(on: nextDate)
        let first = try #require(store.missing?.first)
        let count = try #require(store.missing?.count)
        try await record(first, in: store)
        store.cancel()
        #expect(store.unfinished == nextDate)
        store.begin()
        #expect(store.date == nextDate)
        #expect(store.missing?.count == count - 1)
    }

    /// A check-in closed on another device isn't saved either: no answer is
    /// recorded for it, and here it opens with the numbers it still needs.
    @Test func aCheckInClosedElsewhereStillNeedsItsNumbers() async throws {
        let (model, store) = app("elsewhere")
        #expect(!store.latestIsMissingNumbers)
        store.begin(on: nextDate)
        let first = try #require(store.missing?.first)
        let count = try #require(store.missing?.count)
        try await record(first, in: store)
        store.cancel()
        model.preferences.unfinishedCheckIn = nil
        #expect(store.unfinished == nil)
        #expect(store.latestIsMissingNumbers)
        store.begin(on: nextDate)
        #expect(store.missing?.count == count - 1)
        #expect(!store.canSave)
    }

    /// A saved check-in keeps what it has.
    @Test func aSavedCheckInMissesNothing() {
        let (_, store) = app("saved")
        store.begin(on: PreviewLibrary.latestCheckIn)
        #expect(store.missing?.isEmpty == true)
        #expect(store.canSave)
    }

    @Test func theOutlookIsYourLastMondayAsItWouldBeSaved() async throws {
        let (_, store) = app("outlook")
        store.begin(on: nextDate)
        for missing in try #require(store.missing) { try await record(missing, in: store) }
        store.updateOutlook()
        #expect(store.outlook.isWorking)
        let deadline = Date().addingTimeInterval(10)
        while store.outlook.isWorking, Date() < deadline { try await Task.sleep(for: .milliseconds(50)) }
        #expect(store.outlook.answer?.earliestMonday == "2048-04-06")
    }
}
