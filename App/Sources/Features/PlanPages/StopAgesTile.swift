import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// How sure you'd be stopping at the ages around the answer (UI.md, "Stop
/// on a day you pick"): "🎯 If you stopped at another age", what that means
/// ("How many of 10 futures keep your money lasting to 95."), a bar for each
/// age to the height of the futures it lasts in, the answer's in the accent
/// and the age picked outlined, a dotted rule at the plan's bar, and the
/// answer in words. Tapping an age picks it, and the answer's goes back to
/// stopping as early as you can.
struct StopAgesTile: View {
    let results: PlanResults
    /// The age picked; `nil` while the plan stops as early as it can.
    let picked: Int?
    let onPick: (Int?) -> Void

    /// The ages either side of the answer that the tile shows.
    private static let shown = 11
    private static let barsHeight: CGFloat = 76

    /// Up to 11 ages around the answer: the earliest age, else the plan's.
    private var points: [SuccessPoint] {
        let all = results.successByAge.sorted { $0.age < $1.age }
        let anchor = results.headline.earliestAge ?? results.headline.targetAge ?? all.first?.age ?? 0
        guard let index = all.firstIndex(where: { $0.age >= anchor }) else { return Array(all.suffix(Self.shown)) }
        let start = max(0, min(index - 7, all.count - Self.shown))
        return Array(all[start..<min(all.count, start + Self.shown)])
    }

    var body: some View {
        let points = self.points
        let end = results.details.endAge
        let earliest = results.headline.earliestAge
        ColorTile {
            TileLabel("If you stopped at another age", emoji: "🎯")
            Text("How many of 10 futures keep your money lasting to \(end), stopping on that birthday.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
                .padding(.top, Metrics.xs)
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(points) { point in
                    Button {
                        onPick(point.age == earliest ? nil : point.age)
                    } label: {
                        bar(point, isAnswer: point.age == earliest, isPicked: point.age == picked)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "At \(point.age), \(PlanTimelineText.tenths(point.success)) in 10"))
                    .accessibilityHint("Picks it")
                }
            }
            .overlay(alignment: .top) {
                rule
            }
            .padding(.top, Metrics.m)
            .privacySensitiveInFeedback()
            if let words = words(points, earliest: earliest) {
                Text(verbatim: words)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
                    .padding(.top, Metrics.s)
            }
        }
    }

    /// An age's bar over its age.
    private func bar(_ point: SuccessPoint, isAnswer: Bool, isPicked: Bool) -> some View {
        VStack(spacing: Metrics.xs) {
            ZStack(alignment: .bottom) {
                Color.clear
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(isAnswer ? Palette.accent : Palette.accent.opacity(0.28))
                    .frame(height: max(3, Self.barsHeight * CGFloat(min(1, max(0, point.success)))))
                    .overlay {
                        if isPicked && !isAnswer {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .strokeBorder(Palette.accent, lineWidth: 2)
                        }
                    }
            }
            .frame(height: Self.barsHeight)
            Text(verbatim: "\(point.age)")
                .font(.app(.caption2).weight(isAnswer ? .bold : .regular))
                .monospacedDigit()
                .foregroundStyle(isAnswer ? Palette.accent : Palette.secondaryInk)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .contentShape(Rectangle())
    }

    /// The plan's bar, dotted across at its height.
    private var rule: some View {
        let bar = results.headline.confidence
        return Path { path in
            path.move(to: .zero)
            path.addLine(to: CGPoint(x: 2_000, y: 0))
        }
        .stroke(Palette.mutedInk, style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
        .frame(height: 1)
        .clipped()
        .offset(y: Self.barsHeight * CGFloat(1 - min(1, max(0, bar))))
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// "As you turn 63: 9 in 10. As you turn 60: 6 in 10."; the second three years
    /// sooner, when it's shown.
    private func words(_ points: [SuccessPoint], earliest: Int?) -> String? {
        guard let earliest, let answer = points.first(where: { $0.age == earliest }) else { return nil }
        var words = "As you turn \(earliest): \(PlanTimelineText.tenths(answer.success)) in 10."
        if let sooner = points.first(where: { $0.age == earliest - 3 }) {
            words += " As you turn \(sooner.age): \(PlanTimelineText.tenths(sooner.success)) in 10."
        }
        return words
    }
}
