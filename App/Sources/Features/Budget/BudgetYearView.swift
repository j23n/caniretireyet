import Model
import SwiftUI
import Tracker

/// A year on ``BudgetScreen``: what came in, went out and was kept, each
/// group's months as a row of cells, what was kept each month, and the
/// years against each other.
struct BudgetYearView: View {
    let year: BudgetYear
    /// Every year with something to show, oldest first.
    let years: [BudgetYear]
    let plan: PlanDocument?

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        BudgetTiles(cameIn: year.cameIn, wentOut: year.wentOut, kept: year.kept)
        let rows = year.rows.filter { row in row.amounts.contains { $0 > 0 } }
        if !rows.isEmpty {
            BudgetHeatGrid(months: year.months.map(\.month), rows: rows, category: category) { group in
                navigation.budgetPath.append(PlanPage.group(group, month: year.months.last?.month))
            }
            .calmCard()
        }
        if let note = BudgetScreenWords.note(year, locale: locale) {
            BudgetNotes(notes: [note])
        }
        if !year.isEmpty {
            section("Kept each month", detail: BudgetScreenWords.share(year, locale: locale)) {
                KeptMonthsChart(months: year.months) { month in
                    navigation.budgetPlace.month = month
                    navigation.budgetPlace.part = .month
                }
            }
        }
        if years.count > 1 {
            section("Year by year", detail: nil) {
                VStack(spacing: Metrics.xs) {
                    let most = years.map { max($0.cameIn, $0.wentOut) }.max() ?? 0
                    ForEach(years.reversed(), id: \.year) { other in
                        BudgetYearRow(year: other, most: most, isShown: other.year == year.year) {
                            navigation.budgetPlace.year = other.year
                        }
                    }
                }
            }
        }
        CalmRow("The savings rate", emoji: "🌱", detail: "And the year against your plan") {
            navigation.showSoFarOverBudget(year: year.year)
        }
        .calmCard()
    }

    private func category(_ id: CategoryID) -> SpendingCategory {
        plan.map { library.settings.category(id, in: $0.spending) } ?? library.settings.category(id)
    }

    private func section(_ title: LocalizedStringKey, detail: String?, @ViewBuilder content: () -> some View)
        -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            let heading = Text(title)
                .font(.app(.title2).bold())
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                LineOrStack(heading, Text(verbatim: detail)
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback(), spread: true)
            } else {
                heading
            }
            content().calmCard()
        }
    }
}

/// A row of cells for each group, one for each month: the more was spent,
/// the stronger its color, against the group's largest month.
private struct BudgetHeatGrid: View {
    let months: [YearMonth]
    let rows: [BudgetYear.Row]
    let category: (CategoryID) -> SpendingCategory
    let open: (CategoryID) -> Void

    @Environment(\.pageLayout) private var layout
    @Environment(\.baseCurrency) private var baseCurrency
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.locale) private var locale

    private static let cell: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Color.clear.frame(width: labelWidth, height: 1)
                ForEach(months, id: \.self) { month in
                    Text(verbatim: BudgetScreenWords.letter(month, locale: locale))
                        .font(.app(.caption))
                        .foregroundStyle(Palette.secondaryInk)
                        .frame(maxWidth: Self.widest)
                }
            }
            .accessibilityHidden(true)
            ForEach(rows) { row in
                self.row(row)
            }
        }
        // Twelve months have to fit beside the emoji.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .privacySensitiveInFeedback()
    }

    /// The widest a cell gets, so a year with few months isn't a few slabs.
    private static let widest: CGFloat = 56

    private var labelWidth: CGFloat { layout.isWide ? 170 : 30 }

    private func row(_ row: BudgetYear.Row) -> some View {
        let category = category(row.group)
        let tint = BlockTint(category)
        let total = AmountFormat.amount(row.total, currency: baseCurrency, locale: locale)
        return Button {
            open(row.group)
        } label: {
            HStack(spacing: 4) {
                HStack(spacing: Metrics.s) {
                    Text(verbatim: category.effectiveEmoji)
                    if layout.isWide {
                        Text(verbatim: category.name)
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                    }
                }
                .font(.app(.callout))
                .frame(width: labelWidth, alignment: .leading)
                let shares = row.shares
                ForEach(months.indices, id: \.self) { index in
                    let share = shares[index]
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(share > 0 ? tint.solid.opacity(max(0.16, share)) : Palette.gridline.opacity(0.5))
                        .frame(maxWidth: Self.widest)
                        .frame(height: Self.cell)
                }
            }
            .padding(.vertical, 1)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: category.name))
        .accessibilityValue(Text(verbatim: redactionReasons.hidesAmounts ? AmountSentence.hiddenAmount : total))
    }
}

