import Foundation
import Model
import Testing
@testable import CanIRetireYet

/// Short amounts on a chart's value axis (UI.md, "Charts"), with the
/// currency where the locale puts it, and the plan chart's date.
struct CompactAmountTests {
    @Test func theCurrencyGoesWhereTheLocalePutsIt() {
        let american = Locale(identifier: "en_US")
        #expect(AmountFormat.compactAmount(400_000, currency: .usd, locale: american) == "$400k")
        #expect(AmountFormat.compactAmount(1_150_000, step: 50_000, currency: .usd, locale: american) == "$1.15M")
        #expect(AmountFormat.compactAmount(-240_000, currency: .usd, locale: american) == "\u{2212}$240k")
        #expect(AmountFormat.compactAmount(0, currency: .usd, locale: american) == "$0")
        let italian = AmountFormat.compactAmount(400_000, currency: .eur, locale: Locale(identifier: "it_IT"))
        #expect(italian.replacingOccurrences(of: "\u{A0}", with: " ") == "400k €")
    }

    /// 12 April 2040, when the age is reached, is a Thursday: the last
    /// Monday at work is the 9th, as the card over the chart says.
    @Test func theChartSaysTheLastMonday() {
        #expect(DecadesChart.stopLabel("2040-04-12", age: 52, locale: Locale(identifier: "en_US"))
            == "Apr 9, 2040, at 52")
    }
}
