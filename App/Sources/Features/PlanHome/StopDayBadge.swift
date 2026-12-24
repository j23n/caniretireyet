import Model
import SwiftUI

/// The day you could stop, small, at the top of the plan's pages that move
/// it: with the change being tried, else the plan's.
struct StopDayBadge: View {
    let shown: StopDayShown

    @Environment(\.locale) private var locale

    var body: some View {
        if let title = shown.title(locale: locale) {
            HStack(spacing: Metrics.s) {
                Image(systemName: "calendar")
                    .accessibilityHidden(true)
                Text(verbatim: title)
                    .contentTransition(.numericText())
                if shown.isWorking {
                    ProgressView().controlSize(.small)
                        .accessibilityHidden(true)
                }
            }
            .font(.app(.callout).weight(.semibold))
            .foregroundStyle(Calm.quietInk)
            .padding(.horizontal, Metrics.m)
            .padding(.vertical, Metrics.s)
            .background(Calm.quiet, in: Capsule())
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("The day you can stop")
            .accessibilityValue(Text(verbatim: title))
        }
    }
}
