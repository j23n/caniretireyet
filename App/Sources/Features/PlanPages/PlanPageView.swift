import Model
import SwiftUI

/// A page behind Ahead (UI.md, "The pages behind Ahead"): its cards in one
/// column, with the eye in the bar. It covers Ahead, so it keeps the plan
/// calculated itself.
struct PlanPageView<Content: View>: View {
    let title: String
    /// The plan it's about.
    let planID: PlanID
    @ViewBuilder var content: Content

    @Environment(\.pageLayout) private var layout

    init(_ title: String, planID: PlanID, @ViewBuilder content: () -> Content) {
        self.title = title
        self.planID = planID
        self.content = content()
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                content
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .keepsPlanUpToDate(planID)
        .navigationTitle(Text(verbatim: title))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }
}

/// A page behind Ahead where moving something shows what it does to your
/// last Monday before the plan has it: the change is the page's own
/// ``TrialStore``, which `content` finds in the environment, with *Apply to
/// Base case* and *Reset* under it once there is one.
struct PlanTrialPage<Content: View>: View {
    let title: String
    let planID: PlanID
    /// The page's cards, for the plan with the change.
    let content: (PlanDocument) -> Content

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans

    init(_ title: String, planID: PlanID, @ViewBuilder content: @escaping (PlanDocument) -> Content) {
        self.title = title
        self.planID = planID
        self.content = content
    }

    var body: some View {
        PlanPageView(title, planID: planID) {
            Trying(planID: planID, trials: TrialStore(library: library, plans: plans), content: content)
                .id(planID)
        }
    }

    private struct Trying: View {
        let planID: PlanID
        let content: (PlanDocument) -> Content

        @Environment(LibraryStore.self) private var library
        @State private var trials: TrialStore

        init(planID: PlanID, trials: TrialStore, content: @escaping (PlanDocument) -> Content) {
            self.planID = planID
            self.content = content
            _trials = State(initialValue: trials)
        }

        var body: some View {
            if let plan = trials.plan(planID) {
                VStack(alignment: .leading, spacing: Metrics.m) {
                    if let notice = trials.notice {
                        StatusBanner(.error, "The change wasn't kept", message: notice, personal: .message)
                    }
                    content(plan)
                    if trials.trial != nil { buttons(plan) }
                }
                .environment(trials)
                .onChange(of: library.revision) { trials.libraryChanged() }
            }
        }

        private func buttons(_ plan: PlanDocument) -> some View {
            VStack(spacing: Metrics.s) {
                Button {
                    trials.keep()
                } label: {
                    Text(verbatim: "Apply to \(plan.name)")
                        .frame(maxWidth: .infinity)
                        .privacySensitiveInFeedback()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!library.canEdit || trials.outcome.hasFailed)
                Button {
                    trials.undo()
                } label: {
                    Text("Reset").frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
        }
    }
}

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
            : "The plan needs calculating first. Ahead shows the date once it is."
    }
}
