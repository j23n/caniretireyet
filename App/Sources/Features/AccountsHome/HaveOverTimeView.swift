import Charts
import Model
import SwiftUI
import Tracker

/// How what you have grew (``AccountsHomeScreen``): its parts over the last
/// ten years, how each changed in a year, and what changed
/// this year.
struct HaveOverTimeView: View {
    let have: WhatYouHave
    let today: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        let valuator = library.valuator
        let history = valuator.whatYouHad(through: today)
        if history.count > 1 {
            VStack(alignment: .leading, spacing: Metrics.l) {
                HaveChart(bands: HaveBands(history).bands)
                legend(yearAgo: yearAgo)
            }
            .calmCard()
        } else {
            Text("Once there are two months of values, this shows how they grew.")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .calmCard()
        }
        if let growth = valuator.growthThisYear(asOf: today) { self.growth(growth) }
    }

    /// What there was a year ago, once the records go back that far.
    private var yearAgo: WhatYouHave? {
        let date = today.adding(years: -1)
        guard let first = library.valuator.firstValuationDate(in: .netWorth), first <= date else { return nil }
        return library.valuator.whatYouHave(on: date)
    }

    private func legend(yearAgo: WhatYouHave?) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            // As the chart has them, from the top down.
            ForEach(HavePart.allCases.reversed().filter { have.parts[$0] ?? 0 != 0 }) { part in
                let amount = have.parts[part] ?? 0
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                        .fill(BlockTint(AccountsHomeWords.color(part)).solid)
                        .frame(width: 16, height: 16)
                        .accessibilityHidden(true)
                    Text(verbatim: AccountsHomeWords.name(part, homeHasMortgage: have.homeHasMortgage))
                        .foregroundStyle(Palette.ink)
                    Spacer(minLength: Metrics.s)
                    if let yearAgo {
                        AmountText(amount - (yearAgo.parts[part] ?? 0), signed: true)
                            .font(.app(.callout))
                            .foregroundStyle(Palette.secondaryInk)
                            .accessibilityHint("In a year")
                    }
                    AmountText(amount)
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.ink)
                }
                .font(.app(.body))
                .accessibilityElement(children: .combine)
            }
            let words = AccountsHomeWords(currency: library.baseCurrency, locale: locale)
            if let owed = words.owed(have.owed) {
                AmountSentenceText(owed)
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if yearAgo != nil {
                Text("The smaller amounts are the change in a year.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .accessibilityHidden(true)
            }
        }
    }

    // MARK: This year

    private func growth(_ growth: HaveGrowth) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            LineOrStack(Text("What changed this year")
                .font(.app(.title2).bold())
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader), AmountText(growth.total, signed: true)
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Palette.ink), spread: true)
            GrowthTiles(growth: growth)
        }
    }
}

/// What was saved, what markets did, what was paid off and the rest.
private struct GrowthTiles: View {
    let growth: HaveGrowth

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: Metrics.s) { tiles }
        } else {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 2), spacing: 6) { tiles }
        }
    }

    @ViewBuilder
    private var tiles: some View {
        tile(growth.saved < 0 ? "Drawn from savings" : "You saved", abs(growth.saved), .kept)
        tile(growth.markets < 0 ? "Markets took" : "Markets added", abs(growth.markets), BlockTint(.violet))
        if growth.loansPaid >= 0.5 { tile("Loans paid off", growth.loansPaid, BlockTint(.blue)) }
        if abs(growth.other) >= 0.5 {
            BudgetTile(title: "Everything else", amount: growth.other, surface: Palette.card, ink: Palette.ink,
                       label: Palette.secondaryInk)
        }
    }

    private func tile(_ title: AmountSentence, _ amount: Decimal, _ tint: BlockTint) -> some View {
        BudgetTile(title: title, amount: amount, surface: tint.surface, ink: tint.ink, label: tint.ink)
    }
}

/// The parts one on top of the other. The legend under it says the amounts.
private struct HaveChart: View {
    let bands: [HaveBands.Band]

    @Environment(\.locale) private var locale

    var body: some View {
        Chart {
            ForEach(bands) { band in
                let tint = BlockTint(AccountsHomeWords.color(band.part))
                ForEach(band.points, id: \.date) { point in
                    AreaMark(x: .value("Date", point.date.dateValue), yStart: .value("From", point.low),
                             yEnd: .value("To", point.high), series: .value("Part", band.part.rawValue))
                        .foregroundStyle(tint.surface)
                    LineMark(x: .value("Date", point.date.dateValue), y: .value("To", point.high),
                             series: .value("Part", band.part.rawValue))
                        .foregroundStyle(tint.solid)
                        .lineStyle(StrokeStyle(lineWidth: 1.5))
                }
            }
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                AxisValueLabel(format: labels)
            }
        }
        .chartLegend(.hidden)
        .frame(height: 220)
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }

    /// Years, or months in a short history.
    private var labels: Date.FormatStyle {
        let points = bands.first?.points ?? []
        let days = points.first.flatMap { first in points.last.map { first.date.days(to: $0.date) } } ?? 0
        return days > 1000 ? .dateTime.year().locale(locale)
            : .dateTime.month(.abbreviated).year(.twoDigits).locale(locale)
    }
}
