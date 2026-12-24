import Model
import Planner
import SwiftUI

/// What if (UI.md, "What if"): six things many people wonder about, each
/// with the day you could stop with it. Tapping one tries it
/// (``TrialStore``), and tapping it again takes it out.
struct IdeasScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @State private var effects: [PlanIdea: Found] = [:]

    private var saved: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    /// What the days are worked out from; no day while it's being worked out.
    private struct Basis: Equatable {
        var plan: PlanDocument
        var revision: Int
        var day: StopDay?
    }

    /// An idea's effect, and what it was worked out from.
    private struct Found {
        var effect: TrialEffect
        var basis: Basis
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let saved, let plan = trials.plan(saved.id) {
                    let shown = StopDayShown.of(saved.id, trials: trials, plans: plans)
                    let options = options(plan)
                    let basis = Basis(plan: plan, revision: library.revision, day: shown.isWorking ? nil : shown.day)
                    StopDayBadge(shown: shown)
                    if library.settings.person?.birthDate == nil {
                        BirthDateNote()
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 158, maximum: 260), spacing: Metrics.s)],
                                  spacing: Metrics.s) {
                            ForEach(options) { option in
                                tile(option, plan: saved.id, basis: basis)
                            }
                        }
                        .task(id: basis) { await find(options, basis: basis) }
                        Button("Something Else…") { navigation.planPath.append(PlanPage.somethingAhead) }
                            .buttonStyle(.calm(.quiet))
                            .disabled(!library.canEdit)
                        Text("""
                            The amounts are examples in proportion to your plan. You can change them once you keep one.
                            """)
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("What If")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }

    private func options(_ plan: PlanDocument) -> [PlanIdea.Option] {
        guard let birthDate = library.settings.person?.birthDate else { return [] }
        return plan.ideas(start: plan.startDate(in: library.library, today: library.asOfDate), birthDate: birthDate)
    }

    private func tile(_ option: PlanIdea.Option, plan: PlanID, basis: Basis) -> some View {
        let found = effects[option.idea]
        return Button {
            trials.change(plan) { $0 = option.isIn ? option.without : option.with }
        } label: {
            IdeaTile(option: option, effect: found?.effect, isOld: found.map { $0.basis != basis } ?? false,
                     currency: library.settings.baseCurrency)
        }
        .buttonStyle(.plain)
        .disabled(!library.canEdit)
        .accessibilityAddTraits(option.isIn ? .isSelected : [])
        .accessibilityHint(option.isIn ? Text("Takes it out") : Text("Tries it in your plan"))
    }

    /// The day with each idea, one after the other, once the plan's own is
    /// known: for an idea that's in, that's the day with it.
    private func find(_ options: [PlanIdea.Option], basis: Basis) async {
        guard let day = basis.day else { return }
        let snapshot = library.library
        let planner = PlannerOptions(today: library.asOfDate)
        for option in options {
            var trial = PlanTrial(option.isIn ? option.with : option.without)
            trial.draft = option.isIn ? option.without : option.with
            let found = try? await Planner.effect(of: trial, library: snapshot, before: day, options: planner)
            guard !Task.isCancelled else { return }
            // From without the idea to with it, whichever the plan has now.
            effects[option.idea] = found.map {
                Found(effect: option.isIn ? TrialEffect(before: $0.after, after: $0.before, start: $0.start) : $0,
                      basis: basis)
            }
        }
    }
}

/// One idea: its name, what it changes, and the month you could stop with it.
private struct IdeaTile: View {
    let option: PlanIdea.Option
    let effect: TrialEffect?
    /// Whether the effect is from before the plan's latest change.
    let isOld: Bool
    let currency: CurrencyCode

    @Environment(\.locale) private var locale

    var body: some View {
        let tint = BlockTint(option.idea.color)
        let shape = RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .top) {
                Text(verbatim: option.idea.emoji)
                    .font(.app(.largeTitle))
                    .accessibilityHidden(true)
                Spacer(minLength: Metrics.s)
                if option.isIn {
                    Text("In").font(.app(.callout).weight(.semibold))
                }
            }
            Text(verbatim: option.idea.name)
                .font(.app(.body).weight(.semibold))
            AmountSentenceText(IdeaWords.detail(option.change, currency: currency, locale: locale))
                .font(.app(.subheadline))
            Spacer(minLength: Metrics.s)
            Group {
                Text(verbatim: effect.map { IdeaWords.day($0.after, locale: locale) } ?? "…")
                    .font(.app(.title2).bold())
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Text(verbatim: effect.map { IdeaWords.moved($0, locale: locale) } ?? "Working it out")
                    .font(.app(.footnote).weight(.semibold))
            }
            .opacity(isOld ? 0.5 : 1)
            .privacySensitiveInFeedback()
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(tint.ink)
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(tint.surface, in: shape)
        .overlay {
            if option.isIn { shape.strokeBorder(tint.ink, lineWidth: 3) }
        }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

/// Said in place of what a plan can't work out without your age.
struct BirthDateNote: View {
    var body: some View {
        Text("Add your birth date in Settings first. The plan needs it to work out a date.")
            .font(.app(.callout))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .calmCard()
    }
}

extension PlanIdea {
    /// The color of its tile.
    var color: CategoryColor {
        switch self {
        case .shorterWeek: .yellow
        case .child: .pink
        case .yearOff: .teal
        case .room: .blue
        case .betterPay: .green
        case .inheritance: .violet
        }
    }
}

/// The words of ``IdeasScreen``.
enum IdeaWords {
    /// "from 2028, 20% less pay", "410 € a month until 2047".
    static func detail(_ change: PlanIdea.Change, currency: CurrencyCode, locale: Locale = .current) -> AmountSentence {
        func amount(_ value: Decimal) -> String { AmountFormat.amount(value, currency: currency, locale: locale) }
        func monthly(_ value: Decimal, _ until: Int?) -> AmountSentence {
            let end: String = until.map { " until " + String($0) } ?? ""
            return "\(amount: amount(value)) a month\(end)"
        }
        switch change {
        case .pay(let share, let year):
            let percent = AmountFormat.percent(abs(share), digits: 0, locale: locale)
            return AmountSentence("from \(String(year)), \(percent) \(share < 0 ? "less" : "more") pay")
        case .noPay(let year): return AmountSentence("\(String(year)), no pay for a year")
        case .cost(let value, let until), .income(let value, let until): return monthly(value, until)
        case .once(let value, let year): return "\(amount: amount(value)) in \(String(year))"
        }
    }

    /// "Dec 2045", "Today" or "No date".
    static func day(_ day: StopDay, locale: Locale = .current) -> String {
        switch day {
        case .monday(let date): AmountFormat.monthAndYear(date, locale: locale)
        case .now: "Today"
        case .never: "No date"
        }
    }

    /// "3.2 years later", "17 months sooner", "Same date".
    static func moved(_ effect: TrialEffect, locale: Locale = .current) -> String {
        guard let sooner = effect.mondaysSooner else {
            return effect.after == .never ? "No date works with it" : "There's no date without it"
        }
        guard sooner != 0 else { return "Same date" }
        return StopWords.length(ofWeeks: abs(sooner), locale: locale) + (sooner > 0 ? " sooner" : " later")
    }
}

#Preview("What if") {
    NavigationStack { IdeasScreen() }.previewEnvironment()
}
