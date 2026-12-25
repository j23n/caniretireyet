import Model
import Planner
import SwiftUI

/// *Add a cost or income* (UI.md): one thing you'll pay for or get, once or
/// every month from a year on, and what it does to your last Monday. The
/// plan tries it as you change it (``TrialStore``): *Keep* puts it into the
/// plan, and closing the sheet without having touched it takes it back out.
/// While another plan's change is being tried, it waits for a touch, as
/// trying this one ends that.
struct SomethingAheadSheet: View {
    let planID: PlanID

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var isIncome = false
    @State private var kind = AheadKind.costs[0]
    @State private var name = ""
    @State private var rhythm = SomethingAhead.Rhythm.monthly
    /// What it costs, once each has been dragged; else the plan's share.
    @State private var amounts: [SomethingAhead.Rhythm: Decimal] = [:]
    @State private var year: Int?
    /// The last year of something monthly; `nil` to the plan's end.
    @State private var lastYear: Int?
    /// What it is in the plan being tried; `nil` while it isn't there.
    @State private var part: SomethingAhead.Part?
    /// The item the sheet opened with.
    @State private var opened: SomethingAhead?

    var body: some View {
        TrySheet(TryDoor.somethingAhead.title) {
            if let plan = library.library.plans[planID] {
                if let birthDate = library.settings.person?.birthDate {
                    content(plan, birthDate: birthDate)
                } else {
                    BirthDateNote()
                }
            }
        }
        .onChange(of: item, initial: true) { _, item in
            let isOpening = opened == nil
            opened = opened ?? item
            if isOpening, let trial = trials.trial, trial.saved.id != planID { return }
            put(item)
        }
        .onChange(of: trials.trial == nil) { _, isOver in
            // *Undo* or *Keep*: it's gone from what's tried, or in the plan.
            guard isOver, part != nil else { return }
            part = nil
            dismiss()
        }
        .onDisappear {
            if part != nil, item == opened { put(nil) }
        }
    }

    @ViewBuilder
    private func content(_ plan: PlanDocument, birthDate: CalendarDate) -> some View {
        LastMondayCard(change: .of(planID, trials: trials, plans: plans, library: library))
        Picker("Kind", selection: $isIncome) {
            Text("Cost").tag(false)
            Text("Income").tag(true)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .onChange(of: isIncome) { kind = kinds[0] }
        what
        Picker("How often", selection: $rhythm) {
            Text("Once").tag(SomethingAhead.Rhythm.once)
            Text("Every Month").tag(SomethingAhead.Rhythm.monthly)
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        if let item { sliders(plan, item: item, birthDate: birthDate) }
    }

    private var kinds: [AheadKind] { isIncome ? AheadKind.incomes : AheadKind.costs }

    private func start(_ plan: PlanDocument) -> CalendarDate {
        plan.startDate(in: library.library, today: library.asOfDate)
    }

    private func years(_ plan: PlanDocument, birthDate: CalendarDate) -> ClosedRange<Int> {
        SomethingAhead.years(for: plan, start: start(plan), birthDate: birthDate)
    }

    /// What's on the sheet; `nil` without a birth date.
    private var item: SomethingAhead? {
        guard let plan = library.library.plans[planID], let birthDate = library.settings.person?.birthDate else {
            return nil
        }
        let years = years(plan, birthDate: birthDate)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let from = min(max(year ?? start(plan).year + 5, years.lowerBound), years.upperBound)
        return SomethingAhead(name: trimmed.isEmpty ? kind.name : trimmed, emoji: kind.emoji, rhythm: rhythm,
                              isIncome: isIncome, amount: amounts[rhythm] ?? AheadAmounts.first(rhythm, plan: plan),
                              year: from, lastYear: rhythm == .monthly ? lastYear.map { max($0, from) } : nil)
    }

    /// Tries `item` in place of the one before; `nil`, or no amount, takes it out.
    private func put(_ item: SomethingAhead?) {
        guard let plan = library.library.plans[planID] else { return }
        let start = start(plan), settings = library.settings
        let before = part
        var after: SomethingAhead.Part?
        trials.change(planID) { draft in
            before?.remove(from: &draft)
            if let item, item.amount > 0 { after = item.add(to: &draft, start: start, settings: settings) }
        }
        part = after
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
                ForEach(kinds) { emoji($0) }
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
                let text = AmountFormat.amount(item.amount, currency: library.baseCurrency, locale: locale)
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
            if rhythm == .monthly {
                // Its right end is the plan's.
                let end = years.upperBound
                ValueSlider(title: "Until",
                            value: item.lastYear.map { AmountSentence("\(String($0)), at \($0 - birthDate.year)") }
                                ?? "The plan’s end",
                            position: Double(item.lastYear ?? end),
                            range: Double(item.year)...Double(max(end, item.year + 1)), step: 1) {
                    lastYear = Int($0) >= end ? nil : Int($0)
                }
                .privacySensitiveInFeedback()
            }
        }
        .onCard()
    }
}

/// The emojis to pick from, each with the name it has until you type one.
struct AheadKind: Identifiable, Hashable {
    let emoji: String
    let name: String

    var id: String { emoji }

    static let costs = [
        AheadKind(emoji: "🐕", name: "A dog"), AheadKind(emoji: "🎹", name: "Piano lessons"),
        AheadKind(emoji: "⛵️", name: "A small boat"), AheadKind(emoji: "💍", name: "A wedding"),
        AheadKind(emoji: "🏕️", name: "A long trip"), AheadKind(emoji: "🚐", name: "A camper van"),
    ]

    static let incomes = [
        AheadKind(emoji: "💼", name: "A side job"), AheadKind(emoji: "🛏️", name: "Renting out a room"),
        AheadKind(emoji: "✉️", name: "An inheritance"), AheadKind(emoji: "🎨", name: "A paid hobby"),
        AheadKind(emoji: "🚗", name: "Selling the car"), AheadKind(emoji: "🏡", name: "Selling the house"),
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

#Preview("Add a cost or income") {
    SomethingAheadSheet(planID: "base").previewEnvironment()
}
