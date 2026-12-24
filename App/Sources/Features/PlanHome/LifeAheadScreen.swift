import Model
import Planner
import SwiftUI

/// Your life ahead (UI.md, "Your life ahead"): who pays for it, in up to
/// three parts, and what happens in each (Planner's ``PlanLife``).
struct LifeAheadScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        CalmWidePage { isWide in
            if let saved = library.mainPlan ?? library.sortedPlans.first, let plan = trials.plan(saved.id) {
                let shown = StopDayShown.of(saved.id, trials: trials, plans: plans)
                StopDayBadge(shown: shown)
                if let birthDate = library.settings.person?.birthDate {
                    content(plan, shown: shown, birthDate: birthDate, isWide: isWide)
                } else {
                    BirthDateNote()
                }
                Button("Everything in the Plan") { navigation.planPath.append(PlanPage.whole(saved.id)) }
                    .buttonStyle(.calm(.quiet))
            }
        }
        .navigationTitle("Your Life Ahead")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }

    @ViewBuilder
    private func content(_ plan: PlanDocument, shown: StopDayShown, birthDate: CalendarDate,
                         isWide: Bool) -> some View {
        if let stop = shown.day?.date(orNow: plan.startDate(in: library.library, today: library.asOfDate)) {
            let life = PlanLife(plan: plan, library: library.library, valuator: library.valuator, stop: stop,
                                birthDate: birthDate, today: library.asOfDate)
            let cards = ForEach(life.stages) { LifeStageCard(stage: $0) }
            if isWide { EqualColumns { cards } } else { cards }
        } else {
            NoDayNote(shown: shown)
        }
    }
}

/// Said in place of what needs a day to stop on.
struct NoDayNote: View {
    let shown: StopDayShown

    var body: some View {
        Text(verbatim: LifeWords.noDay(shown))
            .font(.app(.callout))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .calmCard()
    }
}

/// One part of a life: who pays, for how long, a month of it, and what
/// happens in it.
private struct LifeStageCard: View {
    let stage: PlanLife.Stage

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        let tint = stage.payer.tint
        let currency = library.settings.baseCurrency
        VStack(alignment: .leading, spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: LifeWords.title(stage))
                    .font(.app(.title2).bold())
                    .accessibilityAddTraits(.isHeader)
                AmountSentenceText(LifeWords.month(stage, currency: currency, locale: locale))
                    .font(.app(.callout))
            }
            ForEach(stage.events) { event in
                HStack(spacing: Metrics.m) {
                    Text(verbatim: event.emoji ?? event.kind.emoji)
                        .font(.app(.title3))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: event.name ?? LifeWords.spendingChanges)
                            .font(.app(.body).weight(.semibold))
                        AmountSentenceText(LifeWords.detail(event, currency: currency, locale: locale))
                            .font(.app(.subheadline))
                    }
                    Spacer(minLength: Metrics.s)
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(verbatim: String(event.date.year))
                            .font(.app(.body).weight(.semibold))
                        Text(verbatim: "age \(event.age)")
                            .font(.app(.subheadline))
                    }
                    .monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .privacySensitiveInFeedback()
        .foregroundStyle(tint.ink)
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.surface, in: RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous))
    }
}

/// The parts of a life next to each other, each as wide as it's long.
struct LifeStrip: View {
    let stages: [PlanLife.Stage]

    var body: some View {
        GeometryReader { proxy in
            let spacing: CGFloat = 4
            let days = stages.map { max(1, CGFloat($0.from.days(to: $0.until))) }
            let width = max(0, proxy.size.width - spacing * CGFloat(max(0, stages.count - 1)))
            HStack(spacing: spacing) {
                ForEach(Array(zip(stages, days)), id: \.0.id) { stage, length in
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous).fill(stage.payer.tint.surface)
                        ViewThatFits {
                            Text(verbatim: "\(stage.years)")
                                .font(.app(.footnote).weight(.semibold))
                                .foregroundStyle(stage.payer.tint.ink)
                                .padding(.horizontal, Metrics.xs)
                            Color.clear
                        }
                    }
                    .frame(width: width * length / days.reduce(0, +))
                }
            }
        }
        .frame(height: 32)
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: LifeWords.strip(stages)))
    }
}

extension PlanLife.Payer {
    /// The color of its part.
    var tint: BlockTint {
        switch self {
        case .work: .neutral
        case .savings: .kept
        case .pensions: BlockTint(.teal)
        }
    }
}

extension PlanLife.Event.Kind {
    /// Its emoji when the plan gives it none.
    var emoji: String {
        switch self {
        case .once(let amount): amount < 0 ? "💸" : "🎁"
        case .costStarts, .costEnds: "🧾"
        case .workStarts, .workEnds: "💼"
        case .incomeStarts, .incomeEnds: "🪙"
        case .pensionStarts: "🏛️"
        case .spendingChanges: "🛒"
        case .accountOpens: "🔓"
        }
    }
}

