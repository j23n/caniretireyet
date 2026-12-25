import Glance
import Model
import SwiftUI
import WidgetKit

// The latest month against its budget (UI.md, "Widgets"): what's left over
// in all, and the categories with the least left. They open Budget. While
// the device is locked the bars keep their shape, amounts draw as placeholders
// and what's left shows in per cent; lock screen widgets never show amounts.

/// A budget widget on the card: its content from the month and its
/// currency, or before there's one, a message.
private struct BudgetCard<Content: View>: View {
    var entry: GlanceEntry
    var title: String
    @ViewBuilder let content: (BudgetGlance, WidgetMoney) -> Content

    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, let budget = snapshot.budget {
                content(budget, WidgetMoney(currency: snapshot.currency, locale: locale))
            } else {
                WidgetMessage(title: title, systemImage: "chart.pie",
                              message: entry.snapshot == nil ? WidgetEmpty.noSnapshot : WidgetEmpty.noMonth)
            }
        }
        .cardBackground()
    }
}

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
        glance(kind: Self.kind, name: "Your month", description: "What you spent this month, against your budget.",
               families: [.medium, .large], link: .budget) { entry, family in
            MonthSpending(entry: entry, showsGroups: family == .large)
        }
    }
}

/// "Budget in November · 271 € left over", the bar, and in the large size a
/// row for each category.
struct MonthSpending: View {
    var entry: GlanceEntry
    var showsGroups: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        BudgetCard(entry: entry, title: "Your month") { month, money in
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    WidgetLabel(title: "Budget in \(month.monthName(locale: locale))", systemImage: "chart.pie")
                    Spacer(minLength: 0)
                    if let toGo = month.toGo(on: entry.today) {
                        Text(verbatim: toGo)
                            .font(.caption)
                            .foregroundStyle(Palette.secondaryInk)
                            .lineLimit(1)
                    }
                }
                AmountSentenceText(title(month, money))
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.top, 6)
                AmountSentenceText(detail(month, money))
                    .font(.caption)
                    .foregroundStyle(Palette.secondaryInk)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .padding(.top, 2)
                BudgetStrip(pieces: pieces(month), whole: month.budget ?? month.spent, height: 10)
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
    }

    private func title(_ month: BudgetGlance, _ money: WidgetMoney) -> AmountSentence {
        guard let left = month.leftOver else { return "\(amount: money.amount(month.spent)) spent" }
        guard left.rounded(scale: 0) != 0 else { return "Right on budget" }
        return left > 0 ? "\(amount: money.amount(left)) left over" : "\(amount: money.amount(-left)) over"
    }

    private func detail(_ month: BudgetGlance, _ money: WidgetMoney) -> AmountSentence {
        guard let budget = month.budget else { return "Give it a budget to see what’s left over." }
        let spent: AmountSentence = "You spent \(amount: money.amount(month.spent)) of \(amount: money.amount(budget))"
        guard month.putAside > 0 else { return spent + "." }
        return spent + " and put \(amount: money.amount(month.putAside)) aside."
    }

    private func pieces(_ month: BudgetGlance) -> [BudgetStrip.Piece] {
        month.groups.map {
            BudgetStrip.Piece(id: $0.id.rawValue, amount: $0.spent, color: CategoryTint($0.color).accent)
        } + [
            BudgetStrip.Piece(id: "rest", amount: month.rest, color: CategoryTint.neutral.accent),
            BudgetStrip.Piece(id: "aside", amount: month.putAside, color: BudgetStrip.asideColor),
        ]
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
            AmountSentenceText(amounts)
                .foregroundStyle(Palette.secondaryInk)
                .monospacedDigit()
        }
        .font(.footnote)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .accessibilityElement(children: .combine)
    }

    private var amounts: AmountSentence {
        let spent: AmountSentence = "\(amount: money.amount(group.spent))"
        return group.budget.map { spent + " of \(amount: money.amount($0))" } ?? spent
    }
}

// MARK: - What's left

struct BudgetLeftWidget: Widget {
    static let kind = "BudgetLeft"

    var body: some WidgetConfiguration {
        glance(kind: Self.kind, name: "Left in the budget",
               description: "The categories with the least left of the month's budget.",
               families: [.medium, .rectangular, .circular], link: .budget) { entry, family in
            switch family {
            case .rectangular: BudgetLeftRectangular(entry: entry)
            case .circular: BudgetLeftCircular(entry: entry)
            default: BudgetLeftMedium(entry: entry)
            }
        }
    }
}

