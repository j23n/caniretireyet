import Glance
import Model
import Planner
import SwiftUI

// What if (UI.md, "What if"): three levers on top of the plan, when you
// stop working, take-home pay while working and spending a month in
// retirement, and six ideas to try beside them (``PlanIdeaList``). Moving
// one moves your date: once the levers rest, a quick estimate runs, then
// every run, and the date and the chart follow. On iPhone a sheet under your
// date; on the Mac and iPad a card beside it. *Apply to Base case* writes
// what's tried into the plan, *Save as a New Plan…* keeps it as a plan of
// its own, *Reset* throws it away. What if comes with Plus: without it the
// levers rest, and *Move the Levers…* opens the paywall (UI.md, "Plus").

/// The three levers, each with its name and value over its slider, and
/// what the plan says under it ("As planned: 3.000 € in every retired
/// chapter.").
struct PlanLeverRows: View {
    let session: PlanSession

    @Environment(PlusStore.self) private var plus
    @Environment(\.locale) private var locale

    private var words: PlanWords { PlanWords(currency: session.currency, locale: locale) }

    var body: some View {
        if let model = session.whatIfModel {
            VStack(alignment: .leading, spacing: Metrics.l) {
                ForEach(PlanWhatIfSlider.allCases) { slider in
                    row(slider, model: model)
                }
            }
            #if os(iOS)
            // A light tap when the levers move the earliest age (UI.md, "Haptics").
            .sensoryFeedback(.selection, trigger: session.whatIfResults?.headline.earliestAge)
            #endif
        }
    }

    /// The lever's value in the session: the value shown, and moving it
    /// moves the what-if (``PlanSession/set(_:to:)``).
    private func binding(_ slider: PlanWhatIfSlider) -> Binding<Double> {
        Binding(get: { session.whatIfModel?.value(slider) ?? 0 }, set: { session.set(slider, to: $0) })
    }

    private func row(_ slider: PlanWhatIfSlider, model: PlanWhatIfModel) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                Text(slider.title)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: Metrics.s)
                value(slider, model: model)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(model.isChanged(slider) ? Palette.accent : Palette.ink)
                    .lineLimit(1)
                    .fixedSize()
            }
            Slider(value: binding(slider), in: model.range(slider), step: slider.step)
                .disabled(!model.isAvailable(slider) || !session.canEdit || !plus.has(.whatIf))
                .accessibilityLabel(Text(slider.title))
            AmountSentenceText(planned(slider, model: model))
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The lever's value: the age, or "As early as you can"; the change in
    /// pay, or "As planned"; spending a month.
    @ViewBuilder
    private func value(_ slider: PlanWhatIfSlider, model: PlanWhatIfModel) -> some View {
        let number = model.value(slider)
        switch slider {
        case .retirementAge:
            if !model.isChanged(slider) && model.planRetiresEarliest {
                Text("As early as you can")
            } else {
                Text(verbatim: "\(Int(wholeNumber: number))")
                    .monospacedDigit()
                    .privacySensitiveInFeedback()
            }
        case .takeHome:
            if model.isChanged(slider) {
                AmountSentenceText(words.signedAmount(Decimal(wholeNumber: number)))
                    .monospacedDigit()
            } else if model.isAvailable(slider) {
                Text("As planned")
            } else {
                Text("No pay set")
                    .foregroundStyle(Palette.secondaryInk)
            }
        case .spending:
            AmountText(Decimal(wholeNumber: number), currency: session.currency)
        }
    }

    /// What the plan says, under the lever.
    private func planned(_ slider: PlanWhatIfSlider, model: PlanWhatIfModel) -> AmountSentence {
        switch slider {
        case .retirementAge:
            guard let age = model.planRetirementAge else { return "Once calculated, the plan's age." }
            let earliest = model.results.flatMap { LastMonday($0.headline)?.age } ?? age
            return model.planRetiresEarliest ? "As planned: as early as you can, now \(earliest)."
                : AmountSentence("As planned: at \(age).")
        case .takeHome:
            let pay = model.planTakeHome
            guard !pay.isEmpty else { return "Set take-home pay in a working chapter to move it." }
            let change = model.whatIf.takeHomeChange ?? 0
            let list = pay.map { words.amount(max(0, $0 + change)) }.joined(separator: ", then ")
            return change == 0 ? "As planned: \(list) a month."
                : "A month, on top of each working chapter: \(list)."
        case .spending:
            return "As planned: \(words.monthly(model.planSpending)) in every retired chapter."
        }
    }
}

/// *Apply to Base case*, *Save as a New Plan…* and *Reset*, once a lever
/// has moved; *Move the Levers…* without Plus.
struct PlanLeverButtons: View {
    let session: PlanSession
    /// Called once the levers are applied or saved, e.g. to close the sheet.
    var onDone: () -> Void = {}