extension StopDay {
    /// The day, `now` for a plan that can stop already; `nil` without one.
    func date(orNow now: CalendarDate) -> CalendarDate? {
        switch self {
        case .now: now
        case .monday(let date): date
        case .never: nil
        }
    }
}

/// The words of ``LifeAheadScreen`` and ``PlansScreen``'s strips.
enum LifeWords {
    static let spendingChanges = "Your spending changes"

    static func noDay(_ shown: StopDayShown) -> String {
        shown.day == .never ? "With this plan there's no date yet. Spending less or earning more brings one."
            : shown.isWorking ? "Working out the date…"
            : "The plan needs calculating first. Open Plan to see the date you can stop."
    }

    /// "Work pays · 17 years".
    static func title(_ stage: PlanLife.Stage) -> String {
        let payer = switch stage.payer {
        case .work: "Work pays"
        case .savings: "Your money pays"
        case .pensions: "Pensions help"
        }
        return "\(payer) · \(length(stage))"
    }

    private static func length(_ stage: PlanLife.Stage) -> String {
        stage.years < 1 ? "less than a year" : Wording.count(stage.years, "year")
    }

    /// What a month of it is like as it starts.
    static func month(_ stage: PlanLife.Stage, currency: CurrencyCode, locale: Locale = .current) -> AmountSentence {
        let month = stage.month
        func text(_ amount: Decimal) -> String { AmountFormat.amount(amount, currency: currency, locale: locale) }
        let spending = text(month.spending), comesIn = text(month.comesIn)
        switch stage.payer {
        case .work:
            guard month.comesIn > 0 else { return "\(amount: spending) goes out each month." }
            return month.kept > 0
                ? "\(amount: comesIn) comes in each month, \(amount: text(month.kept)) of it is kept."
                : "\(amount: comesIn) comes in each month, and \(amount: spending) goes out."
        case .savings:
            guard month.comesIn > 0 else { return "\(amount: spending) a month from what you put away." }
            return month.kept < 0
                ? "\(amount: text(-month.kept)) of \(amount: spending) a month from what you put away."
                : "\(amount: comesIn) comes in each month, enough for the \(amount: spending) that goes out."
        case .pensions:
            return month.pensions < month.spending
                ? "\(amount: text(month.pensions)) of \(amount: spending) a month is pensions."
                : """
                \(amount: text(month.pensions)) a month in pensions, enough for the \(amount: spending) that goes out.
                """
        }
    }

    /// What an event does: "400 € a month", "25.000 € once".
    static func detail(_ event: PlanLife.Event, currency: CurrencyCode, locale: Locale = .current) -> AmountSentence {
        func text(_ amount: Decimal) -> String { AmountFormat.amount(amount, currency: currency, locale: locale) }
        var words: AmountSentence = switch event.kind {
        case .once(let amount) where amount < 0: "\(amount: text(-amount)) once"
        case .once(let amount): "\(amount: text(amount)) comes in once"
        case .costStarts(let amount): "\(amount: text(amount)) a month from then"
        case .costEnds(let amount): "\(amount: text(amount)) a month less to pay"
        case .workStarts(let amount): "\(amount: text(amount)) a month in pay"
        case .workEnds(let amount): "\(amount: text(amount)) a month in pay ends"
        case .incomeStarts(let amount), .pensionStarts(let amount): "\(amount: text(amount)) a month comes in"
        case .incomeEnds(let amount): "\(amount: text(amount)) a month ends"
        case .spendingChanges(let factor):
            "To \(AmountFormat.percent(factor, locale: locale)) of the plan's spending once you stop"
        case .accountOpens(let amount): "You can use it from then. It holds \(amount: text(amount)) today"
        }
        if event.chance < 1 {
            words.append(words: ", \(AmountFormat.percent(event.chance, locale: locale)) likely")
        }
        return words
    }

    /// "17 years of work, then 40 of your own", the page's parts added up;
    /// `nil` without a year of each.
    static func years(_ stages: [PlanLife.Stage]) -> String? {
        let work = stages.filter { $0.payer == .work }.reduce(0) { $0 + $1.years }
        let after = stages.filter { $0.payer != .work }.reduce(0) { $0 + $1.years }
        guard work > 0, after > 0 else { return nil }
        return "\(Wording.count(work, "year")) of work, then \(after) of your own"
    }

    /// The strip for VoiceOver: "17 years of work, 12 years on your money, 28 years with pensions".
    static func strip(_ stages: [PlanLife.Stage]) -> String {
        stages.map { stage in
            let payer = switch stage.payer {
            case .work: "of work"
            case .savings: "on your money"
            case .pensions: "with pensions"
            }
            return "\(length(stage)) \(payer)"
        }.joined(separator: ", ")
    }
}

#Preview("Your life ahead") {
    NavigationStack { LifeAheadScreen() }.previewEnvironment()
}
