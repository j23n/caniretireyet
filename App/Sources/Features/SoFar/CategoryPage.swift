import Model
import SwiftUI
import Tracker

/// A category's page (UI.md, "Where your money went"): what it took a month
/// and its share of what was spent, each month as a bar, the shops it went
/// to, and its lines by month, newest first. A line opens its editor. For
/// *Not sorted*, the spending lines without a category, to sort.
struct CategoryPage: View {
    let id: CategoryRowID
    let option: CashFlowOption
    let before: CashFlowOption?
    let currency: CurrencyCode

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let page = CategoryDetail(id.category, option: option, before: before)
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                tiles(page)
                if id.category != nil, option.months.count > 1 {
                    monthsCard(page)
                }
                if !page.places.isEmpty {
                    placesCard(page)
                }
                if page.lines.isEmpty {
                    Card {
                        Text("No lines here: this was spent without a statement line.")
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                ForEach(CategoryLinesByMonth.months(page.lines), id: \.month) { month in
                    linesCard(month)
                }
                Text("Lines land here from the import's suggestions and your remembered rules. Open a line to "
                    + "change its category.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationDestination(for: BankLineKey.self) { key in
            CategoryLineEditor(key: key)
        }
        .personalNavigationTitle(title, hidden: "Category")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") { dismiss() }
            }
        }
    }

    private var category: SpendingCategory? { id.category.map(library.settings.category) }

    private var title: String {
        guard let category else { return "Not sorted" }
        return "\(category.effectiveEmoji) \(CategoryBadge.shortName(category.name))"
    }

    // MARK: Tiles

    private func tiles(_ page: CategoryDetail) -> some View {
        TileGrid {
            HalfTile(title: option.months.count > 1 ? "A month" : "This month") {
                AmountText(page.aMonth, currency: currency, tabular: false)
            } caption: {
                if let beforeAMonth = page.aMonthBefore {
                    AmountSentenceText("\(amount: amount(beforeAMonth)) the year before")
                } else {
                    Text("spent here")
                }
            }
            .tileSize(.small)
            HalfTile(title: "Of what you spent") {
                Text(verbatim: page.share.map { AmountFormat.percent($0, digits: 0, locale: locale) } ?? "—")
                    .monospacedDigit()
                    .privacySensitiveInFeedback()
            } caption: {
                AmountSentenceText("\(amount: amount(page.total)) in all")
            }
            .tileSize(.small)
        }
    }

    private func amount(_ value: Decimal) -> String {
        AmountFormat.amount(value, currency: currency, locale: locale)
    }

    // MARK: Month by month

    /// A bar for each month of the period, and the year before's month as a
    /// dashed line.
    private func monthsCard(_ page: CategoryDetail) -> some View {
        let byMonth = CategoryLinesByMonth.months(page.lines)
        let bars = option.months.map { month in
            MonthBar(month: month, amount: max(byMonth.first { $0.month == month }?.total ?? 0, 0))
        }
        let largest = max(bars.map(\.amount).max() ?? 0, page.aMonthBefore ?? 0, 1)
        let height: CGFloat = 96
        return Card("Month by month") {
            HStack(alignment: .bottom, spacing: Metrics.xs) {
                ForEach(bars) { bar in
                    let share = bar.amount / largest
                    VStack(spacing: Metrics.xs) {
                        UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3, style: .continuous)
                            .fill(CategoryTint(category?.effectiveColor ?? .grey).accent)
                            .frame(height: bar.amount > 0 ? max(1, height * CGFloat(share.doubleValue)) : 0)
                            .frame(height: height, alignment: .bottom)
                        Text(verbatim: initial(bar.month))
                            .font(.app(.caption))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: AmountFormat.monthName(bar.month.firstDay, locale: locale)))
                    .accessibilityValue(Text(verbatim: "\(AmountFormat.percent(share, digits: 0, locale: locale)) of the tallest"))
                }
            }
            .overlay(alignment: .top) {
                if let beforeAMonth = page.aMonthBefore {
                    AcrossLine()
                        .stroke(Palette.secondaryInk, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .frame(height: 1.5)
                        .offset(y: height * (1 - CGFloat((beforeAMonth / largest).doubleValue)))
                        .accessibilityHidden(true)
                }
            }
            .privacySensitiveInFeedback()
            if page.aMonthBefore != nil {
                Text("The dashed line is the year before, a month.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
    }

    private struct MonthBar: Identifiable {
        let month: YearMonth
        let amount: Decimal
        var id: YearMonth { month }
    }

    /// "J" for January.
    private func initial(_ month: YearMonth) -> String {
        month.firstDay.dateValue.formatted(.dateTime.month(.narrow).locale(locale))
    }

    /// A line across the middle of its frame.
    private struct AcrossLine: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.minX, y: rect.midY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            }
        }
    }

    // MARK: Where

    private func placesCard(_ page: CategoryDetail) -> some View {
        Card("Where") {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(page.places, id: \.name) { place in
                    placeRow(place, isPersonal: true)
                }
                if let others = page.otherPlaces {
                    placeRow(others, isPersonal: false)
                }
            }
        }
    }

    private func placeRow(_ place: NamedLines, isPersonal: Bool) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
            Text(verbatim: place.name)
                .lineLimit(1)
                .privacySensitiveInFeedback(isPersonal)
            Text(verbatim: Wording.count(place.lines, "line"))
                .font(.app(.caption))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize()
            Spacer(minLength: Metrics.s)
            AmountText(place.amount, currency: currency)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    // MARK: Lines

    private func linesCard(_ month: CategoryLinesByMonth.Month) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(month.lines, id: \.line.key) { line in
                    NavigationLink(value: line.line.key) {
                        lineRow(line)
                    }
                    .buttonStyle(.plain)
                }
            }
        } header: {
            SectionHeader(AmountFormat.monthName(month.month.firstDay, locale: locale)) {
                AmountText(month.total, currency: currency)
            }
        }
    }

    private func lineRow(_ line: CategorySpending.Line) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: line.line.text.isEmpty ? "No text" : line.line.text)
                    .lineLimit(2)
                    .privacySensitiveInFeedback()
                Text(verbatim: lineDetail(line.line))
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
            Spacer(minLength: Metrics.s)
            AmountText(line.spent, currency: currency, precision: .cents)
            Image(systemName: "chevron.right")
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Palette.mutedInk)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// "28 Oct · Conto corrente".
    private func lineDetail(_ line: BankLine) -> String {
        let account = library.library.accounts[line.account]?.name ?? line.account.rawValue
        return "\(AmountFormat.shortDate(line.date, locale: locale)) · \(account)"
    }
}

