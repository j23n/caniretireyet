import Model
import SwiftUI

// What the sheets of *Try a change* share (UI.md, "Try a change").

/// An age to drag, with the first and the last one under the slider.
struct AgeSlider: View {
    let title: String
    let age: Int
    let ages: ClosedRange<Int>
    let set: (Int) -> Void

    var body: some View {
        if ages.lowerBound < ages.upperBound {
            let dragged = Binding(get: { Double(min(max(age, ages.lowerBound), ages.upperBound)) },
                                  set: { set(Int($0.rounded())) })
            let range = Double(ages.lowerBound)...Double(ages.upperBound)
            VStack(spacing: Metrics.xs) {
                // Without `step`, which draws a mark at every step on the Mac.
                Slider(value: dragged, in: range) { Text(verbatim: title) }
                    .labelsHidden()
                    .accessibilityRepresentation {
                        Slider(value: dragged, in: range, step: 1) { Text(verbatim: title) }
                            .accessibilityValue(Text(verbatim: "\(age)"))
                    }
                HStack {
                    Text(verbatim: "\(ages.lowerBound)")
                    Spacer()
                    Text(verbatim: "\(ages.upperBound)")
                }
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .accessibilityHidden(true)
            }
            .privacySensitiveInFeedback()
        }
    }
}

/// Said in place of what a plan can't work out without your age.
struct BirthDateNote: View {
    var body: some View {
        Text("Add your birth date in Settings first. The plan needs it to work out a date.")
            .font(.app(.callout))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .onCard()
    }
}

/// Said in place of what needs a day to stop on.
struct NoDayNote: View {
    let shown: StopDayShown

    var body: some View {
        Text(verbatim: Self.words(shown))
            .font(.app(.callout))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .onCard()
    }

    static func words(_ shown: StopDayShown) -> String {
        shown.day == .never ? "With this plan there's no date yet. Spending less or earning more brings one."
            : shown.isWorking ? "Working out the date…"
            : "The plan needs calculating first."
    }
}
