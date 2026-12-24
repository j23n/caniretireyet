import Model
import Planner
import SwiftUI

// What the plan's chapters and Progress's years share (UI.md, "The whole
// plan"): the parts of a card's graph both draw alike, on one money scale.

/// Where a strip card's graph is: its dates across, from `left` to `right`,
/// and its money up, on the scale the cards on screen share, from the
/// plot's bottom up ``height`` points. What runs off the scale is cut at
/// the plot's edge.
struct PlanStripPlot {
    /// The plot's height on every card.
    static let height: CGFloat = 150

    let start: Date
    let end: Date
    let left: CGFloat
    let right: CGFloat
    /// Where the plot starts down the card.
    let top: CGFloat

    var bottom: CGFloat { top + Self.height }

    /// Where `date` falls across, kept inside the plot.
    func x(_ date: Date) -> CGFloat {
        let span = end.timeIntervalSince(start)
        guard span > 0 else { return left }
        let share = min(1, max(0, date.timeIntervalSince(start) / span))
        return left + CGFloat(share) * (right - left)
    }

    /// The date at `x` across the plot.
    func date(at x: CGFloat) -> Date {
        let share = right > left ? Double(min(1, max(0, (x - left) / (right - left)))) : 0
        return start.addingTimeInterval(end.timeIntervalSince(start) * share)
    }

    /// Where `value` falls up the plot on `scale`, kept inside it.
    func y(_ value: Double, _ scale: PlanStripScale) -> CGFloat {
        let low = scale.domain.lowerBound
        let high = scale.domain.upperBound
        let share = high > low ? (value - low) / (high - low) : 0
        return bottom - CGFloat(min(1, max(0, share))) * Self.height
    }

    func point(_ date: Date, _ value: Double, _ scale: PlanStripScale) -> CGPoint {
        CGPoint(x: x(date), y: y(value, scale))
    }

    /// The scale's gridlines across a card `width` wide, but the lowest:
    /// the plot's bottom has a line of its own.
    func drawGridlines(_ scale: PlanStripScale, width: CGFloat, in context: inout GraphicsContext) {
        for tick in scale.ticks where tick > scale.domain.lowerBound {
            var gridline = Path()
            gridline.move(to: CGPoint(x: 0, y: y(tick, scale)))
            gridline.addLine(to: CGPoint(x: width, y: y(tick, scale)))
            context.stroke(gridline, with: .color(Palette.gridline), lineWidth: 0.5)
        }
    }
}

/// The amounts of a card's gridlines, above them inside the plot at the
/// card's edge where its line doesn't pass under them: the right when it's
/// clear there, else the left when that is. Placeholders while amounts are
/// hidden (`.privacySensitive()`).
struct PlanStripAmountLabels: View {
    let scale: PlanStripScale
    let plot: PlanStripPlot
    /// The card's width.
    let width: CGFloat
    /// The line the amounts keep off, as drawn.
    let line: [CGPoint]
    let currency: CurrencyCode

    @Environment(\.locale) private var locale

    /// How far in from the card's edge an amount reaches, about.
    private static let reach: CGFloat = 52

    var body: some View {
        ForEach(scale.ticks.filter { $0 > scale.domain.lowerBound }, id: \.self) { tick in
            let y = plot.y(tick, scale)
            Text(scale.label(tick, currency: currency, locale: locale))
                .font(.app(.caption2))
                .foregroundStyle(Palette.mutedInk)
                .privacySensitive()
                .planGraphLabel()
                .frame(width: max(0, width - 8), alignment: isOnRight(y) ? .trailing : .leading)
                .offset(x: 4, y: y - 16)
        }
    }

    /// Whether the amount of the gridline at `y` goes at the right edge.
    private func isOnRight(_ y: CGFloat) -> Bool {
        let band = (y - 17)...(y + 1)
        func isClear(_ zone: ClosedRange<CGFloat>) -> Bool {
            !zip(line, line.dropFirst()).contains { from, to in
                (min(from.x, to.x)...max(from.x, to.x)).overlaps(zone)
                    && (min(from.y, to.y)...max(from.y, to.y)).overlaps(band)
            }
        }
        return isClear(max(0, width - Self.reach)...max(0, width)) || !isClear(0...Self.reach)
    }
}

extension View {
    /// A label on a strip card's graph: one line, small, on the card's
    /// colour, so a line under it doesn't cross it.
    func planGraphLabel() -> some View {
        lineLimit(1)
            .padding(.horizontal, 2)
            .background(Palette.card.opacity(0.85), in: RoundedRectangle(cornerRadius: 3, style: .continuous))
            .fixedSize()
    }
}
