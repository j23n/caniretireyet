import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// The words beside the accounts (UI.md, "Accounts"): whether net worth all
/// counts in the plan, and what you hold.
@MainActor
struct AccountsWordsTests {
    private let words = AccountsWords(currency: .usd, locale: Locale(identifier: "en_US"))

    @Test func whatThePlanLeavesOut() {
        let us = PreviewLibrary.us, valuator = Valuator(library: us)
        let all = InPlan(library: us, valuator: valuator, on: "2026-11-30")
        #expect(all.isAll)
        #expect(words.inPlan(all).text == "All of it counts toward your last Monday.")

        // The home and its mortgage.
        let library = PreviewLibrary.library
        let some = InPlan(library: library, valuator: Valuator(library: library), on: PreviewLibrary.latestCheckIn)
        #expect(some.leftOut.count == 2)
        #expect(words.inPlan(some).text.hasPrefix("Your plan counts $"))
        #expect(words.inPlan(some).text.hasSuffix(" stay out of it."))
    }

    @Test func whatYouHold() throws {
        let us = PreviewLibrary.us
        let items = Valuator(library: us).heldItems(on: "2026-11-30").map { words.held($0, in: us) }
        #expect(items.map(\.title).contains("VTI"))
        #expect(items.first { $0.title == "VTI" }?.detail == "Stocks, in 2 accounts")
        #expect(items.contains { $0.title == "Cash" })
    }
}
