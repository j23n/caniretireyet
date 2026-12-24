import Glance
import Model
import SwiftUI
import WidgetKit

// A month's money (UI.md, "Widgets of the new design"): where it went, in
// blocks, and what's left of the budget. They open Budget. While the device
// is locked the blocks are the same size, amounts draw as placeholders and
// what's left shows in per cent; lock screen widgets never show amounts.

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
                WidgetMessage(title: title, systemImage: "square.grid.2x2",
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

// MARK: - A month in blocks

struct MonthWidget: Widget {
    static let kind = "Month"

    var body: some WidgetConfiguration {
        glance(kind: Self.kind, name: "Your month", description: "Where the month's money went, in blocks.",
               families: [.medium, .large], link: .budget) { entry, _ in
            MonthBlocks(entry: entry)
        }
    }
}

struct MonthBlocks: View {
    var entry: GlanceEntry
    @Environment(\.locale) private var locale

    var body: some View {
        BudgetCard(entry: entry, title: "Your month") { month, money in
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(verbatim: month.monthName(locale: locale))
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.ink)
                    Spacer(minLength: 0)
                    if let toGo = month.toGo(on: entry.today) {
                        Text(verbatim: toGo).foregroundStyle(Palette.secondaryInk)
                    }
                }
                .font(.caption)
                .lineLimit(1)
                WidgetBlockMap(blocks: WidgetBlock.blocks(of: month), money: money)
            }
        }
    }
}

/// A block of a month: a group of spending, what's kept, tax, or what no
/// category explains.
struct WidgetBlock: Hashable {
    var name: String
    var emoji: String
    var tint: BlockTint
    var amount: Decimal

    /// Named as Budget's blocks are.
    static func blocks(of month: BudgetGlance) -> [WidgetBlock] {
        let groups = month.groups.map {
            WidgetBlock(name: $0.name, emoji: $0.emoji, tint: BlockTint($0.color), amount: $0.spent)
        }
        let others = [
            WidgetBlock(name: "Not sorted", emoji: "❔", tint: .neutral, amount: month.notSorted),
            WidgetBlock(name: "Tax", emoji: "🏛️", tint: .neutral, amount: month.tax),
            WidgetBlock(name: "You kept", emoji: "🌴", tint: .kept, amount: month.kept),
        ]
        return (groups + others).filter { $0.amount > 0 }
    }
}

/// The blocks, each as large as its amount, or all the same size while
/// amounts are hidden. Blocks too small to read share one.
struct WidgetBlockMap: View {
    var blocks: [WidgetBlock]
    var money: WidgetMoney

    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        GeometryReader { proxy in
            let areas = blocks.map { redactionReasons.hidesAmounts ? 1 : $0.amount.doubleValue }
            let tiles = Treemap.tiles(areas, in: proxy.size, spacing: 4, smallest: 22)
            ZStack(alignment: .topLeading) {
                ForEach(tiles, id: \.indices) { tile in
                    WidgetBlockTile(blocks: tile.indices.map { blocks[$0] }, money: money)
                        .frame(width: tile.frame.width, height: tile.frame.height)
                        .offset(x: tile.frame.minX, y: tile.frame.minY)
                }
            }
        }
    }
}

private struct WidgetBlockTile: View {
    var blocks: [WidgetBlock]
    var money: WidgetMoney

    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        let block = blocks.count == 1 ? blocks.first : nil
        let tint = block?.tint ?? .neutral
        // Tinted, everything takes one color: the surface has to let the words show.
        let isFullColor = renderingMode == .fullColor
        Group {
            if let block { face(block) } else { shared }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .foregroundStyle(isFullColor ? tint.ink : .primary)
        .background(tint.surface.opacity(isFullColor ? 1 : 0.25), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: block?.name ?? "\(blocks.count) smaller ones"))
    }

    /// As much of the block as fits.
    private func face(_ block: WidgetBlock) -> some View {
        let emoji = Text(verbatim: block.emoji)
        let amount = Text(verbatim: money.amount(block.amount)).privacySensitiveAmount()
        return ViewThatFits(in: [.horizontal, .vertical]) {
            tall(block, emoji: .title, amount: .title2)
            tall(block, emoji: .title3, amount: .headline)
            VStack(alignment: .leading, spacing: 0) {
                emoji.font(.callout)
                Spacer(minLength: 0)
                amount.font(.footnote.bold())
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            HStack(spacing: 4) {
                emoji
                amount.bold()
            }
            .font(.caption)
            .padding(.horizontal, 6)
            emoji.font(.callout)
            emoji.font(.caption2)
        }
    }

    private func tall(_ block: WidgetBlock, emoji: Font, amount: Font) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: block.emoji).font(emoji)
            Spacer(minLength: 0)
            Text(verbatim: block.name).font(.caption.weight(.semibold))
            Text(verbatim: money.amount(block.amount)).font(amount.bold()).privacySensitiveAmount()
        }
        .padding(8)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var shared: some View {
        ViewThatFits {
            Text(verbatim: blocks.prefix(3).map(\.emoji).joined())
            Text(verbatim: blocks.prefix(2).map(\.emoji).joined())
            Text(verbatim: "…")
        }
        .font(.caption)
    }
}

// MARK: - What's left

struct BudgetLeftWidget: Widget {
    static let kind = "BudgetLeft"

    var body: some WidgetConfiguration {
        glance(kind: Self.kind, name: "Left in the budget",
               description: "The groups with the least left of the month's budget.",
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
                WidgetMessage(title: "Left in the budget", systemImage: "square.grid.2x2",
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
            let tint = BlockTint(group.color)
            HStack(spacing: 10) {
                Text(verbatim: group.emoji)
                    .font(.callout)
                    .accessibilityLabel(Text(verbatim: group.name))
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(tint.solid.opacity(0.25))
                        Capsule().fill(words.isOver ? Calm.over : tint.solid)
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
                .foregroundStyle(words.isOver ? Calm.over : Palette.ink)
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
                    Image(systemName: "square.grid.2x2")
                }
                .accessibilityLabel("No budget yet")
            }
        }
        .clearBackground()
    }
}
