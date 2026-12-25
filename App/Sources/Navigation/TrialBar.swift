import Model
import Planner
import SwiftUI

/// What the budget being tried does to your last Monday, with *Undo* and
/// *Keep* (UI.md, "Trying a budget"): "12 Mondays sooner". It's over Budget
/// while there's a trial (``TrialStore``), and says why when one ended on
/// its own.
struct TrialBar: View {
    @Environment(TrialStore.self) private var trials
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Group {
            if let notice = trials.notice {
                bar {
                    Text(verbatim: notice)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.ink)
                        // A failed save's message has the plan's ID, from its name.
                        .privacySensitiveInFeedback()
                    Spacer(minLength: Metrics.xs)
                    Button("OK") { trials.notice = nil }
                        .buttonStyle(.bordered)
                }
            } else if trials.trial != nil {
                bar {
                    words
                    Spacer(minLength: Metrics.xs)
                    Button("Undo") { trials.undo() }
                        .buttonStyle(.bordered)
                    Button("Keep") { trials.keep() }
                        .buttonStyle(.borderedProminent)
                        .disabled(trials.outcome.hasFailed)
                }
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: trials.trial == nil && trials.notice == nil)
    }

    @ViewBuilder
    private var words: some View {
        switch trials.outcome {
        case .failed(let reason):
            Text(verbatim: reason)
                .font(.app(.footnote))
                .foregroundStyle(Palette.negative)
                .privacySensitiveInFeedback()
        case .working(let effect):
            HStack(spacing: Metrics.s) {
                ProgressView().controlSize(.small)
                Text(verbatim: effect.map { TrialWords.text($0, locale: locale) } ?? "Working it out…")
                    .font(.app(.callout).weight(.semibold))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Working out what this changes")
        case .found(let effect):
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: TrialWords.text(effect, locale: locale))
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(color(effect))
                    .contentTransition(.numericText())
                if let date = effect.after.date {
                    Text(verbatim: AmountFormat.longDate(date, locale: locale))
                        .font(.app(.caption))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .combine)
        }
    }

    private func color(_ effect: TrialEffect) -> Color {
        guard let sooner = effect.mondaysSooner, sooner != 0 else { return Palette.ink }
        return sooner > 0 ? Palette.positive : Palette.warning
    }

    private func bar(@ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: Metrics.s) {
            content()
        }
        .padding(.leading, Metrics.l)
        .padding(.trailing, Metrics.s)
        .padding(.vertical, Metrics.s)
        .frame(maxWidth: 560)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .accessibilityElement(children: .contain)
    }
}

/// A trial's effect in words.
enum TrialWords {
    static func text(_ effect: TrialEffect, locale: Locale = .current) -> String {
        if let sooner = effect.mondaysSooner {
            if sooner == 0 { return "The date stays the same" }
            return Wording.count(abs(sooner), "Monday") + (sooner > 0 ? " sooner" : " later")
        }
        switch effect.after {
        case .never: return effect.before == .never ? "Still no date that works" : "No date works with this"
        case .now: return "You could stop today"
        case .monday(let date): return "You could stop on \(AmountFormat.mediumDate(date, locale: locale))"
        }
    }
}
