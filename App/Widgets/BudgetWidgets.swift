import Glance
import Model
import SwiftUI
import WidgetKit

// What the latest month cost (UI.md, "Widgets"), in all and by category. It
// opens Spending. While the device is locked the bar keeps its shape and
// amounts draw as placeholders.

extension BudgetGlance {
    /// "December".
    func monthName(locale: Locale) -> String {
        AmountFormat.monthName(month.firstDay, locale: locale)
    }

    /// "8 days to go", "Last day"; `nil` once the month is over.
    func toGo(on today: CalendarDate) -> String? {
        daysToGo(on: today).map { days in
            days == 0 ? "Last day" : "\(days) day\(days == 1 ? "" : "s") to go"
        }
    }
}

// MARK: - The month

struct MonthWidget: Widget {
    static let kind = "Month"

    var body: some WidgetConfiguration {
        glance(kind: Self.kind, name: "Your month", description: "What you spent this month, by category.",
               families: [.medium, .large], link: .budget) { entry, family in
            MonthSpending(entry: entry, showsGroups: family == .large)
        }
    }
}

/// "Spent in November", what it was, the bar, and in the large size a row
/// for each category.
struct MonthSpending: View {
    var entry: GlanceEntry
    var showsGroups: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, let month = snapshot.budget {
                content(month, WidgetMoney(currency: snapshot.currency, locale: locale))
            } else {
                WidgetMessage(title: "Your month", systemImage: "chart.pie",
                              message: entry.snapshot == nil ? WidgetEmpty.noSnapshot : WidgetEmpty.noMonth)
            }
        }
        .cardBackground()
    }

    private func content(_ month: BudgetGlance, _ money: WidgetMoney) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                WidgetLabel(title: "Spent in \(month.monthName(locale: locale))", systemImage: "chart.pie")
                Spacer(minLength: 0)
                if let toGo = month.toGo(on: entry.today) {
                    Text(verbatim: toGo)
                        .font(.caption)
                        .foregroundStyle(Palette.secondaryInk)
                        .lineLimit(1)
                }
            }
            AmountSentenceText("\(amount: money.amount(month.spent))")
                .font(.system(size: 28, weight: .semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.top, 6)
            BudgetStrip(pieces: pieces(month), whole: month.spent, height: 10)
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

    private func pieces(_ month: BudgetGlance) -> [BudgetStrip.Piece] {
        month.groups.map {
            BudgetStrip.Piece(id: $0.id.rawValue, amount: $0.spent, color: CategoryTint($0.color).accent)
        } + [BudgetStrip.Piece(id: "rest", amount: month.rest, color: CategoryTint.neutral.accent)]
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