/// What was kept each month as bars from zero, up in the accent and down in
/// orange. Tapping one opens its month.
private struct KeptMonthsChart: View {
    let months: [BudgetMonth]
    let open: (YearMonth) -> Void

    @Environment(\.baseCurrency) private var baseCurrency
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.locale) private var locale

    var body: some View {
        let kept = months.map(\.kept.doubleValue)
        let (top, bottom) = (max(0, kept.max() ?? 0), min(0, kept.min() ?? 0))
        HStack(spacing: 6) {
            ForEach(months, id: \.month) { month in
                Button {
                    open(month.month)
                } label: {
                    VStack(spacing: Metrics.s) {
                        KeptBar(kept: month.kept.doubleValue, top: top, bottom: bottom)
                            .frame(height: 140)
                        Text(verbatim: BudgetScreenWords.letter(month.month, locale: locale))
                            .font(.app(.caption))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                    .frame(maxWidth: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: GoingWords.month(month.month, locale: locale)))
                .accessibilityValue(Text(verbatim: spoken(month)))
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .privacySensitiveInFeedback()
    }

    private func spoken(_ month: BudgetMonth) -> String {
        let amount = redactionReasons.hidesAmounts ? AmountSentence.hiddenAmount
            : AmountFormat.amount(abs(month.kept), currency: baseCurrency, locale: locale)
        return "\(BudgetScreenWords.keptLabel(month.kept)), \(amount)"
    }
}

/// One month's bar, between the chart's highest and lowest amounts.
private struct KeptBar: View {
    let kept: Double
    let top: Double
    let bottom: Double

    var body: some View {
        GeometryReader { proxy in
            let scale: CGFloat = top > bottom ? proxy.size.height / CGFloat(top - bottom) : 0
            // A month that kept nothing still shows as a line.
            let height: CGFloat = max(3, CGFloat(abs(kept)) * scale)
            let zero: CGFloat = CGFloat(top) * scale
            RoundedRectangle(cornerRadius: min(7, height / 2), style: .continuous)
                .fill(kept < 0 ? BlockTint(.orange).solid : Calm.accent)
                .frame(width: proxy.size.width, height: height)
                .offset(y: kept < 0 ? zero : max(0, zero - height))
        }
    }
}

/// A year among the others: what came in as a bar, the part that was kept
/// in the accent, and its share. When more went out, the part beyond what
/// came in is orange.
private struct BudgetYearRow: View {
    let year: BudgetYear
    /// The largest amount of all the years, the whole width.
    let most: Decimal
    let isShown: Bool
    let open: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        Button(action: open) {
            HStack(spacing: Metrics.m) {
                Text(verbatim: String(year.year))
                    .fontWeight(isShown ? .bold : .regular)
                    .monospacedDigit()
                bar.frame(height: 18)
                AmountText(year.kept)
                    .fontWeight(.semibold)
                Text(verbatim: year.keptShare.map { AmountFormat.percent($0, digits: 0, locale: locale) } ?? "–")
                    .foregroundStyle(Palette.secondaryInk)
                    .monospacedDigit()
                    .frame(minWidth: 44, alignment: .trailing)
            }
            .font(.app(.callout))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .frame(minHeight: Calm.touchTarget)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows the year")
        .accessibilityAddTraits(isShown ? .isSelected : [])
    }

    private var bar: some View {
        GeometryReader { proxy in
            // Room for the gap between the two parts.
            let whole: CGFloat = most > 0 ? max(0, proxy.size.width - 2) / CGFloat(most.doubleValue) : 0
            let cameIn = CGFloat(max(0, year.cameIn.doubleValue)), wentOut = CGFloat(max(0, year.wentOut.doubleValue))
            HStack(spacing: 2) {
                UnevenRoundedRectangle(topLeadingRadius: 5, bottomLeadingRadius: 5)
                    .fill(BlockTint.neutral.surface)
                    .frame(width: min(cameIn, wentOut) * whole)
                UnevenRoundedRectangle(bottomTrailingRadius: 5, topTrailingRadius: 5)
                    .fill(cameIn < wentOut ? BlockTint(.orange).solid : Calm.accent)
                    .frame(width: abs(cameIn - wentOut) * whole)
            }
            .frame(maxHeight: .infinity)
        }
        .accessibilityHidden(true)
    }
}
