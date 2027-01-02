import Model
import SwiftUI
import Tracker

/// The month or the year shown, with a round button to each side of it, and
/// a line under it.
struct PeriodTitle: View {
    let title: String
    var line: AmountSentence?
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
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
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

/// A month: what was spent, as a figure and as a bar in its categories'
/// colors.
struct SpendingMonthCard: View {
    let month: SpendingMonth
    let words: SpendingWords
    /// The day the files go to, when they don't have all of the month yet.
    var upTo: CalendarDate?
    let back: (() -> Void)?
    let on: (() -> Void)?

    var body: some View {
        Card {
            PeriodTitle(title: words.month(month.month), previous: "Previous month", next: "Next month",
                        back: back, on: on)
            if let upTo {
                Text(verbatim: "up to \(AmountFormat.shortDate(upTo, locale: words.locale))")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
            CategoryStrip(pieces: words.pieces(month), whole: month.spent)
            spent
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
}

/// A year: what was spent, and a bar for each month, which opens it.
struct SpendingYearCard: View {
    let year: SpendingYear
    let words: SpendingWords
    let back: (() -> Void)?
    let on: (() -> Void)?
    let open: (YearMonth) -> Void

    var body: some View {
        Card {
            PeriodTitle(title: SpendingWords.title(of: year),
                        line: words.spent(in: year),
                        previous: "Previous year", next: "Next year", back: back, on: on)
            MonthBars(bars: year.months.map {
                MonthBars.Bar(month: $0.month, amount: max(0, $0.spent),
                              spoken: "\(amount: words.amount($0.spent)) spent")
            }, color: Palette.accent.opacity(0.45), height: 120, open: open)
        }
    }
}

extension SpendingWords {
    /// The colors of a category, or of what has none.
    func tint(_ category: CategoryID?) -> CategoryTint {
        category.map { CategoryTint(settings.category(settings.group(of: $0))) } ?? .neutral
    }

    /// The month's bar: a piece for each category.
    func pieces(_ month: SpendingMonth) -> [CategoryStrip.Piece] {
        SpendingRow.rows([month]).map {
            CategoryStrip.Piece(id: $0.id, amount: $0.amount, color: tint($0.category).accent)
        }
    }
}

/// *Spending by category*: a row for each, which opens its page, what still
/// has to be sorted, and *Edit* for the categories themselves.
struct SpendingRowsCard: View {
    let months: [SpendingMonth]
    /// "a month" for a year's averages; `nil` for a month, which the card
    /// above names.
    var period: LocalizedStringKey?
    let words: SpendingWords

    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        let rows = SpendingRow.rows(months)
        let largest = rows.map(\.amount).max() ?? 0
        let unsorted = months.reduce(0) { $0 + SortQueue.unsorted($1).count }
        Card {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Divider() }
                    Button { navigation.spendingSheet = .category(row.category) } label: {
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
                    Button("Sort \(unsorted)") { navigation.spendingSheet = .sort(months.map(\.month)) }
                        .buttonStyle(.bordered)
                }
            }
        } header: {
            SectionHeader("Spending by category") {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
                    if let period {
                        Text(period)
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                    Button("Edit") { navigation.spendingSheet = .categories }
                        .textButtonStyle()
                        .accessibilityLabel("Edit categories")
                }
            }
        }
    }

    private func row(_ row: SpendingRow, largest: Decimal) -> some View {
        let tint = words.tint(row.category)
        let isPersonal = row.category.map { !words.settings.category($0).isBuiltIn } ?? false
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: words.emoji(row.category), tint: tint)
                .privacySensitiveInFeedback(isPersonal)
            VStack(alignment: .leading, spacing: 4) {
                LineOrStack(
                    Text(verbatim: words.name(row.category))
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .privacySensitiveInFeedback(isPersonal),
                    AmountText(row.amount)
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .monospacedDigit()
                        .lineLimit(1),
                    spread: true)
                SpendingRowBar(share: row.share(of: largest), color: tint.accent)
            }
            RowChevron()
        }
        .padding(.vertical, Metrics.s)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows its months and transactions")
    }
}
