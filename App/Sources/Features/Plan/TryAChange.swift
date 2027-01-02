import Glance
import Model
import Planner
import SwiftUI

// *Try a change* on Ahead (UI.md, "Try a change"): six things that move
// your last Monday. On iPhone a white tile each, which opens a sheet; on
// the Mac and iPad a panel beside the chart, with the levers and the ideas
// on it. Everything tried adds up in ``TrialStore``, and *Undo* or *Keep*
// ends it (``TrialBar``).

extension TryDoor {
    var emoji: String {
        switch self {
        case .pickDay: "🎯"
        case .levers: "🎚️"
        case .ideas: "🏝️"
        case .somethingAhead: "🐕"
        case .mix: "⚖️"
        case .howSure: "🎲"
        }
    }

    var color: CategoryColor {
        switch self {
        case .pickDay: .orange
        case .levers: .blue
        case .ideas: .green
        case .somethingAhead: .yellow
        case .mix: .violet
        case .howSure: .magenta
        }
    }

    var title: String {
        switch self {
        case .pickDay: "Stop on a day you pick"
        case .levers: "Earn or spend differently"
        case .ideas: "Try an idea"
        case .somethingAhead: "Add a cost or income"
        case .mix: "Stocks and cash"
        case .howSure: "How sure it has to be"
        }
    }

    /// What needs Plus to open it.
    var plusFeature: PlusFeature? {
        switch self {
        case .pickDay: .pickDay
        case .levers, .ideas: .tryChanges
        case .somethingAhead, .mix, .howSure: nil
        }
    }
}

/// What's on the doors besides their names: "70% in stocks until you stop",
/// "Now 9 of 10 futures".
struct TryDoorWords {
    /// The plan, with what's tried.
    let plan: PlanDocument
    /// The stocks among the money you can draw today; `nil` without any money.
    let stocksToday: Double?
    var locale: Locale = .current

    func detail(_ door: TryDoor) -> String {
        switch door {
        case .pickDay: "See what it takes"
        case .levers: "Pay now, spending later"
        case .ideas: "A year off, a child, part time"
        case .somethingAhead: "Once or every month"
        case .mix: stocks.map { "\($0.share) in stocks \($0.isPlanned ? "until you stop" : "today")" }
            ?? "What you hold until you stop and after"
        case .howSure: "Now \(GlanceText.futures(plan.simulation.effectiveConfidence.doubleValue)) futures"
        }
    }

    /// The same, for the end of a row: "70% in stocks", "9 of 10".
    func short(_ door: TryDoor) -> String? {
        switch door {
        case .mix: stocks.map { "\($0.share) in stocks" }
        case .howSure: GlanceText.futures(plan.simulation.effectiveConfidence.doubleValue)
        case .pickDay, .levers, .ideas, .somethingAhead: nil
        }
    }

    /// The plan's stocks until you stop, else today's.
    private var stocks: (share: String, isPlanned: Bool)? {
        func percent(_ share: Double) -> String { AmountFormat.percent(share, digits: 0, locale: locale) }
        if let mix = plan.portfolio.targetMix, mix.total > 0 {
            return (percent((mix[.equity] / mix.total).doubleValue), true)
        }
        return stocksToday.map { (percent($0), false) }
    }
}

/// Reads what the doors say for the plan with `planID`, working today's
/// stocks out once for each change of the library.
private struct TryDoorReader<Content: View>: View {
    let planID: PlanID
    @ViewBuilder let content: (TryDoorWords) -> Content

    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials
    @Environment(\.locale) private var locale
    @State private var stocks = Memo<StocksKey, Double?>()

    /// What the stocks you hold today are worked out from.
    private struct StocksKey: Equatable {
        var plan: PlanDocument
        var revision: Int
        var today: CalendarDate
    }

    var body: some View {
        if let plan = trials.plan(planID) {
            content(TryDoorWords(plan: plan, stocksToday: stocksToday(library.library.plans[planID] ?? plan),
                                 locale: locale))
        }
    }

