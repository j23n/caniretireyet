import Model
import SwiftUI
import Tracker

/// *Spending by category* on So far (UI.md, "Where your money went"): a row
/// for each category the period's spending lines were sorted into, the most
/// first, with what it took a month, a bar in its color and, for a year, the
/// change from the year before; then *Not sorted*, the rest of what was
/// spent. A row opens its page; *Sort N Lines* opens the lines without a
/// category.
struct SoFarCategoriesCard: View {
    let option: CashFlowOption
    /// The year before, which a year's categories compare with.
    let before: CashFlowOption?
    let currency: CurrencyCode

    @Environment(LibraryStore.self) private var library
    @State private var opened: CategoryRowID?

    private var isMonth: Bool {
        if case .month = option.period { true } else { false }
    }

    var body: some View {
        let rows = CategoryRow.rows(option.flow)
        let largest = max(rows.map(\.amount).max() ?? 0, 1)
        let unsorted = option.flow.categories.unsortedLines.count
        let compares = rows.contains { row in
            row.category.map { option.aMonthBefore($0, before: before) != nil } ?? false
        }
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
            Text(compares
                 ? "The change is from the year before. Not sorted is card bills, cash and accounts without lines."
                 : "Not sorted is card bills, cash and accounts without lines.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            if unsorted > 0 {
                Button("Sort \(Wording.count(unsorted, "Line"))") {
                    opened = CategoryRowID(category: nil)
                }
                .buttonStyle(.bordered)
            }
        } header: {
            SectionHeader("Spending by category") {
                Text(isMonth ? "this month" : "a month")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
        .sheet(item: $opened) { id in
            NavigationStack {
                CategoryPage(id: id, option: option, before: before, currency: currency)
            }
            #if os(macOS)
            .frame(minWidth: 480, minHeight: 600)
            #endif
        }
    }

    private func rowView(_ row: CategoryRow, largest: Decimal) -> some View {
        let category = row.category.map(library.settings.category)
        let tint = CategoryTint(category?.effectiveColor ?? .grey)
        let aMonth = option.aMonth(row.amount)
        let change = row.category
            .flatMap { option.aMonthBefore($0, before: before) }
            .map { aMonth - $0 }
        return HStack(alignment: .center, spacing: Metrics.m) {
            Text(verbatim: category?.effectiveEmoji ?? "❔")
                .frame(width: 30, height: 30)
                .background(tint.surface, in: Circle())
                .privacySensitiveInFeedback(category.map { !$0.isBuiltIn } ?? false)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    Text(verbatim: category.map { CategoryBadge.shortName($0.name) } ?? "Not sorted")
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .privacySensitiveInFeedback(category.map { !$0.isBuiltIn } ?? false)
                    Spacer(minLength: Metrics.s)
                    if let change {
                        CategoryChange(change: change, currency: currency)
                    }
                    AmountText(aMonth, currency: currency)
                        .font(.app(.subheadline).weight(.semibold))
                }
                GeometryReader { proxy in
                    Capsule()
                        .fill(category == nil ? Palette.mutedInk : tint.accent)
                        .frame(width: max(2, proxy.size.width * CGFloat((row.amount / largest).doubleValue)))
                }
                .frame(height: 6)
                .privacySensitiveInFeedback()
                .accessibilityHidden(true)
            }
            Image(systemName: "chevron.right")
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Palette.mutedInk)
                .accessibilityHidden(true)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows its months, shops and lines")
    }
}

/// "▲ 40 €": how much more or less a category took a month than the year
/// before, in gray: spending more isn't good or bad by itself.
private struct CategoryChange: View {
    let change: Decimal
    let currency: CurrencyCode

    var body: some View {
        if change.rounded(scale: 0) != 0 {
            HStack(spacing: 2) {
                Text(verbatim: change > 0 ? "▲" : "▼")
                    .accessibilityLabel(change > 0 ? Text("up") : Text("down"))
                AmountText(abs(change), currency: currency)
            }
            .font(.app(.caption))
            .foregroundStyle(Palette.secondaryInk)
        }
    }
}

/// Which row of *Spending by category* is open: a category, or *Not sorted*.
struct CategoryRowID: Hashable, Identifiable {
    let category: CategoryID?
    var id: String { category?.rawValue ?? "" }
}

/// A row of *Spending by category*.
struct CategoryRow: Hashable, Identifiable {
    /// `nil` for *Not sorted*.
    let category: CategoryID?
    /// What was spent in it over the period.
    let amount: Decimal

    var id: CategoryRowID { CategoryRowID(category: category) }

    /// The categories, the most spent first, then *Not sorted* when
    /// something is.
    static func rows(_ flow: CashFlow) -> [CategoryRow] {
        var rows = flow.categories.entries.map { CategoryRow(category: $0.category, amount: $0.amount) }
        if flow.notSorted > 0 {
            rows.append(CategoryRow(category: nil, amount: flow.notSorted))
        }
        return rows
    }
}
