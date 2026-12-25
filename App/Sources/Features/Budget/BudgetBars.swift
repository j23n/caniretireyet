import Model
import SwiftUI

/// A row's thin bar: its category's color up to the budget, and what's over
/// it.
struct BudgetRowBar: View {
    let bar: (within: Double, over: Double)
    let color: Color

    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        let shown = redactionReasons.hidesAmounts ? (within: 0, over: 0) : bar
        GeometryReader { proxy in
            HStack(spacing: shown.over > 0 ? 2 : 0) {
                Capsule().fill(color)
                    .frame(width: max(0, proxy.size.width * CGFloat(shown.within) - (shown.over > 0 ? 2 : 0)))
                if shown.over > 0 { Capsule().fill(Palette.negative) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(Palette.gridline, in: Capsule())
        }
        .frame(height: 6)
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }
}

/// A bar for each month, and a dashed line across them: the budget, or what
/// it's full at.
struct MonthBars: View {
    struct Bar: Identifiable {
        let month: YearMonth
        /// From the bottom up.
        let parts: [(amount: Decimal, color: Color)]
        /// What VoiceOver says it is.
        let spoken: AmountSentence

        var id: YearMonth { month }
        var total: Decimal { parts.reduce(0) { $0 + max(0, $1.amount) } }
    }

    let bars: [Bar]
    var line: Decimal?
    var height: CGFloat = 96
    /// Opens a month, where one can be.
    var open: ((YearMonth) -> Void)?

    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        let largest = max(bars.map(\.total).max() ?? 0, line ?? 0, 1)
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
        .overlay(alignment: .top) {
            if let line, line > 0 {
                AcrossLine()
                    .stroke(Palette.ink, style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    .frame(height: 1)
                    .offset(y: height * (1 - CGFloat((line / largest).doubleValue)))
                    .accessibilityHidden(true)
            }
        }
        // Twelve months have to fit beside each other.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .privacySensitiveInFeedback()
    }

    private func column(_ bar: Bar, largest: Decimal) -> some View {
        VStack(spacing: Metrics.xs) {
            VStack(spacing: 0) {
                ForEach(Array(bar.parts.enumerated().reversed()), id: \.offset) { _, part in
                    Rectangle()
                        .fill(part.color)
                        .frame(height: max(0, height * CGFloat((part.amount / largest).doubleValue)))
                }
            }
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3, style: .continuous))
            .frame(height: height, alignment: .bottom)
            Text(verbatim: BudgetWords.letter(bar.month, locale: locale))
                .font(.app(.caption))
                .foregroundStyle(Palette.secondaryInk)
        }
        .frame(maxWidth: 56)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: AmountFormat.monthName(bar.month.firstDay, locale: locale)))
        .accessibilityValue(Text(verbatim: bar.spoken.spoken(hidesAmounts: redactionReasons.hidesAmounts)))
    }

    /// A line across the middle of its frame.
    private struct AcrossLine: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }
}
