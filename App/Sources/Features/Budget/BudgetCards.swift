import Model
import Planner
import SwiftUI
import Tracker

/// The month or the year shown, with a round button to each side of it and
/// a line under it, such as what's left over.
struct PeriodTitle: View {
    let title: String
    let line: AmountSentence?
    let color: Color
    let previous: LocalizedStringKey
    let next: LocalizedStringKey
    /// `nil` at the ends.
    let back: (() -> Void)?
    let on: (() -> Void)?

    var body: some View {
        HStack(spacing: Metrics.s) {
            step("chevron.left", previous, back)
            VStack(spacing: 2) {
                Text(verbatim: title)
                    .font(.app(.title3).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                if let line {
                    AmountSentenceText(line)
                        .font(.app(.footnote).weight(.semibold))
                        .foregroundStyle(color)
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity)
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .combine)
            step("chevron.right", next, on)
        }
    }

    private func step(_ symbol: String, _ label: LocalizedStringKey, _ go: (() -> Void)?) -> some View {
        Button { go?() } label: {
            Image(systemName: symbol)
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(go == nil ? Palette.mutedInk : Palette.accent)
                .frame(width: Metrics.touchTarget, height: Metrics.touchTarget)
                .background(Palette.page, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(go == nil)
        .accessibilityLabel(label)
    }
}

extension PeriodTitle {
    /// With what's left over under it.
    init(title: String, leftOver: Decimal?, words: BudgetWords, previous: LocalizedStringKey, next: LocalizedStringKey,
         back: (() -> Void)?, on: (() -> Void)?) {
        self.init(title: title, line: leftOver.map(words.leftOver),
                  color: (leftOver ?? 0).rounded(scale: 0) < 0 ? Palette.negative : Palette.positive,
                  previous: previous, next: next, back: back, on: on)
    }
}

/// A month: what's left over, what was spent as a bar in its categories'
/// colors, and what was put aside.
struct BudgetMonthCard: View {
    let month: BudgetMonth
    let result: BudgetResult?
    let words: BudgetWords
    /// The day the files go to, when they don't have all of the month yet.
    var upTo: CalendarDate?
    let back: (() -> Void)?
    let on: (() -> Void)?

    var body: some View {
        Card {
            PeriodTitle(title: words.month(month.month), leftOver: result?.leftOver, words: words,
                        previous: "Previous month", next: "Next month", back: back, on: on)
            if let upTo {
                Text(verbatim: "up to \(AmountFormat.shortDate(upTo, locale: words.locale))")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
            BudgetStrip(pieces: words.pieces(month, result), whole: result?.budget ?? month.spent)
            LineOrStack(spent, of, spread: true)
            if let result {
                ForEach(words.savings(result), id: \.self) { sentence in
                    HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                        Circle().fill(BudgetStrip.asideColor).frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        AmountSentenceText(sentence)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                }
            }
        }
    }

    private var spent: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
            AmountText(month.spent, tabular: false)
                .font(.figure)
                .foregroundStyle(Palette.ink)
            Text("spent")
                .foregroundStyle(Palette.secondaryInk)
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var of: some View {
        if let result {
            AmountSentenceText("of \(amount: words.amount(result.budget))")
                .foregroundStyle(Palette.secondaryInk)
        }
    }
}

/// A year: what's left over, and a bar for each month against the budget.
struct BudgetYearCard: View {
    let year: BudgetYear
    let results: [BudgetResult]
    let words: BudgetWords
    let back: (() -> Void)?
    let on: (() -> Void)?
    let open: (YearMonth) -> Void

    var body: some View {
        Card {
            PeriodTitle(title: BudgetWords.title(of: year),
                        leftOver: results.isEmpty ? nil : results.reduce(0) { $0 + $1.leftOver }, words: words,
                        previous: "Previous year", next: "Next year", back: back, on: on)
            MonthBars(bars: bars, line: results.last?.budget, height: 120, open: open)
            if !results.isEmpty {
                AmountSentenceText(words.year(results))
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var bars: [MonthBars.Bar] {
        let taken = Dictionary(results.map { ($0.month, $0.taken) }, uniquingKeysWith: { first, _ in first })
        return year.months.map { month in
            let saved = min(taken[month.month] ?? 0, max(0, month.spent))
            return MonthBars.Bar(month: month.month,
                                 parts: [(month.spent - saved, Palette.accent.opacity(0.45)),
                                         (saved, BudgetStrip.asideColor)],
                                 spoken: "\(amount: words.amount(month.spent)) spent")
        }
    }
}

extension BudgetWords {
    /// The colors of a category, or of everything else.
    func tint(_ category: CategoryID?) -> CategoryTint {
        category.map { CategoryTint(settings.category(settings.group(of: $0))) } ?? .neutral
    }

    /// The month's bar: a piece for each category and what's put aside.
    func pieces(_ month: BudgetMonth, _ result: BudgetResult?) -> [BudgetStrip.Piece] {
        guard let result else {
            return BudgetRow.rows([month]).map {
                BudgetStrip.Piece(id: $0.id, amount: $0.amount, color: tint($0.category).accent)
            }
        }
        return result.rows.map {
            BudgetStrip.Piece(id: $0.id, amount: $0.use.spent, color: tint($0.category).accent)
        } + [BudgetStrip.Piece(id: "aside", amount: result.putAside, color: BudgetStrip.asideColor)]
    }
}

/// *Spending by category*: a row for each, which opens its page, what still
/// has to be sorted, and *Edit* for the categories themselves.
struct BudgetRowsCard: View {
    let rows: [BudgetRow]
    let months: [BudgetMonth]
    /// "this month", or "a month" for a year's averages.
    let period: LocalizedStringKey
    let words: BudgetWords

    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        let largest = rows.map(\.amount).max() ?? 0
        let unsorted = months.reduce(0) { $0 + SortQueue.unsorted($1).count }
        Card {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Divider() }
                    Button { navigation.budgetSheet = .category(row.category) } label: {
                        self.row(row, largest: largest)
                    }
                    .buttonStyle(.plain)
                }
            }
            if let left = words.notSorted(months) {
                HStack(spacing: Metrics.m) {
                    AmountSentenceText(left)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                    Button("Sort \(unsorted)") { navigation.budgetSheet = .sort(months.map(\.month)) }
                        .buttonStyle(.bordered)
                }
            }
        } header: {
            SectionHeader("Spending by category") {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
                    Text(period)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                    Button("Edit") { navigation.budgetSheet = .categories }
                        .textButtonStyle()
                        .accessibilityLabel("Edit categories")
                }
            }
        }
    }

    private func row(_ row: BudgetRow, largest: Decimal) -> some View {
        let tint = words.tint(row.category)
        let isPersonal = row.category.map { !words.settings.category($0).isBuiltIn } ?? false
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: words.emoji(row.category), tint: tint)
                .privacySensitiveInFeedback(isPersonal)
            VStack(alignment: .leading, spacing: 4) {
                LineOrStack(
                    HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                        Text(verbatim: words.name(row.category))
                            .font(.app(.subheadline).weight(.semibold))
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                            .privacySensitiveInFeedback(isPersonal)
                        if let note = row.note {
                            AmountSentenceText(words.note(note))
                                .font(.app(.caption).weight(.semibold))
                                .foregroundStyle(noteColor(note, tint: tint))
                                .lineLimit(1)
                        }
                    },
                    figure(row).lineLimit(1), spread: true)
                BudgetRowBar(bar: row.bar(largest: largest), color: tint.accent)
            }
            RowChevron()
        }
        .padding(.vertical, Metrics.s)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows its months and transactions")
    }

    private func noteColor(_ note: BudgetRow.Note, tint: CategoryTint) -> Color {
        if case .over = note { Palette.negative } else { tint.accent }
    }

    private func figure(_ row: BudgetRow) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
            AmountText(row.amount)
                .fontWeight(.semibold)
                .foregroundStyle(Palette.ink)
            if let of = row.of {
                AmountSentenceText("of \(amount: words.amount(of))")
                    .foregroundStyle(Palette.secondaryInk)
            } else if row.isSaved {
                Text("saved up")
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
        .font(.app(.subheadline))
        .monospacedDigit()
    }
}