/// How a group stands against its budget, in words.
private struct StandingWords {
    var standing: GroupGlance.Standing
    var money: WidgetMoney

    var isOver: Bool { if case .over = standing { true } else { false } }

    /// "172 € left", "12 € over", "On budget".
    var amount: AmountSentence {
        switch standing {
        case .onBudget: "On budget"
        case .left(let amount, _): "\(amount: money.amount(amount)) left"
        case .over(let amount, _): "\(amount: money.amount(amount)) over"
        }
    }

    /// "34% left", "4% over", "On budget".
    var share: String {
        switch standing {
        case .onBudget: "On budget"
        case .left(_, let share): "\(money.percent(share)) left"
        case .over(_, let share): "\(money.percent(share)) over"
        }
    }
}

/// "Left in December · 8 days to go", and up to three groups with a bar.
struct BudgetLeftMedium: View {
    var entry: GlanceEntry
    @Environment(\.locale) private var locale

    var body: some View {
        BudgetCard(entry: entry, title: "Left in the budget") { month, money in
            let groups = month.closest(3)
            if groups.isEmpty {
                WidgetMessage(title: "Left in the budget", systemImage: "chart.pie",
                              message: WidgetEmpty.noBudget)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(verbatim: "Left in \(month.monthName(locale: locale))")
                            .fontWeight(.semibold)
                            .foregroundStyle(Palette.ink)
                        Spacer(minLength: 0)
                        if let toGo = month.toGo(on: entry.today) {
                            Text(verbatim: toGo).foregroundStyle(Palette.secondaryInk)
                        }
                    }
                    .font(.subheadline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    ForEach(groups) { group in
                        Spacer(minLength: 4)
                        BudgetLeftRow(group: group, money: money)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
        }
    }
}

private struct BudgetLeftRow: View {
    var group: GroupGlance
    var money: WidgetMoney

    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        if let standing = group.standing {
            let words = StandingWords(standing: standing, money: money)
            let tint = CategoryTint(group.color)
            HStack(spacing: 10) {
                Text(verbatim: group.emoji)
                    .font(.callout)
                    .accessibilityLabel(Text(verbatim: group.name))
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(tint.accent.opacity(0.25))
                        Capsule().fill(words.isOver ? Palette.negative : tint.accent)
                            .frame(width: proxy.size.width * (1 - (group.shareLeft ?? 0)))
                    }
                }
                .frame(height: 9)
                .accessibilityHidden(true)
                Group {
                    if redactionReasons.hidesAmounts {
                        Text(verbatim: words.share)
                    } else {
                        AmountSentenceText(words.amount)
                    }
                }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(words.isOver ? Palette.negative : Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(width: 88, alignment: .trailing)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// On the lock screen: the group with the least left, by its name, in per
/// cent.
struct BudgetLeftRectangular: View {
    var entry: GlanceEntry
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let snapshot = entry.snapshot, let month = snapshot.budget, let group = month.closest(1).first,
               let standing = group.standing {
                let money = WidgetMoney(currency: snapshot.currency, locale: locale)
                Text(verbatim: "\(group.emoji) \(group.name)")
                    .font(.headline)
                    .widgetAccentable()
                Text(verbatim: StandingWords(standing: standing, money: money).share)
                Text(verbatim: month.toGo(on: entry.today) ?? month.monthName(locale: locale))
            } else {
                Text(verbatim: "Left in the budget")
                    .font(.headline)
                    .widgetAccentable()
                Text(verbatim: "After your first month with one")
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .clearBackground()
    }
}

/// On the lock screen: how much of the whole budget is left, as a ring
/// around "24% in all". One group can have more left, or less.
struct BudgetLeftCircular: View {
    var entry: GlanceEntry
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if let snapshot = entry.snapshot, let left = snapshot.budget?.shareLeft {
                Gauge(value: left) {
                    Text(verbatim: "Left in the budget")
                } currentValueLabel: {
                    VStack(spacing: 0) {
                        Text(verbatim: WidgetMoney(currency: snapshot.currency, locale: locale).percent(left))
                        Text(verbatim: "in all")
                            .font(.system(size: 9, weight: .medium))
                    }
                }
                .gaugeStyle(.accessoryCircularCapacity)
                .widgetAccentable()
            } else {
                ZStack {
                    AccessoryWidgetBackground()
                    Image(systemName: "chart.pie")
                }
                .accessibilityLabel("No budget yet")
            }
        }
        .clearBackground()
    }
}