    private func stocksToday(_ plan: PlanDocument) -> Double? {
        let today = library.asOfDate
        return stocks.value(for: StocksKey(plan: plan, revision: library.revision, today: today)) {
            let shares = Planner.startingMix(plan: plan, library: library.library, valuator: library.valuator,
                                             today: today).accessibleShares
            return shares.isEmpty ? nil : shares[.equity] ?? 0
        }
    }
}

// MARK: - iPhone

/// *Try a change* on iPhone: a white tile for each, two beside each other.
struct TryDoors: View {
    let planID: PlanID
    let open: (TryDoor) -> Void

    @Environment(PlusStore.self) private var plus

    var body: some View {
        let doors = TryDoor.allCases
        TryDoorReader(planID: planID) { words in
            VStack(alignment: .leading, spacing: Metrics.s) {
                AheadHeading("Try a change")
                VStack(spacing: Metrics.m) {
                    ForEach(Array(stride(from: 0, to: doors.count, by: 2)), id: \.self) { first in
                        EqualColumns(spacing: Metrics.m, equalHeights: true) {
                            ForEach(doors[first..<min(first + 2, doors.count)]) { tile($0, words: words) }
                        }
                    }
                }
            }
        }
    }

    private func tile(_ door: TryDoor, words: TryDoorWords) -> some View {
        Button {
            if let feature = door.plusFeature { plus.unlock(feature) { open(door) } } else { open(door) }
        } label: {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                EmojiDisc(emoji: door.emoji, tint: CategoryTint(door.color))
                    .padding(.bottom, 2)
                Text(verbatim: door.title)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: words.detail(door))
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(Metrics.m)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .cardSurface()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - The Mac and iPad

/// *Try a change* on the Mac and iPad: the levers, what stopping sooner
/// takes, the ideas, and a row for each of the others.
struct TryPanel: View {
    let planID: PlanID
    /// Opens the plan's target mix, from *Stocks and cash*.
    var onTargetMix: () -> Void = {}
    let open: (TryDoor) -> Void

    @Environment(PlusStore.self) private var plus
    /// The row whose popover shows.
    @State private var popover: TryDoor?

    var body: some View {
        TryDoorReader(planID: planID) { words in
            VStack(alignment: .leading, spacing: Metrics.m) {
                Text("Try a change")
                    .font(.cardTitle)
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                PlanLeverRows(planID: planID)
                Button("See What Stopping Sooner Takes…") { plus.unlock(.pickDay) { open(.pickDay) } }
                    .textButtonStyle()
                    .font(.app(.subheadline))
                PlanIdeaList(planID: planID)
                VStack(spacing: 0) {
                    ForEach([TryDoor.somethingAhead, .mix, .howSure]) { door in
                        Divider()
                        row(door, words: words)
                    }
                }
            }
            .padding(Metrics.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .cardSurface()
        }
    }

    private func row(_ door: TryDoor, words: TryDoorWords) -> some View {
        Button {
            if door == .somethingAhead { open(door) } else { popover = door }
        } label: {
            HStack(spacing: Metrics.s) {
                EmojiDisc(emoji: door.emoji, tint: CategoryTint(door.color))
                Text(verbatim: door.title)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Spacer(minLength: Metrics.s)
                if let short = words.short(door) {
                    Text(verbatim: short)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
                RowChevron()
            }
            .lineLimit(1)
            .padding(.vertical, Metrics.xs)
            .frame(minHeight: Metrics.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .popover(isPresented: Binding { popover == door } set: { if !$0 { popover = nil } }, arrowEdge: .leading) {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.m) {
                    if door == .mix {
                        MixCards(planID: planID) {
                            popover = nil
                            onTargetMix()
                        }
                    } else {
                        HowSureCards(planID: planID)
                    }
                }
                .padding(Metrics.l)
            }
            .frame(width: 400, height: 560)
            .background(Palette.page)
        }
    }
}

// MARK: - A door's sheet

/// The sheet of a change to try: its cards in one column, and *Undo* and
/// *Keep* under them once something is tried. *Keep* closes it; closing it
/// leaves what's tried as it is.
struct TrySheet<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    @Environment(\.dismiss) private var dismiss

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.m) {
                    content
                }
                .padding(.horizontal, Metrics.l)
                .padding(.vertical, Metrics.s)
                .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.page)
            .trialBar { dismiss() }
            .navigationTitle(Text(verbatim: title))
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                }
                #if os(iOS)
                ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
                #endif
            }
        }
        #if os(macOS)
        .frame(minWidth: 480, idealWidth: 480, minHeight: 600)
        #endif
        .fullHeightSheet()
    }
}

