import Model
import SwiftUI
import Tracker

/// The lines of what moved the money: a dot in the line's color, its name and its
/// amount; a rule over a line that adds up the ones above it. With
/// `signed`, every amount has its sign.
struct PayLedger: View {
    let lines: [PayLine]
    let signed: Bool

    var body: some View {
        Grid(alignment: .leading, horizontalSpacing: Metrics.s, verticalSpacing: 3) {
            ForEach(lines) { line in
                if line.isSum {
                    Rectangle()
                        .fill(Palette.ink.opacity(line.kind == .total ? 0.9 : 0.3))
                        .frame(height: line.kind == .total ? 1.5 : 1)
                        .gridCellUnsizedAxes(.horizontal)
                }
                // No modifiers on the row itself: they'd turn it into one cell.
                GridRow {
                    Circle()
                        .fill(line.kind.color)
                        .frame(width: 7, height: 7)
                        .accessibilityHidden(true)
                    Text(line.title)
                        .font(font(line))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    AmountText(line.amount, signed: signed)
                        .font(font(line))
                        .lineLimit(1)
                        .fixedSize()
                        .gridColumnAlignment(.trailing)
                }
            }
        }
    }

    private func font(_ line: PayLine) -> Font {
        .app(.subheadline).weight(line.isSum ? .semibold : .regular)
    }
}

/// The pay tile's ring: what came in, split into saved, spent and tax
/// (``PayLines/ring(_:)``), and what was saved of the pay after tax in
/// its middle, "39%", over the plan's own rate when it's given ("plan
/// 28%"). While amounts are hidden it keeps its proportions; in a feedback
/// screenshot it hides.
struct PayRing: View {
    let pay: WhatMoved.Pay
    /// The plan's own savings rate, under what was saved.
    var planRate: Decimal?

    @Environment(\.locale) private var locale

    private let lineWidth: CGFloat = 13

    var body: some View {
        let slices = PayLines.ring(pay)
        ZStack {
            Circle()
                .stroke(Palette.gridline, lineWidth: lineWidth)
            ForEach(Array(slices.enumerated()), id: \.offset) { index, slice in
                let start = slices[..<index].reduce(0) { $0 + $1.share }
                Circle()
                    .trim(from: start, to: start + slice.share)
                    .stroke(slice.kind.color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .butt))
                    .rotationEffect(.degrees(-90))
            }
            if let share = pay.savedShare {
                VStack(spacing: 0) {
                    Text(verbatim: AmountFormat.percent(share, digits: 0, locale: locale))
                        .font(.app(.headline).bold())
                    Text("saved")
                        .font(.app(.caption2))
                        .opacity(0.8)
                    if let planRate {
                        Text(verbatim: "plan \(AmountFormat.percent(planRate, digits: 0, locale: locale))")
                            .font(.app(.caption2))
                            .foregroundStyle(Palette.accent)
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(lineWidth)
            }
        }
        .padding(lineWidth / 2)
        .privacySensitiveInFeedback()
    }
}

extension PayLine.Kind {
    /// The line's dot, its slice of the ring and its bar.
    var color: Color {
        switch self {
        case .cameIn: Palette.green
        case .pension: Palette.green.opacity(0.5)
        case .tax: Palette.orange
        case .spent: Palette.orange.opacity(0.5)
        case .saved: Palette.accent
        case .markets: Palette.aqua
        case .oneOff: Palette.yellow
        case .total: Palette.ink
        }
    }
}
