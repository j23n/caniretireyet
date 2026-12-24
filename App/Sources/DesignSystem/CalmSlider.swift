import Model
import SwiftUI

/// Something to drag: its title, its value and the slider
/// (UI.md, "The new design").
struct CalmSlider: View {
    let title: String
    let value: AmountSentence
    /// Where the slider is, within ``range``, in steps of ``step``.
    let position: Double
    let range: ClosedRange<Double>
    let step: Double
    var tint: Color = Calm.link
    let set: (Double) -> Void

    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    name
                    Spacer(minLength: Metrics.s)
                    amount
                }
                VStack(alignment: .leading, spacing: 2) {
                    name
                    amount
                }
            }
            .accessibilityHidden(true)
            // Without `step`, which draws a mark at every step on the Mac.
            Slider(value: dragged, in: range) {
                Text(verbatim: title)
            }
            .labelsHidden()
            .tint(tint)
            .accessibilityRepresentation {
                Slider(value: dragged, in: range, step: step) {
                    Text(verbatim: title)
                }
                .accessibilityValue(Text(verbatim: value.spoken(hidesAmounts: redactionReasons.hidesAmounts)))
            }
        }
    }

    private var dragged: Binding<Double> {
        Binding(get: { min(max(position, range.lowerBound), range.upperBound) },
                set: { set(($0 / step).rounded() * step) })
    }

    private var name: some View {
        Text(verbatim: title)
            .font(.app(.body))
            .foregroundStyle(Palette.ink)
    }

    private var amount: some View {
        AmountSentenceText(value)
            .font(.app(.body).weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
    }
}

/// An amount a month to drag, in steps of ten.
struct CalmMonthlySlider: View {
    let title: String
    /// The amount a month.
    let amount: Decimal
    /// The slider's end, which stays while it's dragged.
    let limit: Decimal
    var tint: Color = Calm.link
    let set: (Decimal) -> Void

    @Environment(\.baseCurrency) private var baseCurrency
    @Environment(\.locale) private var locale

    var body: some View {
        let text = AmountFormat.amount(amount, currency: baseCurrency, locale: locale)
        CalmSlider(title: title, value: "\(amount: text) a month", position: amount.doubleValue,
                   range: 0...limit.doubleValue, step: 10, tint: tint) { set(Decimal(Int($0))) }
    }

    /// Twice the amount, up to a round number, so there's room both ways.
    static func limit(for amount: Decimal) -> Decimal {
        Decimal(max(1, Int((amount.doubleValue / 500).rounded(.up))) * 1_000)
    }
}
