import Model
import Planner
import SwiftUI

/// Pick your own date (UI.md, "Pick your own date"): the age you'd like to
/// stop at, and what that takes, each way on its own (`Planner.waysToStop`).
struct PickDayScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    /// The age picked, once it has been.
    @State private var age: Int?
    @State private var ways: WaysToStop?
    /// What ``ways`` was worked out from.
    @State private var found: Basis?

    /// What the ways are worked out from.
    private struct Basis: Equatable {
        var plan: PlanDocument
        var revision: Int
        var day: CalendarDate
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let saved = library.mainPlan ?? library.sortedPlans.first, let plan = trials.plan(saved.id) {
                    if let birthDate = library.settings.person?.birthDate {
                        content(plan, birthDate: birthDate)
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
        .navigationTitle("Pick Your Own Date")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }

    @ViewBuilder
    private func content(_ plan: PlanDocument, birthDate: CalendarDate) -> some View {
        let shown = StopDayShown.of(plan.id, trials: trials, plans: plans)
        let start = plan.startDate(in: library.library, today: library.asOfDate)
        let ages = PickDayWords.ages(currentAge: birthDate.wholeYears(to: start), endAge: plan.effectiveEndAge)
        let planned = shown.day?.date.map { birthDate.wholeYears(to: $0) } ?? shown.age
        let picked = min(max(age ?? (planned ?? ages.upperBound) - 5, ages.lowerBound), ages.upperBound)
        let day = Planner.monday(atAge: picked, birthDate: birthDate, start: start)
        let basis = Basis(plan: plan, revision: library.revision, day: day)
        StopDayBadge(shown: shown)
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "Stop at \(picked)")
                .font(.app(.largeTitle).bold())
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
            Text(verbatim: PickDayWords.when(day, plan: shown.day))
                .font(.app(.title3))
                .foregroundStyle(Palette.secondaryInk)
        }
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        CalmSlider(title: "Stop at", value: AmountSentence("age \(picked)"), position: Double(picked),
                   range: Double(ages.lowerBound)...Double(ages.upperBound), step: 1) { age = Int($0) }
            .privacySensitiveInFeedback()
            .calmCard()
            .task(id: basis) { await find(basis) }
        if let ways {
            ForEach(PickDayWords.cards(ways)) { card in
                WayCard(card: card)
            }
            .opacity(found == basis ? 1 : 0.5)
        } else {
            HStack(spacing: Metrics.s) {
                ProgressView().controlSize(.small)
                Text("Working out what it takes…")
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
    }

    /// Waits a moment, so a slider being dragged doesn't start a search at every age.
    private func find(_ basis: Basis) async {
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        let result = try? await Planner.waysToStop(on: basis.day, plan: basis.plan, library: library.library,
                                                   options: PlannerOptions(today: library.asOfDate))
        guard !Task.isCancelled, let result else { return }
        ways = result
        found = basis
    }
}

/// One way to stop on the day: what to do, and how much of it.
private struct WayCard: View {
    let card: PickDayWords.Card

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        let tint = BlockTint(card.color)
        HStack(spacing: Metrics.l) {
            Text(verbatim: card.emoji)
                .font(.app(.largeTitle))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: card.title)
                    .font(.app(.callout).weight(.semibold))
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
                    switch card.figure {
                    case .amount(let amount):
                        Text(verbatim: AmountFormat.amount(amount, currency: library.settings.baseCurrency,
                                                           locale: locale))
                            .font(.app(.title).bold())
                            .contentTransition(.numericText())
                            .privacySensitiveAmount()
                    case .chance(let works):
                        Text(verbatim: "\(works) of 100")
                            .font(.app(.title).bold())
                            .contentTransition(.numericText())
                            .privacySensitiveInFeedback()
                    }
                    Text(verbatim: card.unit)
                        .font(.app(.callout).weight(.semibold))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(tint.ink)
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.surface, in: RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// The words of ``PickDayScreen``.
enum PickDayWords {
    /// One way, as its card shows it.
    struct Card: Identifiable, Equatable {
        enum Figure: Equatable {
            case amount(Decimal)
            /// Of 100 futures, how many work.
            case chance(Int)
        }

        var emoji: String
        var title: String
        var figure: Figure
        var unit: String
        var color: CategoryColor

        var id: String { emoji }
    }

    /// The ages to pick from: next year's to 75, or ten years on for someone older.
    static func ages(currentAge: Int, endAge: Int) -> ClosedRange<Int> {
        let first = currentAge + 1
        return first...max(first + 1, min(max(75, currentAge + 10), endAge - 1))
    }

    /// "in 2038, sooner than 2044".
    static func when(_ day: CalendarDate, plan: StopDay?) -> String {
        let year = "in \(day.year)"
        return switch plan {
        case .monday(let planned) where planned.year == day.year: "\(year), as in your plan"
        case .monday(let planned): "\(year), \(day < planned ? "sooner" : "later") than \(planned.year)"
        case .now: "\(year), though you could stop today"
        case .never, nil: year
        }
    }

    /// The ways that are enough, then what happens when nothing changes.
    static func cards(_ ways: WaysToStop) -> [Card] {
        // Rounded down, so a chance that falls short never reads as enough.
        let chance = Card.Figure.chance(Int((ways.chance * 100 + 1e-9).rounded(.down)))
        if ways.works {
            let more = ways.spendMore.flatMap { $0 > 0 ? $0 : nil }.map {
                Card(emoji: "🎉", title: "It works, and you could spend more, for good", figure: .amount($0),
                     unit: "a month", color: .green)
            }
            return [more, Card(emoji: "🎲", title: "With nothing else changed", figure: chance, unit: "futures work",
                               color: .violet)].compactMap { $0 }
        }
        var cards: [Card] = []
        func add(_ amount: Decimal?, _ emoji: String, _ title: String, _ unit: String, _ color: CategoryColor) {
            guard let amount else { return }
            cards.append(Card(emoji: emoji, title: title, figure: .amount(amount), unit: unit, color: color))
        }
        add(ways.spendLess, "✂️", "spend less, for good", "a month", .orange)
        add(ways.earnMore, "💼", "bring in more until then", "a month", .blue)
        add(ways.moreToday, "🎁", "have this much more today", "once", .green)
        cards.append(Card(emoji: "🎲", title: "change nothing and hope", figure: chance, unit: "futures work",
                          color: .violet))
        for index in cards.indices {
            let title = cards[index].title
            cards[index].title = index == 0 ? title.prefix(1).uppercased() + title.dropFirst() : "Or \(title)"
        }
        return cards
    }
}

#Preview("Pick your own date") {
    NavigationStack { PickDayScreen() }.previewEnvironment()
}
