import Model
import SwiftUI

/// An amount a month to drag, in steps of ten: its title, the amount and
/// the slider (UI.md, "The new design").
struct CalmSlider: View {
    let title: String
    /// The amount a month.
    let amount: Decimal
    /// The slider's end, which stays while it's dragged.
    let limit: Decimal
    var tint: Color = Calm.link
    let set: (Decimal) -> Void

    @Environment(\.baseCurrency) private var baseCurrency
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    name
                    Spacer(minLength: Metrics.s)
                    value
                }
                VStack(alignment: .leading, spacing: 2) {
                    name
                    value
                }
            }
            .accessibilityHidden(true)
            Slider(value: dragged, in: 0...limit.doubleValue) {
                Text(verbatim: title)
            }
            .labelsHidden()
            .tint(tint)
            .accessibilityRepresentation {
                Slider(value: dragged, in: 0...limit.doubleValue, step: 10) {
                    Text(verbatim: title)
                }
                .accessibilityValue(redactionReasons.hidesAmounts ? Text("Amount hidden")
                                    : Text(verbatim: "\(text) a month"))
            }
        }
    }

    /// Twice the amount, up to a round number, so there's room both ways.
    static func limit(for amount: Decimal) -> Decimal {
        Decimal(max(1, Int((amount.doubleValue / 500).rounded(.up))) * 1_000)
    }

    /// Steps of ten, without the marks a stepped slider draws on the Mac.
    private var dragged: Binding<Double> {
        Binding(get: { min(amount, limit).doubleValue }, set: { set(Decimal(Int(($0 / 10).rounded()) * 10)) })
    }

    private var text: String { AmountFormat.amount(amount, currency: baseCurrency, locale: locale) }

    private var name: some View {
        Text(verbatim: title)
            .font(.app(.body))
            .foregroundStyle(Palette.ink)
    }

    private var value: some View {
        AmountSentenceText("\(amount: text) a month")
            .font(.app(.body).weight(.semibold))
            .monospacedDigit()
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
    }
}
