import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// The year's *Pay* tile (UI.md, "So far"): which lines it shows, and its
/// ring.
struct PayLinesTests {
    @Test func payShowsTaxAndPensionOnlyWhenThereAreSome() {
        let plain = WhatMoved.Pay(moneyIn: 4810, pension: 0, tax: 0, saved: 1880)
        #expect(PayLines.payLines(plain).map(\.kind) == [.cameIn, .spent, .saved])
        let full = WhatMoved.Pay(moneyIn: 5900, pension: 520, tax: 1610, saved: 1880)
        let lines = PayLines.payLines(full)
        #expect(lines.map(\.kind) == [.cameIn, .pension, .tax, .spent, .saved])
        // Tax and spent are money that left.
        #expect(lines.map(\.amount) == [5900, 520, -1610, -2930, 1880])
        #expect(lines.last?.isSum == true)
        // What was saved of the pay after tax: 1.880 of 4.810.
        #expect(full.savedShare?.rounded(scale: 4) == Decimal(string: "0.3909"))
    }

    /// A one-off is a line of its own before *You saved*, which counts it:
    /// the lines add up, and the rate and the ring count the pay alone.
    @Test func payCountsAOneOffAsSaved() {
        let pay = WhatMoved.Pay(moneyIn: 4810, pension: 0, tax: 0, saved: 21_880, oneOffs: 20_000)
        let lines = PayLines.payLines(pay)
        #expect(lines.map(\.kind) == [.cameIn, .spent, .oneOff, .saved])
        #expect(lines.map(\.amount) == [4810, -2930, 20_000, 21_880])
        #expect(lines.dropLast().map(\.amount).reduce(0, +) == lines.last?.amount)
        #expect(pay.savedShare?.rounded(scale: 4) == Decimal(string: "0.3909"))
        let ring = PayLines.ring(pay)
        #expect(ring.map(\.kind) == [.saved, .spent])
        #expect(abs((ring.first?.share ?? 0) - 1880.0 / 4810) < 1e-9)
    }

    @Test func theRingSharesWhatCameIn() {
        let ring = PayLines.ring(WhatMoved.Pay(moneyIn: 6420, pension: 0, tax: 1610, saved: 1880))
        #expect(ring.map(\.kind) == [.saved, .spent, .tax])
        #expect(abs(ring.map(\.share).reduce(0, +) - 1) < 1e-9)
        // Nothing saved: no slice for it.
        let spentItAll = PayLines.ring(WhatMoved.Pay(moneyIn: 3000, pension: 0, tax: 0, saved: -200))
        #expect(spentItAll.map(\.kind) == [.spent])
    }
}
