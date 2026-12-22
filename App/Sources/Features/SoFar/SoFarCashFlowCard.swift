import Model
import Planner
import SwiftUI
import Tracker

/// Where the chosen year's money went on So far (UI.md, "Where your money
/// went"): the cash flow, and what was spent in each category, over the
/// period chosen: the year, its latest month or the last 12 months.
struct SoFarSpending: View {
    let year: PlanProgressYear
    /// The year's pay.
    let rate: SavingsRate
    let currency: CurrencyCode

    @Environment(LibraryStore.self) private var library
    @State private var period: CashFlowPeriod?

    var body: some View {
        let valuator = library.valuator
        let options = CashFlowOption.options(year: year.year, rate: rate, end: year.to, isLatest: year.isLatest,
                                             library: library.library, valuator: valuator)
        if let option = options.first(where: { $0.period == period }) ?? options.first {
            SoFarCashFlowCard(options: options, option: option, period: $period, isSoFar: year.isLatest,
                              currency: currency)
            if !option.flow.categories.isEmpty || !option.flow.categories.unsortedLines.isEmpty {
                SoFarCategoriesCard(option: option,
                                    before: CashFlowOption.yearBefore(year.year, library: library.library,
                                                                      valuator: valuator),
                                    currency: currency)
            }
        }
    }
}

/// *Where your money went* on So far (UI.md, "Where your money went"): the
/// period's cash flow from left to right, from what came in to the tax, what
/// was spent in each category and what was saved, with a sentence over it.
struct SoFarCashFlowCard: View {
    let options: [CashFlowOption]
    let option: CashFlowOption
    @Binding var period: CashFlowPeriod?
    /// Whether the year isn't over: "2026 so far".
    let isSoFar: Bool
    let currency: CurrencyCode

    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    /// The part of the last column tapped on iPhone, whose name shows under the chart.
    @State private var read: CashFlowLayout.Role?

    private var flow: CashFlow { option.flow }

