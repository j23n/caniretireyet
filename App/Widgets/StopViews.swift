import Glance
import SwiftUI
import WidgetKit

// The day you could stop, in the new design's look and words: what *Last
// Monday* shows, and what *Net worth* says under the total, while the app
// shows its new design (UI.md, "Widgets of the new design").

extension GlanceEntry {
    /// Whether the app shows its new design, as it does until it has
    /// written a snapshot that says otherwise.
    var isNewDesign: Bool { snapshot.map { $0.usesNewDesign == true } ?? true }

    /// The design's accent, for a fill with white text on it.
    var accent: Color { isNewDesign ? Calm.accent : Palette.accent }

    /// The design's accent for words, icons and bars on a card.
    var link: Color { isNewDesign ? Calm.link : Palette.accent }

    /// The day you could stop; `nil` before the main plan has an answer.
    func stop(locale: Locale) -> StopGlance? { snapshot?.stop(on: today, locale: locale) }
}

/// On teal: "🌴 You can stop on 21 March 2044", with the wait where there's
/// room.
struct StopCard: View {
    var entry: GlanceEntry
    var isWide: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "🌴")
                .font(.largeTitle)
                .accessibilityHidden(true)
            Spacer(minLength: 0)
            if let stop = entry.stop(locale: locale) {
                Text(verbatim: stop.lead)
                    .font(.subheadline.weight(.semibold))
                    .opacity(0.9)
                Text(verbatim: stop.title)
                    .font(isWide ? .largeTitle.bold() : .title2.bold())
                    .lineLimit(isWide ? 1 : 2)
                    .minimumScaleFactor(0.7)
                if isWide, let wait = stop.wait {
                    Text(verbatim: wait)
                        .font(.subheadline)
                        .opacity(0.9)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            } else {
                Text(verbatim: entry.lastMondayEmpty)
                    .font(.caption)
                    .minimumScaleFactor(0.8)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .containerBackground(for: .widget) { Calm.accent }
    }
}

/// One line above the clock: "🌴 21 Mar 2044".
struct StopInline: View {
    var entry: GlanceEntry
    @Environment(\.locale) private var locale

    var body: some View {
        Text(verbatim: entry.stop(locale: locale).map { "🌴 \($0.shortTitle)" } ?? "Open Last Monday")
            .clearBackground()
    }
}

/// On the lock screen: "You can stop on", the date and the wait.
struct StopRectangular: View {
    var entry: GlanceEntry
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let stop = entry.stop(locale: locale) {
                Text(verbatim: stop.lead)
                Text(verbatim: stop.title)
                    .font(.headline)
                    .widgetAccentable()
                if let wait = stop.wait { Text(verbatim: wait) }
            } else {
                Text("The day you can stop")
                    .font(.headline)
                    .widgetAccentable()
                Text(verbatim: "Open the app to see it")
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clearBackground()
    }
}

/// "🌴 You can stop on 21 Mar 2044", under what you have.
struct StopLine: View {
    var stop: StopGlance?

    var body: some View {
        HStack(spacing: 4) {
            Text(verbatim: "🌴")
                .accessibilityHidden(true)
            if let stop {
                Text(verbatim: stop.lead)
                    .foregroundStyle(Palette.secondaryInk)
                Text(verbatim: stop.shortTitle)
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.ink)
            } else {
                Text("The day you can stop appears here.")
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
        .font(.caption)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
    }
}

/// "You can stop on · 21 March 2044 · In 17 years, at 55", under what you
/// have in the large size.
struct StopSection: View {
    var stop: StopGlance?

    var body: some View {
        HStack(spacing: 10) {
            Text(verbatim: "🌴")
                .font(.title)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                if let stop {
                    Text(verbatim: stop.lead)
                        .font(.caption)
                        .foregroundStyle(Palette.secondaryInk)
                    Text(verbatim: stop.title)
                        .font(.headline)
                        .foregroundStyle(Palette.ink)
                    if let wait = stop.wait {
                        Text(verbatim: wait)
                            .font(.caption)
                            .foregroundStyle(Palette.secondaryInk)
                    }
                } else {
                    Text(verbatim: WidgetEmpty.noAnswer)
                        .font(.caption)
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .minimumScaleFactor(0.8)
        }
    }
}
