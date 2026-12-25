import Glance
import Model
import SwiftUI

/// Your last Monday on the dusk, as Today's hero has it: a check-in's and
/// first launch's, which move while numbers come in (UI.md, "Check-in" and
/// "Empty states and first launch"). `date` is the hero, or `words` when
/// there's none; `content` goes under them, over the horizon.
struct DuskHero<Content: View>: View {
    let title: String
    var date: CalendarDate?
    /// Said in place of the date: "Yes.", "4 more numbers and your date appears."
    var words: String?
    /// Whether `words` are a sentence, drawn smaller than a date.
    var wordsAreLong = false
    /// Under the date: "At 51 · in 9 of 10 futures".
    var line: AmountSentence?
    /// Whether a newer date is being worked out: this one is dimmed.
    var isWorking = false
    /// Smaller, for over first launch's sentences on iPhone.
    var isCompact = false
    /// Whether the horizon is as low as when it's compact, with the date at
    /// its full size: for the check-in on iPhone, with its button further down.
    var hasLowHorizon = false
    /// Whether it draws its own dusk; off where the dusk fills the window,
    /// as under first launch's answer.
    var hasBackground = true
    @ViewBuilder var content: Content

    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The date's size; it shrinks only when it wouldn't fit on one line.
    @ScaledMetric(relativeTo: .largeTitle) private var dateSize: CGFloat = 50
    @ScaledMetric(relativeTo: .title2) private var wordsSize: CGFloat = 26

    /// The room under the words for the horizon and its sun.
    private var horizonRoom: CGFloat { isCompact || hasLowHorizon ? 52 : 84 }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            Text(verbatim: title)
                .font(.app(.subheadline).weight(.semibold))
                .opacity(0.85)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
            VStack(alignment: .leading, spacing: Metrics.xs) {
                hero
                if let line {
                    AmountSentenceText(line)
                        .font(.app(.headline))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .opacity(isWorking ? 0.6 : 1)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.2), value: isWorking)
            .privacySensitiveInFeedback()
            content
        }
        .foregroundStyle(.white)
        .padding(.top, isCompact ? 16 : 22)
        .padding(.horizontal, 22)
        .padding(.bottom, horizonRoom)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background {
            if hasBackground {
                DuskBackground(horizonHeight: horizonRoom)
                    .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                    .accessibilityHidden(true)
            }
        }
    }

    @ViewBuilder
    private var hero: some View {
        if let date {
            // On one line where it's small: "26 September 2039".
            let layout = isCompact ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 8))
                : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
            layout {
                Text(verbatim: date.dateValue.formatted(.dateTime.day().month(.wide).locale(locale)))
                Text(verbatim: String(date.year))
                    .foregroundStyle(DuskBackground.sunLight)
            }
            .font(.system(size: isCompact ? dateSize * 0.7 : dateSize, weight: .heavy))
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .contentTransition(reduceMotion ? .identity : .numericText())
            .animation(reduceMotion ? nil : .default, value: date)
            .accessibilityElement(children: .combine)
        } else if let words {
            Text(verbatim: words)
                .font(.system(size: (wordsAreLong ? wordsSize : dateSize) * (isCompact ? 0.8 : 1),
                              weight: wordsAreLong ? .bold : .heavy))
                .lineLimit(wordsAreLong ? nil : 1)
                .minimumScaleFactor(0.5)
                .fixedSize(horizontal: false, vertical: wordsAreLong)
        }
    }
}

extension DuskHero where Content == EmptyView {
    init(title: String, date: CalendarDate? = nil, words: String? = nil, wordsAreLong: Bool = false,
         line: AmountSentence? = nil, isWorking: Bool = false, isCompact: Bool = false, hasBackground: Bool = true) {
        self.init(title: title, date: date, words: words, wordsAreLong: wordsAreLong, line: line,
                  isWorking: isWorking, isCompact: isCompact, hasBackground: hasBackground) { EmptyView() }
    }
}

#Preview("Dusk heroes") {
    ScrollView {
        VStack(spacing: Metrics.l) {
            DuskHero(title: "If you save December now", date: "2039-09-26", line: "At 51 · in 9 of 10 futures")
            DuskHero(title: "Your last Monday at work", words: "4 more numbers and your date appears.",
                     wordsAreLong: true)
        }
        .padding()
    }
    .background(Palette.page)
    .previewEnvironment()
}
