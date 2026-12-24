import Model
import Planner
import SwiftUI

/// How sure the main plan's day is (UI.md, "How sure"): the futures it
/// works in as a hundred cells, how many it has to work in, and spending
/// less after bad years. Changing either tries it (``TrialStore``).
struct HowSureScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var chance: StopChance?
    /// The day with flexible spending the other way round.
    @State private var other: StopDay?

    private var saved: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    /// What the chance is worked out from; no day while it's being worked out.
    private struct Basis: Equatable {
        var plan: PlanDocument?
        var revision: Int
        var day: StopDay?
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let saved, let plan = trials.plan(saved.id) {
                    let shown = StopDayShown.of(saved.id, trials: trials, plans: plans)
                    StopDayBadge(shown: shown)
                    futures(plan, shown: shown)
                    level(plan)
                    flexible(plan)
                    CalmRow("Shares and bonds", emoji: "⚖️", tint: BlockTint(.violet)) {
                        navigation.planPath.append(PlanPage.mix)
                    }
                    .calmCard()
                    .task(id: Basis(plan: plan, revision: library.revision, day: shown.isWorking ? nil : shown.day)) {
                        await find(plan, day: shown.isWorking ? nil : shown.day)
                    }
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("How Sure")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    // MARK: The futures

    @ViewBuilder
    private func futures(_ plan: PlanDocument, shown: StopDayShown) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text(verbatim: chance.map { "It works in \($0.worksOf100) of 100 futures" }
                ?? "Working out how sure it is…")
                .font(.app(.largeTitle).bold())
                .foregroundStyle(chance == nil ? Palette.secondaryInk : Palette.ink)
                .contentTransition(.numericText())
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            FutureCells(works: chance?.worksOf100)
            if let chance {
                Text(verbatim: HowSureWords.caption(chance, day: shown.day, endAge: plan.effectiveEndAge,
                                                    locale: locale))
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .privacySensitiveInFeedback()
    }

    // MARK: What moves it

    private func level(_ plan: PlanDocument) -> some View {
        let percent = (plan.simulation.effectiveConfidence.doubleValue * 100).rounded()
        return CalmSlider(title: "It has to work in", value: AmountSentence("\(Int(percent)) of 100"),
                          position: percent, range: 60...98, step: 1) { value in
            let confidence = Decimal(Int(value)) / 100
            trials.change(plan.id) { draft in
                let before = library.library.plans[plan.id]?.simulation.confidence
                draft.simulation.confidence = confidence == (before ?? PlanSimulation.defaultConfidence)
                    ? before : confidence
            }
        }
        .privacySensitiveInFeedback()
        .calmCard()
        .disabled(!library.canEdit)
    }

    private func flexible(_ plan: PlanDocument) -> some View {
        let rule = plan.spending.flexible ?? FlexibleSpending()
        let cut = AmountFormat.percent(rule.effectiveCut, digits: 0, locale: locale)
        let floor = AmountFormat.percent(rule.effectiveFloor, digits: 0, locale: locale)
        let other = HowSureWords.other(other, isOn: plan.spending.planFlexibleOn, locale: locale)
        return Toggle(isOn: Binding(
            get: { plan.spending.planFlexibleOn },
            set: { isOn in trials.change(plan.id) { $0.spending.planFlexibleOn = isOn } }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Spend \(cut) less after bad years")
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: ["Never below \(floor) of your budget once you stop.", other]
                    .compactMap { $0 }.joined(separator: " "))
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .fixedSize(horizontal: false, vertical: true)
            .privacySensitiveInFeedback()
        }
        .tint(Calm.accent)
        .calmCard()
        .disabled(!library.canEdit)
    }

    /// The chance first, then the other day, both with the plan's 10,000 futures.
    private func find(_ plan: PlanDocument, day: StopDay?) async {
        guard let day else { return }
        let snapshot = library.library
        let options = PlannerOptions(today: library.asOfDate)
        let found = try? await Planner.chance(ofStopping: day, plan: plan, library: snapshot, options: options)
        guard !Task.isCancelled else { return }
        // With a change the plan can't run with, the bar says why.
        if let found { chance = found }
        other = nil
        var turned = plan
        turned.spending.planFlexibleOn.toggle()
        let turnedDay = try? await Planner.stopDay(of: turned, library: snapshot, near: day.date, options: options)
        guard !Task.isCancelled else { return }
        other = turnedDay
    }
}

/// A hundred futures, ten in a row: the ones that work first. Grey until
/// they're known.
private struct FutureCells: View {
    let works: Int?

    var body: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach(0..<10, id: \.self) { row in
                GridRow {
                    ForEach(0..<10, id: \.self) { column in
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(color(row * 10 + column))
                            .frame(maxWidth: .infinity)
                            .frame(height: 28)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }

    private func color(_ index: Int) -> Color {
        guard let works else { return BlockTint.neutral.surface }
        return index < works ? Calm.accent : BlockTint(.orange).solid
    }
}

/// The words of ``HowSureScreen``.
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

    /// The day with flexible spending the other way round: "With it you
    /// could stop on 28 September 2043."
    static func other(_ day: StopDay?, isOn: Bool, locale: Locale = .current) -> String? {
        let start = isOn ? "Without it" : "With it"
        return switch day {
        case .monday(let date): "\(start) you could stop on \(AmountFormat.longDate(date, locale: locale))."
        case .now: "\(start) you could stop today."
        case .never: "\(start) there's no date."
        case nil: nil
        }
    }
}

#Preview("How sure") {
    NavigationStack { HowSureScreen() }.previewEnvironment()
}
