import Model
import Planner
import SwiftUI

/// Stopping on a day you pick (UI.md, "Stop on a day you pick"): the age,
/// which the plan tries as you move it, what that takes, each way on its
/// own (`Planner.waysToStop`), and how sure the ages around your last Monday
/// are.
struct PickDayCards: View {
    let planID: PlanID

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(\.locale) private var locale
    @State private var ways: WaysToStop?
    /// What ``ways`` was worked out from.
    @State private var found: Basis?
    /// What the plan couldn't run with.
    @State private var failed: Basis?

    /// What the ways are worked out from.
    private struct Basis: Equatable {
        var plan: PlanDocument
        var revision: Int
        var day: CalendarDate
    }

    var body: some View {
        if let levers = trials.levers(planID) {
            if let birthDate = library.settings.person?.birthDate {
                content(levers, birthDate: birthDate)
            } else {
                BirthDateNote()
            }
        }
    }

    @ViewBuilder
    private func content(_ levers: PlanLevers, birthDate: CalendarDate) -> some View {
        let shown = StopDayShown.of(planID, trials: trials, plans: plans)
        let start = levers.start
        let ages = PickDayWords.ages(currentAge: birthDate.wholeYears(to: start), endAge: levers.draft.effectiveEndAge)
        let picked = levers.draft.retirement.age.age
        let earliest = shown.day?.date.map { birthDate.wholeYears(to: $0) } ?? shown.age
        let age = min(max(picked ?? earliest ?? ages.upperBound, ages.lowerBound), ages.upperBound)
        let day = Planner.monday(atAge: age, birthDate: birthDate, start: start)
        Card {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: picked == nil ? "As early as you can" : "Stop at \(age)")
                    .font(.app(.title).bold())
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                Text(verbatim: picked == nil ? shown.title(locale: locale) ?? "Not worked out yet"
                     : PickDayWords.when(day, plan: shown.day, locale: locale))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            AgeSlider(title: "Stop at", age: age, ages: ages) { pick($0) }
            if picked != nil {
                Button("Stop as Early as You Can") { pick(nil) }
                    .buttonStyle(.borderless)
                    .font(.app(.subheadline).weight(.semibold))
            }
        }
        .disabled(!library.canEdit)
        if picked != nil {
            takes(Basis(plan: levers.draft, revision: library.revision, day: day))
        } else {
            Text("Move it to see what stopping sooner takes.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .padding(.horizontal, Metrics.l)
        }
        if let results = plans.results(of: planID), !results.successByAge.isEmpty {
            StopAgesTile(results: results, picked: picked) { pick($0) }
                .disabled(!library.canEdit)
        }
    }

    /// Tries stopping at `age`, or as early as you can.
    private func pick(_ age: Int?) {
        trials.change(planID) { $0.retirement.age = age.map(AgeChoice.age) ?? .earliest }
    }

    /// What stopping on the day takes, each way on a card.
    @ViewBuilder
    private func takes(_ basis: Basis) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            if failed == basis {
                Text("The plan can’t run as it is. Ahead says what’s missing.")
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .padding(.horizontal, Metrics.l)
            } else if let ways {
                if !ways.works {
                    Text("Each of these is enough on its own.")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .padding(.horizontal, Metrics.l)
                }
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
                .padding(.horizontal, Metrics.l)
            }
        }
        .task(id: basis) { await find(basis) }
    }

    /// Waits a moment, so a slider being dragged doesn't start a search at every age.
    private func find(_ basis: Basis) async {
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        let result = try? await Planner.waysToStop(on: basis.day, plan: basis.plan, library: library.library,
                                                   options: PlannerOptions(today: library.asOfDate))
        guard !Task.isCancelled else { return }
        failed = result == nil ? basis : nil
        guard let result else { return }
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
        let tint = CategoryTint(card.color)
        HStack(spacing: Metrics.m) {
            Text(verbatim: card.emoji)
                .font(.app(.title))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: card.title)
                    .font(.app(.footnote).weight(.semibold))
                    .opacity(0.8)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
                    switch card.figure {
                    case .amount(let amount):
                        Text(verbatim: AmountFormat.amount(amount, currency: library.settings.baseCurrency,
                                                           locale: locale))
                            .font(.figure)
                            .contentTransition(.numericText())
                            .privacySensitiveAmount()
                    case .chance(let works):
                        Text(verbatim: "\(works) of 100")
                            .font(.figure)
                            .contentTransition(.numericText())
                            .privacySensitiveInFeedback()
                    }
                    Text(verbatim: card.unit)
                        .font(.app(.subheadline).weight(.semibold))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .foregroundStyle(tint.ink)
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// The words of ``PickDayCards``.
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

    /// "April 13, 2037, 2.8 years sooner than planned".
    static func when(_ day: CalendarDate, plan: StopDay?, locale: Locale = .current) -> String {
        let date = AmountFormat.longDate(day, locale: locale)
        switch plan {
        case .monday(let planned):
            let weeks = planned.days(to: day) / 7
            guard weeks != 0 else { return "\(date), as planned" }
            return "\(date), \(StopWords.length(ofWeeks: abs(weeks), locale: locale)) "
                + (weeks < 0 ? "sooner than planned" : "later than planned")
        case .now: return "\(date), though you could stop today"
        case .never, nil: return date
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

#Preview("Stop on a day you pick") {
    TrySheet("Stop on a day you pick") { PickDayCards(planID: "base") }.previewEnvironment()
}