    var body: some View {
        Card {
            if options.count > 1 {
                Picker("Period", selection: $period) {
                    ForEach(options, id: \.period) { option in
                        Text(verbatim: CashFlowWords.name(option.period, isSoFar: isSoFar, locale: locale))
                            .tag(Optional(option.period))
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .personalControl()
            }
            AmountSentenceText(CashFlowWords.sentence(flow.pay, amount: amount))
                .font(.app(.body))
                .fixedSize(horizontal: false, vertical: true)
            if let chart = Self.chart(flow, isWide: layout.isWide) {
                CashFlowChart(chart: chart.layout, settings: library.settings, currency: currency,
                              isWide: layout.isWide, read: $read)
                    .frame(height: chart.height)
                    .padding(.vertical, Metrics.xs)
                if !layout.isWide, let last = chart.layout.lastSplit, !last.isEmpty {
                    readLine(last.first { $0.role == read })
                }
            }
            ForEach(CashFlowWords.notes(flow, amount: amount), id: \.self) { note in
                AmountSentenceText(note)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            SectionHeader("Where your money went") {
                if options.count == 1 {
                    Text(verbatim: CashFlowWords.name(option.period, isSoFar: isSoFar, locale: locale))
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
            }
        }
        .onAppear { if period == nil { period = option.period } }
        .onChange(of: option.period) { _, _ in read = nil }
    }

    /// iPhone's last column has no names: the one tapped, or how to read it.
    @ViewBuilder
    private func readLine(_ node: CashFlowLayout.Node?) -> some View {
        Group {
            if let node {
                HStack(spacing: Metrics.xs) {
                    Text(verbatim: CashFlowWords.title(node.role, settings: library.settings))
                        .fontWeight(.semibold)
                        .privacySensitiveInFeedback(CashFlowWords.isPersonal(node.role, settings: library.settings))
                    AmountText(node.amount, currency: currency)
                }
                .foregroundStyle(Palette.ink)
            } else {
                Text("Tap an amount on the right to see its name.")
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
        .font(.app(.footnote))
        .lineLimit(1)
        .accessibilityHidden(true)
    }

    private func amount(_ value: Decimal) -> String {
        AmountFormat.amount(abs(value), currency: currency, locale: locale)
    }

    /// The chart placed, and its height: tall enough for the labels of its
    /// busiest column.
    static func chart(_ flow: CashFlow, isWide: Bool) -> (layout: CashFlowLayout, height: CGFloat)? {
        guard var chart = CashFlowLayout(flow, splitsPay: isWide) else { return nil }
        let most = (0..<chart.columns).map { chart.nodes(in: $0).count }.max() ?? 1
        let height = isWide ? max(300, CGFloat(most) * 36) : max(240, CGFloat(most) * 26)
        chart.place(height: height, gap: isWide ? 8 : 6, labelHeight: isWide ? 32 : 22)
        return (chart, height)
    }
}

/// The words of *Where your money went*.
enum CashFlowWords {
    /// "2026 so far", "2025", "October", "Last 12 months".
    static func name(_ period: CashFlowPeriod, isSoFar: Bool, locale: Locale) -> String {
        switch period {
        case .year(let year): isSoFar ? "\(String(year)) so far" : String(year)
        case .month(let month): AmountFormat.monthName(month.firstDay, locale: locale)
        case .lastTwelveMonths: "Last 12 months"
        }
    }

    /// What a part of the chart is called.
    static func title(_ role: CashFlowLayout.Role, settings: LibrarySettings) -> String {
        switch role {
        case .moneyIn: "Into your accounts"
        case .income(let name): CategoryBadge.shortName(name)
        case .otherIncome: "Other income"
        case .pension: "Into pensions"
        case .cameIn: "Came in"
        case .saved: "Saved"
        case .spent: "Spent"
        case .tax: "Tax"
        case .group(let group): group == .debts ? "Debts paid off" : group.description
        case .category(let id): CategoryBadge.shortName(settings.category(id).name)
        case .otherCategories: "Other categories"
        case .notSorted: "Not sorted"
        }
    }

    /// Whether the title is the person's own words: who paid them, or a
    /// category of their own.
    static func isPersonal(_ role: CashFlowLayout.Role, settings: LibrarySettings) -> Bool {
        switch role {
        case .income: true
        case .category(let id): !settings.category(id).isBuiltIn
        default: false
        }
    }

    /// "57.600 € came in. You saved 14.800 € of it, spent 33.000 € and paid
    /// 9.800 € in tax."
    static func sentence(_ pay: WhatMoved.Pay, amount: (Decimal) -> String) -> AmountSentence {
        var sentence: AmountSentence = "\(amount: amount(pay.cameIn)) came in. "
        guard pay.savedFromPay >= 0 else {
            sentence += "You spent \(amount: amount(pay.spent)), \(amount: amount(-pay.savedFromPay)) more than "
            sentence += pay.tax > 0 ? "was left after \(amount: amount(pay.tax)) in tax." : "that."
            return sentence
        }
        sentence += "You saved \(amount: amount(pay.savedFromPay)) of it"
        if pay.tax > 0 {
            sentence += ", spent \(amount: amount(pay.spent)) and paid \(amount: amount(pay.tax)) in tax."
        } else {
            sentence += " and spent \(amount: amount(pay.spent))."
        }
        return sentence
    }

    /// What the chart leaves out or can't show, a line each: one-offs, a
    /// flow that can't be drawn, spending that isn't sorted yet or can't be
    /// split, and accounts whose lines couldn't be converted.
    static func notes(_ flow: CashFlow, amount: (Decimal) -> String) -> [AmountSentence] {
        var notes: [AmountSentence] = []
        if !flow.canBeDrawn {
            notes.append("The flow can't be drawn: more went out than came in. Your pay above shows the numbers.")
            return notes
        }
        if flow.pay.oneOffs != 0 {
            notes.append("One-offs added \(amount: amount(flow.pay.oneOffs)) to what you saved; they didn't come in as pay.")
        }
        if flow.categories.isEmpty {
            notes.append("Sort spending lines into categories on a month's page to see what the money went on.")
        } else if flow.notSorted < 0 {
            notes.append("The lines sorted add up to \(amount: amount(-flow.notSorted)) more than was spent, so "
                + "spending isn't split: some income or a move between your accounts may be missing.")
        }
        if !flow.categories.unconverted.isEmpty {
            notes.append("Some accounts' lines couldn't be converted to your currency and aren't sorted here.")
        }
        return notes
    }
}

/// The cash flow's chart: each column's nodes as bars, the ribbons between
/// them, and the labels, which name the node and its amount.
private struct CashFlowChart: View {
    let chart: CashFlowLayout
    let settings: LibrarySettings
    let currency: CurrencyCode
    let isWide: Bool
    /// The part of the last column tapped on iPhone.
    @Binding var read: CashFlowLayout.Role?

    private let barWidth: CGFloat = 10

    var body: some View {
        GeometryReader { proxy in
            let xs = columnXs(width: proxy.size.width)
            ZStack(alignment: .topLeading) {
                ForEach(Array(chart.links.enumerated()), id: \.offset) { _, link in
                    ribbon(link, xs: xs)
                        .fill(color(of: link.to == .cameIn ? link.from : link.to).opacity(0.28))
                }
                ForEach(chart.nodes) { node in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(color(of: node.role))
                        .frame(width: barWidth, height: node.height)
                        .offset(x: xs[node.column], y: node.y)
                }
                ForEach(chart.nodes) { node in
                    label(node, xs: xs, width: proxy.size.width)
                }
            }
        }
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }

    /// The room for the first column's labels, left of its bars.
    private var leadingRoom: CGFloat { isWide ? 120 : 76 }
    /// The room for the last column's labels, right of its bars.
    private var trailingRoom: CGFloat { isWide ? 170 : 84 }

    /// Each column's bars' left edge.
    private func columnXs(width: CGFloat) -> [CGFloat] {
        let first = leadingRoom
        let last = max(first, width - trailingRoom - barWidth)
        guard chart.columns > 1 else { return [first] }
        let step = (last - first) / CGFloat(chart.columns - 1)
        return (0..<chart.columns).map { first + step * CGFloat($0) }
    }

    /// A ribbon from `link.from`'s right edge to `link.to`'s left edge.
    private func ribbon(_ link: CashFlowLayout.Link, xs: [CGFloat]) -> Path {
        guard let from = chart.node(link.from), let to = chart.node(link.to) else { return Path() }
        let x0 = xs[from.column] + barWidth
        let x1 = xs[to.column]
        let middle = (x0 + x1) / 2
        var path = Path()
        path.move(to: CGPoint(x: x0, y: link.fromY))
        path.addCurve(to: CGPoint(x: x1, y: link.toY), control1: CGPoint(x: middle, y: link.fromY),
                      control2: CGPoint(x: middle, y: link.toY))
        path.addLine(to: CGPoint(x: x1, y: link.toY + link.thickness))
        path.addCurve(to: CGPoint(x: x0, y: link.fromY + link.thickness),
                      control1: CGPoint(x: middle, y: link.toY + link.thickness),
                      control2: CGPoint(x: middle, y: link.fromY + link.thickness))
        path.closeSubpath()
        return path
    }

    @ViewBuilder
    private func label(_ node: CashFlowLayout.Node, xs: [CGFloat], width: CGFloat) -> some View {
        let isFirst = node.column == 0
        let isLast = node.column == chart.columns - 1 && node.column > 0
        let room: CGFloat = isFirst ? leadingRoom - 6
            : isLast ? trailingRoom - 6
            : max(40, (xs.count > node.column + 1 ? xs[node.column + 1] - xs[node.column] : trailingRoom) - barWidth - 10)
        let x = isFirst ? xs[node.column] - 6 - room / 2 : xs[node.column] + barWidth + 6 + room / 2
        Group {
            if isLast, !isWide, chart.lastSplit != nil {
                HStack(spacing: 3) {
                    symbol(node.role)
                    AmountText(node.amount, currency: currency)
                }
                .lineLimit(1)
                .fontWeight(read == node.role ? .semibold : .regular)
                .contentShape(Rectangle())
                .onTapGesture { read = read == node.role ? nil : node.role }
            } else {
                VStack(alignment: isFirst ? .trailing : .leading, spacing: 0) {
                    HStack(spacing: 3) {
                        if isLast { symbol(node.role) }
                        Text(verbatim: CashFlowWords.title(node.role, settings: settings))
                            .fontWeight(.semibold)
                            .foregroundStyle(Palette.ink)
                            .privacySensitiveInFeedback(CashFlowWords.isPersonal(node.role, settings: settings))
                    }
                    AmountText(node.amount, currency: currency)
                        .foregroundStyle(Palette.secondaryInk)
                }
                .lineLimit(1)
                .padding(.horizontal, isFirst || isLast ? 0 : 3)
                .background {
                    if !isFirst, !isLast {
                        RoundedRectangle(cornerRadius: 4, style: .continuous).fill(Palette.card.opacity(0.85))
                    }
                }
            }
        }
        .font(.app(.caption))
        .minimumScaleFactor(0.8)
        .frame(width: room, alignment: isFirst ? .trailing : .leading)
        .position(x: x, y: node.labelY)
    }

    @ViewBuilder
    private func symbol(_ role: CashFlowLayout.Role) -> some View {
        switch role {
        case .group(let group):
            Image(systemName: group.systemImage)
                .foregroundStyle(group.color)
        case .category(let id):
            Text(verbatim: settings.category(id).effectiveEmoji)
        case .otherCategories:
            Text(verbatim: "🏷️")
        case .notSorted:
            Text(verbatim: "❔")
        default:
            EmptyView()
        }
    }

    private func color(of role: CashFlowLayout.Role) -> Color {
        switch role {
        case .moneyIn, .income, .otherIncome, .cameIn: TodayMovedLine.Kind.cameIn.color
        case .pension: TodayMovedLine.Kind.pension.color
        case .saved: TodayMovedLine.Kind.saved.color
        case .spent: TodayMovedLine.Kind.spent.color
        case .tax: TodayMovedLine.Kind.tax.color
        case .group(let group): group.color
        case .category(let id): CategoryTint(settings.category(id)).accent
        case .otherCategories: CategoryTint(.grey).accent
        case .notSorted: Palette.mutedInk
        }
    }
}
