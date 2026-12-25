import Model
import Planner
import SwiftUI

/// Something ahead (UI.md, "Something ahead"): one thing you'll pay for,
/// once or every month from a year on, and what it does to your last
/// Monday. *Add* puts it into the plan.
struct SomethingAheadSheet: View {
    let session: PlanSession

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var kind = AheadKind.all[0]
    @State private var name = ""
    @State private var rhythm = SomethingAhead.Rhythm.monthly
    /// What it costs, once each has been dragged; else the plan's share.
    @State private var amounts: [SomethingAhead.Rhythm: Decimal] = [:]
    @State private var year: Int?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.m) {
                    if let plan = session.plan {
                        if let birthDate = library.settings.person?.birthDate {
                            content(plan, birthDate: birthDate)
                        } else {
                            BirthDateNote()
                        }
                    }
                }
                .padding(.horizontal, Metrics.l)
                .padding(.vertical, Metrics.s)
            }
            .background(Palette.page)
            .navigationTitle("Something Ahead")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { add() }
                        .disabled(!session.canEdit || (item?.amount ?? 0) <= 0)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 560)
        #endif
        .fullHeightSheet()
    }

    @ViewBuilder
    private func content(_ plan: PlanDocument, birthDate: CalendarDate) -> some View {
        AheadEffectCard(plan: plan, item: item, start: start(plan))
        what
        Picker("How often", selection: $rhythm) {
            Text("Once").tag(SomethingAhead.Rhythm.once)
            Text("Every Month").tag(SomethingAhead.Rhythm.monthly)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        if let item { sliders(plan, item: item, birthDate: birthDate) }
    }

    private func start(_ plan: PlanDocument) -> CalendarDate {
        plan.startDate(in: library.library, today: library.asOfDate)
    }

    private func years(_ plan: PlanDocument, birthDate: CalendarDate) -> ClosedRange<Int> {
        SomethingAhead.years(for: plan, start: start(plan), birthDate: birthDate)
    }

    /// What's on the sheet; `nil` without a birth date.
    private var item: SomethingAhead? {
        guard let plan = session.plan, let birthDate = library.settings.person?.birthDate else { return nil }
        let years = years(plan, birthDate: birthDate)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return SomethingAhead(name: trimmed.isEmpty ? kind.name : trimmed, emoji: kind.emoji, rhythm: rhythm,
                              amount: amounts[rhythm] ?? AheadAmounts.first(rhythm, plan: plan),
                              year: min(max(year ?? start(plan).year + 5, years.lowerBound), years.upperBound))
    }

    private func add() {
        guard let plan = session.plan, let item, item.amount > 0 else { return }
        let start = start(plan), settings = library.settings
        session.edit { item.add(to: &$0, start: start, settings: settings) }
        session.saveNow()
        dismiss()
    }

    // MARK: What it is

    private var what: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                Text("What is it?")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .accessibilityHidden(true)
                TextField("What is it?", text: $name, prompt: Text(verbatim: kind.name))
                    .textFieldStyle(.plain)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .padding(.horizontal, Metrics.m)
                    .frame(minHeight: Metrics.touchTarget)
                    .overlay {
                        RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
                            .strokeBorder(Palette.border)
                    }
                    .privacySensitiveInFeedback()
            }
            HStack(spacing: Metrics.s) {
                ForEach(AheadKind.all) { emoji($0) }
            }
        }
        .onCard()
    }

    private func emoji(_ other: AheadKind) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        return Button {
            kind = other
        } label: {
            Text(verbatim: other.emoji)
                .font(.app(.title3))
                .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget)
                .background(other == kind ? Palette.accent.opacity(0.2) : Palette.page, in: shape)
                .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: other.name))
        .accessibilityAddTraits(other == kind ? .isSelected : [])
    }

    // MARK: How much and when

    private func sliders(_ plan: PlanDocument, item: SomethingAhead, birthDate: CalendarDate) -> some View {
        let years = years(plan, birthDate: birthDate)
        return VStack(alignment: .leading, spacing: Metrics.l) {
            switch rhythm {
            case .once:
                let text = AmountFormat.amount(item.amount, currency: session.currency, locale: locale)
                ValueSlider(title: "How much", value: .amount(text), position: item.amount.doubleValue,
                            range: 0...AheadAmounts.limit(plan).doubleValue, step: AheadAmounts.step(plan)) {
                    amounts[.once] = Decimal(Int($0))
                }
            case .monthly:
                MonthlySlider(title: "How much", amount: item.amount,
                              limit: MonthlySlider.limit(for: plan.spending.working / 24)) {
                    amounts[.monthly] = $0
                }
            }
            ValueSlider(title: rhythm == .once ? "When" : "From",
                        value: AmountSentence("\(String(item.year)), at \(item.year - birthDate.year)"),
                        position: Double(item.year),
                        range: Double(years.lowerBound)...Double(years.upperBound + 1), step: 1) {
                year = min(Int($0), years.upperBound)
            }
            .privacySensitiveInFeedback()
        }
        .onCard()
    }
}

/// Your last Monday with something ahead in the plan, before it's added.
private struct AheadEffectCard: View {
    let plan: PlanDocument
    let item: SomethingAhead?
    let start: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @State private var effect: TrialEffect?
    /// The basis ``effect`` is for.
    @State private var found: Basis?

    /// What the effect is worked out from; no day while the plan's own is
    /// being worked out.
    private struct Basis: Equatable {
        var plan: PlanDocument
        var item: SomethingAhead?
        var revision: Int
        var day: StopDay?
    }

    var body: some View {
        let shown = StopDayShown.saved(plan.id, trials: trials, plans: plans)
        let basis = Basis(plan: plan, item: item, revision: library.revision, day: shown.isWorking ? nil : shown.day)
        LastMondayCard(change: LastMondayChange(day: effect?.after ?? shown.day, before: effect?.before, start: start,
                                                birthDate: library.settings.person?.birthDate, age: shown.age,
                                                isWorking: found != basis),
                       caption: "Your last Monday, with this")
            .task(id: basis) { await find(basis) }
    }

    /// Waits a moment, so a slider being dragged doesn't start a search at every step.
    private func find(_ basis: Basis) async {
        guard let day = basis.day, let item = basis.item else { return }
        try? await Task.sleep(for: .milliseconds(200))
        guard !Task.isCancelled else { return }
        var trial = PlanTrial(basis.plan)
        item.add(to: &trial.draft, start: start, settings: library.settings)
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
        AheadKind(emoji: "🐕", name: "A dog"), AheadKind(emoji: "🎹", name: "Piano lessons"),
        AheadKind(emoji: "⛵️", name: "A small boat"), AheadKind(emoji: "💍", name: "A wedding"),
        AheadKind(emoji: "🏕️", name: "A long trip"), AheadKind(emoji: "🚐", name: "A camper van"),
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

#Preview("Something ahead") {
    PlanPreviewHost(model: AppModel.preview()) { session in
        SomethingAheadSheet(session: session)
    }
}
