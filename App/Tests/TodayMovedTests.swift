import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Today's *Your pay* and *Your net worth* tiles (UI.md, "What moved it"):
/// which lines they show, the net worth tile's steps and the pay tile's
/// ring.
struct TodayMovedTests {
    private func moved(saved: Decimal = 1880, markets: Decimal = -1120, startedWith: Decimal = 0,
                       lost: Decimal = 0, unexplained: Decimal = 0, pay: WhatMoved.Pay? = nil) -> WhatMoved {
        WhatMoved(from: "2026-09-30", to: "2026-10-31", start: 300_000,
                  change: saved + markets + startedWith + lost + unexplained, saved: saved,
                  markets: markets, startedWith: startedWith, lost: lost, pay: pay)
    }

    @Test func payShowsTaxAndPensionOnlyWhenThereAreSome() {
        let plain = WhatMoved.Pay(moneyIn: 4810, pension: 0, tax: 0, saved: 1880)
        #expect(TodayMoved.payLines(plain).map(\.kind) == [.cameIn, .spent, .saved])
        let full = WhatMoved.Pay(moneyIn: 5900, pension: 520, tax: 1610, saved: 1880)
        let lines = TodayMoved.payLines(full)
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
        let lines = TodayMoved.payLines(pay)
        #expect(lines.map(\.kind) == [.cameIn, .spent, .oneOff, .saved])
        #expect(lines.map(\.amount) == [4810, -2930, 20_000, 21_880])
        #expect(lines.dropLast().map(\.amount).reduce(0, +) == lines.last?.amount)
        #expect(pay.savedShare?.rounded(scale: 4) == Decimal(string: "0.3909"))
        let ring = TodayMoved.ring(pay)
        #expect(ring.map(\.kind) == [.saved, .spent])
        #expect(abs((ring.first?.share ?? 0) - 1880.0 / 4810) < 1e-9)
    }

    @Test func netWorthShowsTheRestOnlyWhenItIsntZero() {
        #expect(TodayMoved.netWorthLines(moved()).map(\.kind) == [.saved, .markets, .total])
        #expect(TodayMoved.netWorthLines(moved(markets: 0)).map(\.kind) == [.saved, .total])
        let two = TodayMoved.netWorthLines(moved(startedWith: 400, lost: -90))
        #expect(two.map(\.kind) == [.saved, .markets, .startedWith, .lost, .total])
        #expect(two.last?.amount == 1070)
    }

    /// More than two parts besides saved and markets fold into one Other.
    @Test func manyPartsFoldIntoOther() {
        let lines = TodayMoved.netWorthLines(moved(startedWith: 400, lost: -90, unexplained: 250))
        #expect(lines.map(\.kind) == [.saved, .markets, .other, .total])
        #expect(lines[2].amount == 560)
        #expect(lines.last?.amount == 1320)
    }

    /// Each bar starts where the one before ended; the sum starts at zero.
    @Test func stepsRunFromWhereTheLineBeforeEnded() {
        let steps = TodayMoved.steps(TodayMoved.netWorthLines(moved(startedWith: 250)))
        #expect(steps == [0...1880, 760...1880, 760...1010, 0...1010])
    }

    @Test func theRingSharesWhatCameIn() {
        let ring = TodayMoved.ring(WhatMoved.Pay(moneyIn: 6420, pension: 0, tax: 1610, saved: 1880))
        #expect(ring.map(\.kind) == [.saved, .spent, .tax])
        #expect(abs(ring.map(\.share).reduce(0, +) - 1) < 1e-9)
        // Nothing saved: no slice for it.
        let spentItAll = TodayMoved.ring(WhatMoved.Pay(moneyIn: 3000, pension: 0, tax: 0, saved: -200))
        #expect(spentItAll.map(\.kind) == [.spent])
    }

    // MARK: What changed

    @Test func whatCameInLeadsToNetWorth() {
        let lines = TodayMoved.whatChanged(moved(saved: 2_338, markets: 4_223,
                                                 pay: WhatMoved.Pay(moneyIn: 6_100, pension: 0, tax: 0, saved: 2_338)))
        #expect(lines.map(\.kind) == [.cameIn, .spent, .saved, .markets, .total])
        #expect(lines.map(\.amount) == [6_100, -3_762, 2_338, 4_223, 6_561])
        // Each bar starts where the one before it left off.
        #expect(TodayMoved.steps(lines) == [0...6_100, 2_338...6_100, 0...2_338, 2_338...6_561, 0...6_561])
        #expect(TodayMoved.levels(lines) == [6_100, 2_338, 2_338, 6_561, 6_561])
    }

    @Test func aPensionCountsInWhatCameIn() {
        let pay = WhatMoved.Pay(moneyIn: 5_900, pension: 520, tax: 1_610, saved: 1_880)
        let lines = TodayMoved.whatChanged(moved(pay: pay))
        #expect(lines.map(\.kind) == [.cameIn, .tax, .spent, .saved, .markets, .total])
        #expect(lines.first?.amount == 6_420)
        #expect(TodayMoved.levels(lines).dropLast(2).last == 1_880)
    }

    /// Bars over other days wouldn't lead into each other.
    @Test func aPayThatSavedAnotherAmountStaysOut() {
        let pay = WhatMoved.Pay(moneyIn: 4_810, pension: 0, tax: 0, saved: 1_000)
        #expect(TodayMoved.whatChanged(moved(pay: pay)).map(\.kind) == [.saved, .markets, .total])
        #expect(TodayMoved.whatChanged(moved()).map(\.kind) == [.saved, .markets, .total])
    }

    @Test func tooManyColumnsFoldIntoOther() {
        let pay = WhatMoved.Pay(moneyIn: 5_900, pension: 0, tax: 1_610, saved: 1_880, oneOffs: 100)
        let lines = TodayMoved.whatChanged(moved(startedWith: 400, lost: -90, pay: pay))
        #expect(lines.map(\.kind) == [.cameIn, .tax, .spent, .oneOff, .saved, .markets, .other, .total])
        #expect(lines.first { $0.kind == .other }?.amount == 310)
    }
}