    @Environment(PlusStore.self) private var plus
    @State private var isNaming = false

    private var name: String { session.plan?.name ?? "the plan" }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            if session.hasWhatIf {
                Button {
                    session.applyWhatIf()
                    onDone()
                } label: {
                    Text("Apply to \(name)")
                        .frame(maxWidth: .infinity)
                        .privacySensitiveInFeedback()
                }
                .buttonStyle(.borderedProminent)
                .disabled(!session.canEdit)
                Button {
                    plus.unlock(.morePlans) { isNaming = true }
                } label: {
                    Text("Save as a New Plan…")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!session.canEdit)
            } else if !plus.has(.whatIf) {
                Button("Move the Levers…") { plus.unlock(.whatIf) {} }
                    .buttonStyle(.bordered)
            }
        }
        .planSaveAsPlan(session: session, isPresented: $isNaming, onSaved: onDone)
    }
}

/// What if on the Mac and iPad: a card beside your date, its title with
/// *Reset* and a spinner while the date updates, the levers, the ideas, and
/// their buttons. The chart and the tiles on the page follow them.
struct PlanLeversCard: View {
    let session: PlanSession

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("What if")
                        .font(.app(.headline))
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("Move or pick something and the chart follows.")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
                if session.isRunningWhatIf {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Updating your date")
                }
                Spacer(minLength: Metrics.s)
                if session.hasWhatIf {
                    Button("Reset") { session.reset() }
                        .buttonStyle(.borderless)
                        .font(.app(.subheadline))
                }
            }
            PlanLeverRows(session: session)
            Divider()
            Text("Or try one of these")
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.secondaryInk)
                .accessibilityAddTraits(.isHeader)
            PlanIdeaList(session: session)
            PlanLeverButtons(session: session)
        }
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
    }
}

/// Your last Monday with what's tried, at the top of What if's sheet: how
/// far it moved, the date and the age, and the idea being tried or the date
/// it was.
private struct PlanWhatIfAnswerCard: View {
    let session: PlanSession

    @Environment(\.locale) private var locale

    var body: some View {
        let words = PlanAnswerWords(session: session, locale: locale)
        Card {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                LineOrStack(
                    Text(PlanResultsText.dayTitle(in: session.shownPlan, withWhatIf: session.hasWhatIf))
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk),
                    HStack(spacing: Metrics.s) {
                        if session.isRunningWhatIf || session.whatIfIsOutOfDate {
                            ProgressView()
                                .controlSize(.small)
                                .accessibilityLabel("Updating your date")
                        }
                        if let move = words.leverMove { PlanMoveChip(move: move) }
                    },
                    spread: true)
                Text(verbatim: words.dateAndAge ?? words.placeholder)
                    .font(.figure)
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .opacity(words.dims ? Metrics.dimmedOpacity : 1)
                    .privacySensitiveInFeedback()
                Group {
                    if session.hasWhatIf, let error = session.runError {
                        Text(verbatim: error)
                            .foregroundStyle(Palette.critical)
                            .privacySensitiveInFeedback()
                    } else if let idea = session.triedIdea {
                        AmountSentenceText(IdeaWords.tried(idea, currency: session.currency, locale: locale))
                    } else if session.hasWhatIf, let base = session.baseResults {
                        Text(verbatim: "Was \(PlanChangeSummary.dateAndAge(base.headline, locale: locale)).")
                            .privacySensitiveInFeedback()
                    } else {
                        Text("Move a lever or pick an idea to see what it does to your date.")
                    }
                }
                .font(.app(.subheadline))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// What if on iPhone, in a sheet: your last Monday with what's tried, the
/// levers, the ideas, and their buttons. *Reset* throws it away; *Done*
/// closes the sheet with it as it is, so Ahead shows that date and its
/// chart until it's reset.
struct PlanWhatIfSheet: View {
    let session: PlanSession

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.m) {
                    PlanWhatIfAnswerCard(session: session)
                    PlanLeverRows(session: session).onCard()
                    Card("Or try one of these") { PlanIdeaList(session: session) }
                    PlanLeverButtons(session: session) { dismiss() }
                }
                .padding(.horizontal, Metrics.l)
                .padding(.vertical, Metrics.s)
            }
            .background(Palette.page)
            .navigationTitle("What if")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { session.reset() }
                        .disabled(!session.hasWhatIf)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 600)
        #endif
        .fullHeightSheet()
    }
}

#Preview("What if") {
    PlanPreviewHost(model: AppModel.preview()) { session in
        PlanWhatIfSheet(session: session)
    }
}

#Preview("Levers") {
    PlanPreviewHost(model: AppModel.preview()) { session in
        ScrollView {
            PlanLeversCard(session: session)
                .padding()
        }
        .background(Palette.page)
    }
}
