import Model
import Planner
import SwiftUI

/// Something ahead (UI.md, "Something ahead"): one thing you'll pay for,
/// once or every month, and what it does to the day you could stop.
/// *Try It in Your Plan* makes it the change being tried (``TrialStore``).
struct SomethingAheadScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(\.pageLayout) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let saved = library.mainPlan ?? library.sortedPlans.first, let plan = trials.plan(saved.id) {
                    if let birthDate = library.settings.person?.birthDate {
                        SomethingAheadForm(plan: plan, birthDate: birthDate,
                                           start: plan.startDate(in: library.library, today: library.asOfDate),
                                           shown: .of(saved.id, trials: trials, plans: plans))
                    } else {
                        BirthDateNote()
                    }
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Something Ahead")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        #endif
    }
}

private struct SomethingAheadForm: View {
    let plan: PlanDocument
    let birthDate: CalendarDate
    let start: CalendarDate
    let shown: StopDayShown

    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    @State private var kind = AheadKind.all[0]
    @State private var name = ""
    @State private var rhythm = SomethingAhead.Rhythm.once
    /// What it costs, once each has been dragged; else the plan's share.
    @State private var amounts: [SomethingAhead.Rhythm: Decimal] = [:]
    @State private var year: Int?
    @State private var effect: TrialEffect?
    /// The basis ``effect`` is for.
    @State private var found: Basis?

    /// What the effect is worked out from.
    private struct Basis: Equatable {
        var plan: PlanDocument
        var item: SomethingAhead
        var revision: Int
        var day: StopDay?
    }

    var body: some View {
        let basis = Basis(plan: plan, item: item, revision: library.revision, day: shown.isWorking ? nil : shown.day)
        header(isWorking: found != basis)
        what
        Picker("How often", selection: $rhythm) {
            Text("Once").tag(SomethingAhead.Rhythm.once)
            Text("Every Month").tag(SomethingAhead.Rhythm.monthly)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        sliders
        Button {
            let item = item
            let settings = library.settings
            trials.change(plan.id) { item.add(to: &$0, start: start, settings: settings) }
            navigation.planPath = NavigationPath()
        } label: {
            Text("Try It in Your Plan").frame(maxWidth: .infinity)
        }
        .buttonStyle(.calm(.main))
        .disabled(!library.canEdit || item.amount <= 0)
        .task(id: basis) { await find(basis) }
    }

    private var item: SomethingAhead {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return SomethingAhead(name: trimmed.isEmpty ? kind.name : trimmed, emoji: kind.emoji, rhythm: rhythm,
                              amount: amounts[rhythm] ?? AheadAmounts.first(rhythm, plan: plan), year: shownYear)
    }

    private var years: ClosedRange<Int> { SomethingAhead.years(for: plan, start: start, birthDate: birthDate) }

    private var shownYear: Int { min(max(year ?? start.year + 5, years.lowerBound), years.upperBound) }

    // MARK: What it does

    private func header(isWorking: Bool) -> some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            HStack {
                Text(verbatim: kind.emoji)
                    .font(.app(.largeTitle))
                    .accessibilityHidden(true)
                Spacer()
                if isWorking {
                    ProgressView().controlSize(.small).tint(.white)
                        .accessibilityLabel("Working out what this changes")
                }
            }
            Text(verbatim: effect.map { TrialWords.text($0, locale: locale) } ?? "Working it out…")
                .font(.app(.title).bold())
                .contentTransition(.numericText())
            if let text = effect.flatMap({ AheadWords.stop($0, locale: locale) }) {
                Text(verbatim: text).font(.app(.callout))
            }
        }
        .privacySensitiveInFeedback()
        .fixedSize(horizontal: false, vertical: true)
        .foregroundStyle(.white)
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Calm.accent, in: RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: What it is

