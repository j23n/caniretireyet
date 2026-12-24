import Foundation
import Model
import Testing
import TestSupport

/// A pay and the year it's from (`netIncomeYear`).
struct WorkPhaseTests {
    @Test func aPayGrowsFromItsYear() {
        var phase = WorkPhase(from: "2020-03-01", until: .retirement, netIncome: 40_000, netIncomeYear: 2026,
                              realGrowth: d("0.01"))
        #expect(phase.pay(in: 2025) == 40_000)
        #expect(phase.pay(in: 2026) == 40_000)
        #expect(phase.pay(in: 2028) == 40_804)
        // The phase starts with it.
        phase.from = "2027-01-01"
        #expect(phase.pay(in: 2028) == 40_400)
        // Without a year it's the pay of whichever year is asked about.
        phase.netIncomeYear = nil
        #expect(phase.pay(in: 2040) == 40_000)
    }

    @Test func settingAPayKeepsItsYear() {
        var phase = WorkPhase(from: "2020-03-01", until: .retirement, netIncome: 40_000, realGrowth: d("0.01"))
        phase.setPay(40_000, in: 2027)
        #expect(phase.netIncomeYear == nil)
        phase.setPay(41_000, in: 2027)
        #expect(phase.netIncome == 41_000 && phase.netIncomeYear == 2027)
        phase.setPay(41_410, in: 2028)
        #expect(phase.netIncome == 41_000 && phase.netIncomeYear == 2027)
        phase.setPay(nil, in: 2028)
        #expect(phase.netIncome == nil && phase.netIncomeYear == nil)
    }
}
