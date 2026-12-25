import Glance
import Model
import Planner
import SwiftUI

/// The levers of *Try a change* (UI.md, "Earn or spend differently"):
/// when you stop working, take-home pay until then and spending a month in
/// retirement, each with its value over its slider and, once it's moved,
/// what the plan says. Moving one tries it (``TrialStore``). They come with
/// Plus: without it they rest, and *Move the Levers…* opens the paywall.
struct PlanLeverRows: View {
    let planID: PlanID

    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials
    @Environment(PlusStore.self) private var plus
    @Environment(\.locale) private var locale

    var body: some View {
        if let levers = trials.levers(planID) {
            VStack(alignment: .leading, spacing: Metrics.l) {
                ForEach(PlanLever.allCases) { lever in
                    row(lever, levers: levers)
                }
                if !plus.has(.tryChanges) {
                    Button("Move the Levers…") { plus.unlock(.tryChanges) {} }
                        .buttonStyle(.bordered)
                }
            }
            #if os(iOS)
            // A light tap when the levers move the date (UI.md, "Haptics").
            .sensoryFeedback(.selection, trigger: trials.outcome.effect?.after)
            #endif
        }
    }

    private func row(_ lever: PlanLever, levers: PlanLevers) -> some View {
        let words = LeverWords(currency: library.baseCurrency, locale: locale)
        return VStack(alignment: .leading, spacing: 2) {
            ValueSlider(title: LeverWords.title(lever), value: words.value(lever, levers: levers),
                        position: levers.value(lever), range: levers.range(lever), step: lever.step) { value in
                trials.move(planID) { $0.setting(lever, to: value) }
            }
            .disabled(!levers.isAvailable(lever) || !library.canEdit || !plus.has(.tryChanges))
            if let planned = words.planned(lever, levers: levers) {
                AmountSentenceText(planned)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        // An age isn't an amount, which hides itself.
        .privacySensitiveInFeedback()
    }
}

/// The words of ``PlanLeverRows``.
struct LeverWords {
    var currency: CurrencyCode
    var locale: Locale = .current

    static func title(_ lever: PlanLever) -> String {
        switch lever {
        case .retirementAge: "Stop working at"
        case .takeHome: "Take-home pay, until you stop"
        case .spending: "Spending, in retirement"
        }
    }

    /// The lever's value: the age, or "As early as you can"; pay and
    /// spending a month.
    func value(_ lever: PlanLever, levers: PlanLevers) -> AmountSentence {
        switch lever {
        case .retirementAge:
            levers.draft.retirement.age.age.map { AmountSentence("\($0)") } ?? "As early as you can"
        case .takeHome:
            levers.isAvailable(.takeHome) ? amount(levers.value(.takeHome)) : "No pay set"
        case .spending:
            amount(levers.value(.spending))
        }
    }

    /// What the plan says, once the lever is moved: "As planned: 6.833 €".
    /// With pay in more than one phase, what moving it does to each.
    func planned(_ lever: PlanLever, levers: PlanLevers) -> AmountSentence? {
        if lever == .takeHome, !levers.isAvailable(.takeHome) {
            return "Set take-home pay in a working chapter to move it."
        }
        guard levers.isChanged(lever) else { return nil }
        switch lever {
        case .retirementAge:
            return levers.saved.retirement.age.age.map { AmountSentence("As planned: at \($0)") }
                ?? "As planned: as early as you can"
        case .takeHome where levers.plannedTakeHome.count > 1:
            let change = Decimal(wholeNumber: levers.value(.takeHome) - levers.planned(.takeHome))
            let pay = levers.plannedTakeHome.map { amount(max(0, $0 + change).doubleValue) }
            return "In each working chapter: \(pay.joined(separator: ", then "))"
        case .takeHome, .spending:
            return "As planned: \(amount(levers.planned(lever)))"
        }
    }

    private func amount(_ value: Double) -> AmountSentence {
        .amount(AmountFormat.amount(Decimal(wholeNumber: value), currency: currency, locale: locale))
    }
}

#Preview("Levers") {
    ScrollView {
        PlanLeverRows(planID: "base").onCard().padding()
    }
    .background(Palette.page)
    .previewEnvironment()
}
