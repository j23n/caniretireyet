import Model
import SwiftUI

/// A row's thin bar in its category's color, as a share of its width. While
/// amounts are hidden it keeps its shape, as every chart does.
struct SpendingRowBar: View {
    let share: Double
    let color: Color

    var body: some View {
        GeometryReader { proxy in
            Capsule().fill(color)
                .frame(width: max(0, proxy.size.width * CGFloat(share)))
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(Palette.gridline, in: Capsule())
        }
        .frame(height: 6)
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }
}

/// A bar for each month.
struct MonthBars: View {
    struct Bar: Identifiable {
        let month: YearMonth
        let amount: Decimal
        /// What VoiceOver says it is.
        let spoken: AmountSentence

        var id: YearMonth { month }
    }

    let bars: [Bar]
    let color: Color
    var height: CGFloat = 96
    /// Opens a month, where one can be.
    var open: ((YearMonth) -> Void)?

    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        let largest = max(bars.map(\.amount).max() ?? 0, 1)
        HStack(alignment: .bottom, spacing: 5) {
            ForEach(bars) { bar in
                if let open {
                    Button { open(bar.month) } label: { column(bar, largest: largest) }
                        .buttonStyle(.plain)
                } else {
                    column(bar, largest: largest)
                }
            }
        }
        // Twelve months have to fit beside each other.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .privacySensitiveInFeedback()
    }

    private func column(_ bar: Bar, largest: Decimal) -> some View {
        VStack(spacing: Metrics.xs) {
            Rectangle()
                .fill(color)
                .frame(height: max(0, height * CGFloat((bar.amount / largest).doubleValue)))
                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3, style: .continuous))
                .frame(height: height, alignment: .bottom)
            Text(verbatim: SpendingWords.letter(bar.month, locale: locale))
                .font(.app(.caption))
                .foregroundStyle(Palette.secondaryInk)
        }
        .frame(maxWidth: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: AmountFormat.monthName(bar.month.firstDay, locale: locale)))
        .accessibilityValue(Text(verbatim: bar.spoken.spoken(hidesAmounts: redactionReasons.hidesAmounts)))
    }
}