    private var what: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text("What is it?")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .accessibilityHidden(true)
            TextField("What is it?", text: $name, prompt: Text(verbatim: kind.name))
                .textFieldStyle(.plain)
                .font(.app(.title3).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .frame(minHeight: Calm.touchTarget)
                .privacySensitiveInFeedback()
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Metrics.s), count: 5),
                      spacing: Metrics.s) {
                ForEach(AheadKind.all) { other in
                    emoji(other)
                }
            }
        }
        .calmCard()
    }

    private func emoji(_ other: AheadKind) -> some View {
        let shape = RoundedRectangle(cornerRadius: Calm.blockRadius, style: .continuous)
        return Button {
            kind = other
        } label: {
            Text(verbatim: other.emoji)
                .font(.app(.title2))
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(other == kind ? Calm.accent : Palette.page, in: shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: other.name))
        .accessibilityAddTraits(other == kind ? .isSelected : [])
    }

    // MARK: How much and when

    private var sliders: some View {
        let amount = item.amount
        return VStack(alignment: .leading, spacing: Metrics.l) {
            switch rhythm {
            case .once:
                let limit = AheadAmounts.limit(plan)
                let text = AmountFormat.amount(amount, currency: library.settings.baseCurrency, locale: locale)
                CalmSlider(title: "How much", value: .amount(text), position: amount.doubleValue,
                           range: 0...limit.doubleValue, step: AheadAmounts.step(plan)) {
                    amounts[.once] = Decimal(Int($0))
                }
            case .monthly:
                CalmMonthlySlider(title: "How much", amount: amount,
                                  limit: CalmMonthlySlider.limit(for: plan.spending.working / 24)) {
                    amounts[.monthly] = $0
                }
            }
            CalmSlider(title: rhythm == .once ? "When" : "From",
                       value: AmountSentence("\(String(shownYear)), at \(shownYear - birthDate.year)"),
                       position: Double(shownYear), range: Double(years.lowerBound)...Double(years.upperBound + 1),
                       step: 1) {
                year = min(Int($0), years.upperBound)
            }
            .privacySensitiveInFeedback()
        }
        .calmCard()
    }

    /// Waits a moment, so a slider being dragged doesn't start a search at every step.
    private func find(_ basis: Basis) async {
        guard let day = basis.day else { return }
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        var trial = PlanTrial(basis.plan)
        basis.item.add(to: &trial.draft, start: start, settings: library.settings)
        let result = try? await Planner.effect(of: trial, library: library.library, before: day,
                                               options: PlannerOptions(today: library.asOfDate))
        guard !Task.isCancelled else { return }
        effect = result
        found = basis
    }
}

/// The emojis to pick from, each with the name it has until you type one.
struct AheadKind: Identifiable, Hashable {
    let emoji: String
    let name: String

    var id: String { emoji }

    static let all = [
        AheadKind(emoji: "⛵️", name: "A small boat"), AheadKind(emoji: "🎹", name: "Piano lessons"),
        AheadKind(emoji: "🐕", name: "A dog"), AheadKind(emoji: "🎓", name: "A course"),
        AheadKind(emoji: "💍", name: "A wedding"), AheadKind(emoji: "🏕️", name: "A long trip"),
        AheadKind(emoji: "🦷", name: "The dentist"), AheadKind(emoji: "🚐", name: "A camper van"),
        AheadKind(emoji: "🍷", name: "A big party"), AheadKind(emoji: "🎸", name: "A guitar"),
    ]
}

/// The amounts of something ahead, in proportion to a plan's spending.
enum AheadAmounts {
    /// The most the slider goes to for something paid once: about five
    /// years of spending, to one significant figure.
    static func limit(_ plan: PlanDocument) -> Decimal {
        let five = max(plan.spending.working.doubleValue * 5, 10_000)
        let size = pow(10, log10(min(five, 1e15)).rounded(.down))
        return Decimal(Int((five / size).rounded(.up) * size))
    }

    static func step(_ plan: PlanDocument) -> Double { limit(plan).doubleValue / 200 }

    /// What it starts at: a third of a year's spending once, or a
    /// twentieth of a month's every month, on the slider's steps.
    static func first(_ rhythm: SomethingAhead.Rhythm, plan: PlanDocument) -> Decimal {
        let yearly = plan.spending.working.doubleValue
        switch rhythm {
        case .once:
            let step = step(plan)
            return Decimal(Int(max(1, (yearly / 3 / step).rounded()) * step))
        case .monthly:
            return Decimal(max(1, Int((yearly / 12 / 20 / 10).rounded())) * 10)
        }
    }
}

/// The words of ``SomethingAheadScreen``.
enum AheadWords {
    /// "You'd stop on 6 June 2044.", when the headline doesn't say the day.
    static func stop(_ effect: TrialEffect, locale: Locale = .current) -> String? {
        guard effect.mondaysSooner != nil, case .monday(let date) = effect.after else { return nil }
        return "You’d stop on \(AmountFormat.longDate(date, locale: locale))."
    }
}

#Preview("Something ahead") {
    NavigationStack { SomethingAheadScreen() }.previewEnvironment()
}
