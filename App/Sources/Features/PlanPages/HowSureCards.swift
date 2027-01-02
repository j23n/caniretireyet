import Model
import Planner
import SwiftUI

/// How sure your last Monday is (UI.md, "How sure it has to be"): the
/// futures the plan works in as a hundred cells, how many it has to work
/// in, and spending less after bad years. Changing either tries it
/// (``TrialStore``).
struct HowSureCards: View {
    let planID: PlanID

    @Environment(TrialStore.self) private var trials

    var body: some View {
        if let plan = trials.plan(planID) { HowSureContent(plan: plan) }
    }
}

private struct HowSureContent: View {
    /// The plan, with the change being tried.
    let plan: PlanDocument

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(\.locale) private var locale
    @State private var chance: StopChance?
    /// The day with flexible spending the other way round.
    @State private var other: StopDay?

    /// What the chance is worked out from; no day while it's being worked out.
    private struct Basis: Equatable {
        var plan: PlanDocument
        var revision: Int
        var day: StopDay?
    }

    var body: some View {
        let shown = StopDayShown.of(plan.id, trials: trials, plans: plans)
        let basis = Basis(plan: plan, revision: library.revision, day: shown.isWorking ? nil : shown.day)
        LastMondayCard(change: .of(plan.id, trials: trials, plans: plans, library: library),
                       note: shown.day == .never ? nil : chance.map {
            "In \($0.worksOf100) of 100 futures your money lasts to \(plan.effectiveEndAge)."
        })
        futures(day: shown.day)
        level
        flexible
            .task(id: basis) { await find(basis) }
    }

    // MARK: The futures

    private func futures(day: StopDay?) -> some View {
        Card {
            Text(verbatim: chance.map { "It works in \($0.worksOf100) of 100 futures" }
                ?? "Working out how sure it is…")
                .font(.app(.title3).bold())
                .foregroundStyle(chance == nil ? Palette.secondaryInk : Palette.ink)
                .contentTransition(.numericText())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .privacySensitiveInFeedback()
            FutureCells(works: chance?.worksOf100)
                .privacySensitiveInFeedback()
            if let chance {
                Text(verbatim: HowSureWords.caption(chance, day: day, endAge: plan.effectiveEndAge, locale: locale))
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            }
        }
    }

    // MARK: What moves it

    private var level: some View {
        let percent = (plan.simulation.effectiveConfidence.doubleValue * 100).rounded()
        return Card {
            ValueSlider(title: "It has to work in", value: AmountSentence("\(Int(percent)) of 100"),
                        position: percent, range: 60...98, step: 1) { value in
                let confidence = Decimal(Int(value)) / 100
                trials.change(plan.id) { draft in
                    let before = library.library.plans[plan.id]?.simulation.confidence
                    draft.simulation.confidence = confidence == (before ?? PlanSimulation.defaultConfidence)
                        ? before : confidence
                }
            }
            .privacySensitiveInFeedback()
            Text("Ask for more and you work longer.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
        }
        .disabled(!library.canEdit)
    }

    private var flexible: some View {
        let rule = plan.spending.flexible ?? FlexibleSpending()
        let cut = AmountFormat.percent(rule.effectiveCut, digits: 0, locale: locale)
        let floor = AmountFormat.percent(rule.effectiveFloor, digits: 0, locale: locale)
        let other = HowSureWords.other(other, isOn: plan.spending.planFlexibleOn, locale: locale)
        return Card {
            Toggle(isOn: Binding(
                get: { plan.spending.planFlexibleOn },
                set: { isOn in trials.change(plan.id) { $0.spending.planFlexibleOn = isOn } }
            )) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Spend \(cut) less after bad years")
                        .font(.app(.body).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                    Text(verbatim: ["Never below \(floor) of your spending once you stop.", other]
                        .compactMap { $0 }.joined(separator: " "))
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
            }
            .toggleStyle(.rowSwitch)
        }
        .disabled(!library.canEdit)
    }

    /// The chance first, then the other day, both with the plan's 10,000 futures.
    private func find(_ basis: Basis) async {
        guard let day = basis.day else { return }
        let snapshot = library.library
        let options = PlannerOptions(today: library.asOfDate)
        let found = try? await Planner.chance(ofStopping: day, plan: basis.plan, library: snapshot, options: options)
        guard !Task.isCancelled else { return }
        // With a change the plan can't run with, your last Monday's card says why.
        if let found { chance = found }
        other = nil
        var turned = basis.plan
        turned.spending.planFlexibleOn.toggle()
        let turnedDay = try? await Planner.stopDay(of: turned, library: snapshot, near: day.date, options: options)
        guard !Task.isCancelled else { return }
        other = turnedDay
    }
}

/// A hundred futures, twenty in a row: the ones that work first. Grey until
/// they're known.
private struct FutureCells: View {
    let works: Int?

    var body: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 5) {
            ForEach(0..<5, id: \.self) { row in
                GridRow {
                    ForEach(0..<20, id: \.self) { column in
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(color(row * 20 + column))
                            .frame(maxWidth: .infinity)
                            .frame(height: 20)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func color(_ index: Int) -> Color {
        guard let works else { return CategoryTint.neutral.surface }
        return index < works ? Palette.accent : CategoryTint(.orange).accent
    }
}

/// The words of ``HowSureCards``.
enum HowSureWords {
    /// "In the orange ones the money runs out, around age 78. In the others
    /// it lasts past 95."
    static func caption(_ chance: StopChance, day: StopDay?, endAge: Int, locale: Locale = .current) -> String {
        var text = ""
        if day == .never {
            text = "No day is sure enough, so this is the last one tried, "
                + "\(AmountFormat.longDate(chance.day, locale: locale)). "
        }
        guard let age = chance.runsOutAt else { return text + "The money lasts past \(endAge) in all of them." }
        text += "In the orange ones the money runs out, around age \(age)."
        return chance.worksOf100 == 0 ? text : text + " In the others it lasts past \(endAge)."
    }

    /// The day with flexible spending the other way round: "With it your
    /// last Monday is 28 September 2043."
    static func other(_ day: StopDay?, isOn: Bool, locale: Locale = .current) -> String? {
        let start = isOn ? "Without it" : "With it"
        return switch day {
        case .monday(let date): "\(start) your last Monday is \(AmountFormat.longDate(date, locale: locale))."
        case .now: "\(start) you could stop today."
        case .never: "\(start) there's no date."
        case nil: nil
        }
    }
}

#Preview("How sure it has to be") {
    TrySheet("How sure it has to be") { HowSureCards(planID: "base") }.previewEnvironment()
}
