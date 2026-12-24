import Model
import Planner
import SwiftUI

/// What the change being tried does to the day you could stop, with *Undo*
/// and *Keep* (UI.md, "The new design"): "30 Mondays sooner". It's on every
/// screen while there's a trial (``TrialStore``), and says why when one
/// ended on its own.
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
                        .buttonStyle(.calm(.quiet))
                }
            } else if trials.trial != nil {
                bar {
                    words
                    Spacer(minLength: Metrics.xs)
                    Button("Undo") { trials.undo() }
                        .buttonStyle(.calm(.quiet))
                    Button("Keep") { trials.keep() }
                        .buttonStyle(.calm(.main))
                        .disabled(isBroken)
                }
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: trials.trial == nil && trials.notice == nil)
    }

    private var isBroken: Bool {
        if case .failed = trials.outcome { true } else { false }
    }

    @ViewBuilder
    private var words: some View {
        switch trials.outcome {
        case .failed(let reason):
            Text(verbatim: reason)
                .font(.app(.footnote))
                .foregroundStyle(Calm.over)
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
            Text(verbatim: TrialWords.text(effect, locale: locale))
                .font(.app(.callout).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
                .privacySensitiveInFeedback()
        }
    }

    private func bar(@ViewBuilder content: () -> some View) -> some View {
        HStack(spacing: Metrics.s) {
            content()
        }
        .padding(.leading, Metrics.l)
        .padding(.trailing, Metrics.s)
        .padding(.vertical, Metrics.s)
        .frame(maxWidth: 560)
        .glassEffect(.regular, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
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