/// A category that usually costs less than its budget, and what counting on
/// it does to the date. Nothing while there's none.
struct SpareBudgetCard: View {
    let planID: PlanID
    let habits: SpendingHabits
    let words: BudgetWords
    /// Whether it has a button to change the budget.
    let offersChange: Bool

    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials
    @Environment(AppNavigation.self) private var navigation
    @State private var found: Found?

    private struct Found: Equatable {
        var spare: SpareBudget
        /// The budget suggested: what's usual, rounded up to a ten.
        var budget: Decimal
        var mondays: Int
    }

    /// What it's worked out from.
    private struct Basis: Equatable {
        var plan: PlanDocument?
        var revision: Int
        var day: StopDay?
    }

    var body: some View {
        let basis = Basis(plan: library.library.plans[planID], revision: library.revision, day: trials.day(of: planID))
        // It's there from the start, so the task runs.
        VStack(spacing: 0) {
            if let found { card(found) }
        }
        .task(id: basis) { await find(basis) }
    }

    private func card(_ found: Found) -> some View {
        Card {
            HStack(alignment: .top, spacing: Metrics.m) {
                EmojiDisc(emoji: words.emoji(found.spare.group), tint: words.tint(found.spare.group))
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "\(words.name(found.spare.group)) usually costs less")
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback()
                    AmountSentenceText("""
                        \(amount: words.amount(found.spare.usual)) of \(amount: words.amount(found.spare.budget)) \
                        a month. A budget of \(amount: words.amount(found.budget)) makes your last Monday about \
                        \(Wording.count(found.mondays, "Monday")) sooner.
                        """)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            if offersChange {
                Button("Change Budget") { navigation.budgetSheet = .change }
                    .buttonStyle(.bordered)
                    .disabled(!library.canEdit)
            }
        }
    }

    /// Looks once the plan's day is known, so it's only one more search.
    private func find(_ basis: Basis) async {
        guard let plan = basis.plan, case .monday = basis.day, let spare = plan.spending.spareBudget(habits) else {
            found = nil
            return
        }
        let budget = (spare.usual / 10).rounded(scale: 0) * 10
        var rounded = spare
        rounded.usual = budget < spare.usual ? budget + 10 : budget
        guard rounded.spare > 0 else {
            found = nil
            return
        }
        var trial = PlanTrial(plan)
        trial.draft.spending.countOn(rounded)
        let effect = try? await Planner.effect(of: trial, library: library.library, before: basis.day,
                                               options: PlannerOptions(today: library.asOfDate))
        guard !Task.isCancelled else { return }
        found = effect?.mondaysSooner.flatMap {
            $0 > 0 ? Found(spare: spare, budget: rounded.usual, mondays: $0) : nil
        }
    }
}