/// The editor of a line opened from its category's page (``MonthLineEditor``),
/// in the month whose value counts it.
private struct CategoryLineEditor: View {
    let key: BankLineKey

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let records = library.library
        ScrollView {
            if let account = records.accounts[key.account],
               let end = records.valuations(for: key.account).first(where: { $0.date >= key.date })?.date,
               let month = records.accountMonth(of: key.account, through: end),
               let line = month.lines.first(where: { $0.key == key }) {
                MonthLineEditor(line: line, month: month, account: account) { dismiss() }
                    .padding(Metrics.l)
            } else {
                ContentUnavailableView("This line is gone", systemImage: "list.bullet")
            }
        }
        .background(Palette.page)
        .navigationTitle("Line")
    }
}

/// A category's lines by month, newest first, each month's total in the
/// base currency.
enum CategoryLinesByMonth {
    struct Month: Hashable {
        let month: YearMonth
        let total: Decimal
        let lines: [CategorySpending.Line]
    }

    /// `lines`, newest first, by the month of their date.
    static func months(_ lines: [CategorySpending.Line]) -> [Month] {
        let byMonth = Dictionary(grouping: lines) { $0.line.date.yearMonth }
        return byMonth.keys.sorted(by: >).map { month in
            let lines = (byMonth[month] ?? []).sorted { $0.line.key > $1.line.key }
            return Month(month: month, total: lines.reduce(Decimal(0)) { $0 + $1.spent }, lines: lines)
        }
    }
}