/// The sheet `door` opens, for the plan with `planID`.
struct TryDoorSheet: View {
    let door: TryDoor
    let planID: PlanID
    var onTargetMix: () -> Void = {}

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials

    var body: some View {
        switch door {
        case .somethingAhead:
            SomethingAheadSheet(planID: planID)
        case .pickDay:
            TrySheet(door.title) { PickDayCards(planID: planID) }
        case .levers:
            TrySheet(door.title) {
                answer
                PlanLeverRows(planID: planID).onCard()
            }
        case .ideas:
            TrySheet(door.title) {
                answer
                PlanIdeaList(planID: planID).onCard()
            }
        case .mix:
            TrySheet(door.title) { MixCards(planID: planID, onTargetMix: onTargetMix) }
        case .howSure:
            TrySheet(door.title) { HowSureCards(planID: planID) }
        }
    }

    private var answer: some View {
        LastMondayCard(change: .of(planID, trials: trials, plans: plans, library: library))
    }
}

// MARK: - What's tried

/// What the plan does differently while something is tried, a row each, with
/// a button that takes it back.
struct TriedChangesCard: View {
    let planID: PlanID

    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials
    @Environment(\.locale) private var locale

    var body: some View {
        if let levers = trials.levers(planID), case let changes = levers.changes, !changes.isEmpty {
            let words = TriedWords(currency: library.baseCurrency, birthYear: levers.birthDate?.year, locale: locale)
            CardRows {
                ForEach(changes) { change in
                    row(change, words: words)
                }
            }
        }
    }

    private func row(_ change: TriedChange, words: TriedWords) -> some View {
        let line = words.line(change)
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: line.emoji, tint: CategoryTint(line.color))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: line.title)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                AmountSentenceText(line.detail)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .fixedSize(horizontal: false, vertical: true)
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .combine)
            Spacer(minLength: Metrics.s)
            Button {
                trials.move(planID) { $0.undoing(change) }
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(Palette.mutedInk)
                    .frame(minWidth: Metrics.touchTarget, minHeight: Metrics.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(verbatim: "Stop trying \(line.title)"))
        }
        .frame(minHeight: Metrics.touchTarget)
    }
}

/// What's tried, in words.
struct TriedWords {
    struct Line: Equatable {
        var emoji: String
        var color: CategoryColor
        var title: String
        var detail: AmountSentence
    }

    var currency: CurrencyCode
    /// For the year something that goes by your age starts in.
    var birthYear: Int?
    var locale: Locale = .current

