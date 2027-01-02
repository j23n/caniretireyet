import Glance
import Model
import SwiftUI
import WidgetKit

// What the last whole month cost (UI.md, "Widgets"), of what was planned and
// by category. It opens Spending. While the device is locked the bar keeps its shape and
// amounts draw as placeholders.

extension MonthGlance {
    /// "December".
    func monthName(locale: Locale) -> String {
        AmountFormat.monthName(month.firstDay, locale: locale)
    }
}

// MARK: - The month

struct MonthWidget: Widget {
    static let kind = "Month"

    var body: some WidgetConfiguration {
        glance(kind: Self.kind, name: "Your month", description: "What you spent last month, by category, and what was planned.",
               families: [.medium, .large], link: .spending) { entry, family in
            MonthSpending(entry: entry, showsGroups: family == .large)
        }
    }
}

/// "Spent in November", what it was and what was planned, the bar, and in
/// the large size a row for each category.
struct MonthSpending: View {
    var entry: GlanceEntry
    var showsGroups: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, let month = snapshot.month {
                content(month, WidgetMoney(currency: snapshot.currency, locale: locale))
            } else {
                WidgetMessage(title: "Your month", systemImage: "chart.pie",
                              message: entry.snapshot == nil ? WidgetEmpty.noSnapshot : WidgetEmpty.noMonth)
            }
        }
        .cardBackground()
    }

    private func content(_ month: MonthGlance, _ money: WidgetMoney) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetLabel(title: "Spent in \(month.monthName(locale: locale))", systemImage: "chart.pie")
            AmountSentenceText("\(amount: money.amount(month.spent))")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 6)
            if let planned = month.planned {
                AmountSentenceText("\(amount: money.amount(planned)) was planned")
                    .font(.caption)
                    .foregroundStyle(Palette.secondaryInk)
                    .lineLimit(1)
                    .padding(.top, 2)
            }
            CategoryStrip(pieces: pieces(month), whole: month.planned ?? month.spent, height: 10)
                .padding(.top, 10)
            if showsGroups {
                ForEach(month.groups.prefix(6)) { group in
                    Spacer(minLength: 4)
                    MonthGroupRow(group: group, money: money)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func pieces(_ month: MonthGlance) -> [CategoryStrip.Piece] {
        month.groups.map {
            CategoryStrip.Piece(id: $0.id.rawValue, amount: $0.spent, color: CategoryTint($0.color).accent)
        } + [CategoryStrip.Piece(id: "rest", amount: month.rest, color: CategoryTint.neutral.accent)]
    }
}

private struct MonthGroupRow: View {
    var group: GroupGlance
    var money: WidgetMoney

    var body: some View {
        HStack(spacing: 8) {
            Text(verbatim: group.emoji)
                .accessibilityHidden(true)
            Text(verbatim: group.name)
                .foregroundStyle(Palette.ink)
            Spacer(minLength: 4)
            AmountSentenceText("\(amount: money.amount(group.spent))")
                .foregroundStyle(Palette.secondaryInk)
                .monospacedDigit()
        }
        .font(.footnote)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
    }
}
