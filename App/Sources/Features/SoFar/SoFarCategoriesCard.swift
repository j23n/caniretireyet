import Model
import SwiftUI
import Tracker

/// *Spent by category* on So far (UI.md, "Where your money went"): a row
/// for each category the year's spending lines were sorted into, largest
/// first, with its share of what was spent and a bar in its color, then
/// *Not sorted*, the rest of what was spent. A row opens its lines.
struct SoFarCategoriesCard: View {
    let flow: CashFlow
    let year: Int
    let currency: CurrencyCode

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var opened: CategoryRowID?

    var body: some View {
        let rows = CategoryRow.rows(flow)
        let largest = max(rows.map(\.amount).max() ?? 0, 1)
        Card {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.element.id) { offset, row in
                    if offset > 0 { Divider() }
                    Button {
                        opened = row.id
                    } label: {
                        rowView(row, largest: largest)
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("Spending lines are sorted on a month's page. What isn't sorted is the rest of what was spent, "
                + "card payments and cash among it.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        } header: {
            SectionHeader("Spent by category") {
                Text(verbatim: String(year))
                    .font(.app(.footnote))
                    .monospacedDigit()
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
        }
        .sheet(item: $opened) { id in
            NavigationStack {
                CategoryLinesView(id: id, flow: flow, currency: currency)
            }
            #if os(macOS)
            .frame(minWidth: 460, minHeight: 520)
            #endif
        }
    }

    private func rowView(_ row: CategoryRow, largest: Decimal) -> some View {
        let category = row.category.map(library.settings.category)
        let tint = category.map(CategoryTint.init) ?? CategoryTint(.grey)
        return HStack(alignment: .center, spacing: Metrics.m) {
            Text(verbatim: category?.effectiveEmoji ?? "❔")
                .frame(width: 30, height: 30)
                .background(tint.surface, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: category.map { CategoryBadge.shortName($0.name) } ?? "Not sorted")
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .privacySensitiveInFeedback(category.map { !$0.isBuiltIn } ?? false)
                    Spacer(minLength: Metrics.s)
                    AmountText(row.amount, currency: currency)
                        .font(.app(.subheadline).weight(.semibold))
                }
                HStack(spacing: Metrics.s) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(category == nil ? Palette.mutedInk : tint.accent)
                            .frame(width: max(2, proxy.size.width * CGFloat((row.amount / largest).doubleValue)))
                    }
                    .frame(height: 6)
                    .privacySensitiveInFeedback()
                    Text(verbatim: share(row))
                        .font(.app(.caption))
                        .monospacedDigit()
                        .foregroundStyle(Palette.secondaryInk)
                        .frame(minWidth: 36, alignment: .trailing)
                        .privacySensitiveInFeedback()
                }
            }
            Image(systemName: "chevron.right")
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Palette.mutedInk)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows its lines")
    }

    /// "12%": the row's share of what was spent.
    private func share(_ row: CategoryRow) -> String {
        guard flow.spent > 0 else { return "" }
        return AmountFormat.percent(row.amount / flow.spent, digits: 0, locale: locale)
    }
}

/// Which row of *Spent by category* is open: a category, or *Not sorted*.
struct CategoryRowID: Hashable, Identifiable {
    let category: CategoryID?
    var id: String { category?.rawValue ?? "" }
}

/// A row of *Spent by category*.
struct CategoryRow: Hashable, Identifiable {
    /// `nil` for *Not sorted*.
    let category: CategoryID?
    let amount: Decimal
    let lines: Int

    var id: CategoryRowID { CategoryRowID(category: category) }

    /// The categories, largest first, then *Not sorted* when something is.
    static func rows(_ flow: CashFlow) -> [CategoryRow] {
        var rows = flow.categories.entries.map { CategoryRow(category: $0.category, amount: $0.amount, lines: $0.lines) }
        if flow.notSorted > 0 {
            rows.append(CategoryRow(category: nil, amount: flow.notSorted, lines: flow.categories.unsortedLines.count))
        }
        return rows
    }
}

/// A category's lines over the year, newest first, by month with each
/// month's total; for *Not sorted*, the spending lines without a category.
private struct CategoryLinesView: View {
    let id: CategoryRowID
    let flow: CashFlow
    let currency: CurrencyCode

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let lines = id.category.map { flow.categories.lines(in: $0) } ?? flow.categories.unsortedLines
        let months = CategoryLinesByMonth.months(lines)
        List {
            ForEach(months, id: \.month) { month in
                Section {
                    ForEach(month.lines, id: \.line.key) { line in
                        row(line)
                    }
                } header: {
                    HStack {
                        Text(verbatim: AmountFormat.monthName(month.month.firstDay, locale: locale))
                            .privacySensitiveInFeedback()
                        Spacer()
                        AmountText(month.total, currency: currency)
                    }
                }
            }
            Section {
            } footer: {
                Text(id.category == nil
                     ? "Card payments and cash spent without a line aren't listed. Choose a category for a line "
                        + "on its month's page."
                     : "Change a line's category on its month's page.")
            }
        }
        .overlay {
            if lines.isEmpty {
                ContentUnavailableView("No lines", systemImage: "list.bullet",
                                       description: Text("No spending line was sorted here this year."))
            }
        }
        .sheetTitle(LocalizedStringKey(title)) { dismiss() }
    }

    private var title: String {
        guard let category = id.category.map(library.settings.category) else { return "Not sorted" }
        return "\(category.effectiveEmoji) \(category.name)"
    }

    private func row(_ line: CategorySpending.Line) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(line.line.text.isEmpty ? "No text" : line.line.text)
                    .lineLimit(2)
                    .privacySensitiveInFeedback()
                Text(AmountFormat.shortDate(line.line.date, locale: locale))
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
            Spacer(minLength: Metrics.s)
            AmountText(line.spent, currency: currency, precision: .cents)
        }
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
