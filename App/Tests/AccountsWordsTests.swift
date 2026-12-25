import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// The words beside the accounts (UI.md, "Accounts"): whether net worth all
/// counts in the plan, what you hold, and how sync is doing.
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

    @Test func howSyncIsDoing() {
        func line(isOn: Bool = true, headline: String? = "Up to date", isGood: Bool = true, devices: Int = 3,
                  badge: Int = 0) -> SyncLine {
            SyncLine(isOn: isOn, headline: headline, isGood: isGood, devices: devices, badge: badge)
        }
        #expect(line().words == "Synced on 3 devices")
        #expect(line(devices: 1).words == "Synced")
        #expect(line(isOn: false, headline: nil, isGood: false, devices: 0).words == "Sync is off")
        #expect(line(headline: "12 files left to upload", isGood: false).words == "12 files left to upload")
        #expect(line(badge: 1).needsYou)
    }
}