    func line(_ change: TriedChange) -> Line {
        func door(_ door: TryDoor, _ title: String, _ detail: AmountSentence) -> Line {
            Line(emoji: door.emoji, color: door.color, title: title, detail: detail)
        }
        switch change {
        case .stop(let age?):
            return door(.pickDay, "Stop at \(age)", "A day you pick")
        case .stop(nil):
            return door(.pickDay, "Stop as early as you can", "Instead of at the age you set")
        case .idea(let option):
            return Line(emoji: option.idea.emoji, color: .green, title: option.idea.name,
                        detail: option.isIn ? IdeaWords.detail(option.change, currency: currency, locale: locale)
                            : "Your plan without it")
        case .event(let event):
            let when = year(change).map { " in \(String($0))" } ?? ""
            return Line(emoji: event.emoji ?? "🗓️", color: .yellow, title: event.name,
                        detail: "\(amount(abs(event.amount)))\(event.amount > 0 ? " more" : "")\(when)")
        case .line(let line):
            return Line(emoji: line.emoji ?? "🛍️", color: .yellow, title: line.name ?? "Something monthly",
                        detail: monthly(line.working / 12, from: line.from?.year, until: line.until?.year))
        case .income(let income):
            let end = income.untilAge.flatMap { age in birthYear.map { $0 + age - 1 } }
            return Line(emoji: AmountFormat.banknotes(currency), color: .green, title: income.name ?? "Other income",
                        detail: monthly((income.perYear ?? 0) / 12, from: year(change), until: end))
        case .takeHome(let from, let to):
            return door(.levers, "Take-home pay", moved(from, to))
        case .workingSpending(let from, let to):
            return Line(emoji: "🛍️", color: .orange, title: "Your spending", detail: moved(from, to))
        case .retiredSpending(let from, let to):
            return door(.levers, "Spending, in retirement", moved(from, to))
        case .mix:
            return door(.mix, "Stocks and cash", "Another mix")
        case .confidence(let share):
            let works = Int((share.doubleValue * 100).rounded())
            return door(.howSure, "How sure it has to be", AmountSentence("In \(works) of 100 futures"))
        case .flexible(let isOn):
            return door(.howSure, "Spend less after bad years", isOn ? "On" : "Off")
        case .other:
            return Line(emoji: "✏️", color: .blue, title: "Another change", detail: "To your plan’s inputs")
        }
    }

    /// The year it happens or starts in; `nil` for what has none.
    func year(_ change: TriedChange) -> Int? {
        switch change {
        case .event(let event):
            switch event.timing {
            case .year(let year): year
            case .age(let age): birthYear.map { $0 + age }
            }
        case .line(let line): line.from?.year
        case .income(let income): income.from?.age.flatMap { age in birthYear.map { $0 + age } }
        case .idea(let option) where option.isIn:
            switch option.change {
            case .pay(_, let year), .noPay(let year), .once(_, let year): year
            case .cost, .income: nil
            }
        case .idea, .stop, .takeHome, .workingSpending, .retiredSpending, .mix, .confidence, .flexible, .other: nil
        }
    }

    private func amount(_ value: Decimal) -> AmountSentence {
        .amount(AmountFormat.amount(value.rounded(scale: 0), currency: currency, locale: locale))
    }

    /// "200 € a month from 2031 to 2045".
    private func monthly(_ value: Decimal, from: Int?, until: Int?) -> AmountSentence {
        let start = from.map { " from \(String($0))" } ?? ""
        let end = until.map { " to \(String($0))" } ?? ""
        return "\(amount(value)) a month\(start)\(end)"
    }

    /// "4.167 € → 3.900 € a month".
    private func moved(_ from: Decimal, _ to: Decimal) -> AmountSentence {
        "\(amount(from)) → \(amount(to)) a month"
    }
}

/// A section's title on Ahead.
struct AheadHeading: View {
    let title: LocalizedStringKey

    init(_ title: LocalizedStringKey) { self.title = title }

    var body: some View {
        Text(title)
            .font(.pageHeading)
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .padding(.horizontal, Metrics.xs)
            .padding(.top, 6)
            .accessibilityAddTraits(.isHeader)
    }
}

#Preview("Try a change") {
    ScrollView {
        VStack(spacing: Metrics.l) {
            TryDoors(planID: "base") { _ in }
            TryPanel(planID: "base") { _ in }
                .frame(width: 340)
        }
        .padding()
    }
    .background(Palette.page)
    .previewEnvironment()
}
