import Model
import SwiftUI
import Tracker

/// A bar of *In and out* (UI.md, "In and out"): how much of what came in
/// after tax was saved in a month or a year.
struct InAndOutBar: Identifiable, Equatable {
    /// Its first day.
    var id: CalendarDate
    /// "J", or "2026".
    var label: String
    /// `nil` when nothing was recorded in it, or it's still to come.
    var period: MoneyInOutPeriod?
    var isToCome = false

    /// How much of the bar is what was saved, from 0 to 1: none when more
    /// was spent than came in.
    var saved: Double { min(max(period?.rate?.doubleValue ?? 0, 0), 1) }

    /// The twelve months of `year`, from `money`'s months.
    static func months(_ money: PlanMoneyInOut, year: Int, locale: Locale = .current) -> [InAndOutBar] {
        (1...12).compactMap { month in
            guard let first = CalendarDate(year: year, month: month, day: 1) else { return nil }
            let period = money.counted.first { $0.from.yearMonth == first.yearMonth }
            return InAndOutBar(id: first, label: PlanYearCardView.initial(month, locale: locale), period: period,
                               isToCome: period == nil && first > money.end)
        }
    }

    /// Each year with money in and out recorded, oldest first.
    static func years(_ money: PlanMoneyInOut) -> [InAndOutBar] {
        money.counted.map { InAndOutBar(id: $0.from, label: String($0.from.year), period: $0) }
    }
}

/// *In and out* on So far (UI.md, "In and out"): the shown year's months,
/// or every year, each a bar of what came in after tax, split into what was
/// saved and what was spent, with the savings rate over it, against the
/// plan's own rate. The pointer, or a finger held on it, reads one's
/// amounts; a tap on a year shows it at the top.
struct InAndOutCard: View {
    /// The shown year's months.
    let months: PlanMoneyInOut
    /// Every year.
    let years: PlanMoneyInOut
    let year: Int
    var planRate: Decimal?
    /// The years the page can show.
    let shownYears: Set<Int>
    let select: (Int) -> Void

    @Environment(\.locale) private var locale
    @State private var grain = PeriodGrain.months

    var body: some View {
        let hasYears = years.counted.count > 1
        let grain = hasYears ? self.grain : .months
        let money = grain == .months ? months : years
        VStack(alignment: .leading, spacing: Metrics.m) {
            HStack(spacing: Metrics.s) {
                Text("In and out")
                    .font(.app(.headline))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Metrics.s)
                if hasYears {
                    Picker("Show", selection: $grain) {
                        Text("Months").tag(PeriodGrain.months)
                        Text("Years").tag(PeriodGrain.years)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                }
            }
            if money.counted.isEmpty {
                note("No money in and out was recorded in \(String(year)).")
            } else {
                ChartLegendRow(items: legend)
                InAndOutChart(money: money,
                              bars: grain == .months ? InAndOutBar.months(money, year: year, locale: locale)
                                  : InAndOutBar.years(money),
                              planRate: planRate, shownYears: grain == .years ? shownYears : [], select: select)
                if grain == .months, let start = money.whereItStarts(locale: locale) {
                    note(start)
                }
            }
        }
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
    }

    private var legend: [ChartLegendItem] {
        var items = [ChartLegendItem(name: "Saved", swatch: .bar(ChartColor.accent)),
                     ChartLegendItem(name: "Spent", swatch: .fadedBar(PlanMoneyInOutColor.spent,
                                                                      opacity: PlanMoneyInOutColor.lighter))]
        if let planRate, planRate > 0 {
            items.append(ChartLegendItem(name: "Your plan's \(AmountFormat.percent(planRate, digits: 0, locale: locale))",
                                         swatch: .line(.neutral, dashed: true)))
        }
        return items
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.app(.footnote))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .privacySensitiveInFeedback()
    }
}

/// The colors of money in and out in charts.
enum PlanMoneyInOutColor {
    static let spent = ChartColor.series(1)
    /// How much of its color a bar's lighter part keeps.
    static let lighter = 0.5
}

/// ``InAndOutCard``'s bars.
private struct InAndOutChart: View {
    let money: PlanMoneyInOut
    let bars: [InAndOutBar]
    var planRate: Decimal?
    /// The years a tap shows; empty for months.
    let shownYears: Set<Int>
    let select: (Int) -> Void

    @Environment(\.locale) private var locale
    @State private var pointer: PlanGraphPointer?
    @State private var width: CGFloat = 0

    private static let height: CGFloat = 160
    private static let gap: CGFloat = 6
    /// The widest a bar gets.
    private static let widest: CGFloat = 72

    var body: some View {
        VStack(spacing: Metrics.xs) {
            row { bar in
                Text(verbatim: rate(bar))
                    .font(.app(.caption2).weight(.semibold))
                    .foregroundStyle((bar.period?.rate ?? 0) < 0 ? Palette.orangeStroke : Palette.ink)
                    .minimumScaleFactor(0.5)
            }
            row { shape($0) }
                .frame(height: Self.height)
                .overlay(alignment: .bottom) { planLine }
            row { bar in
                Text(verbatim: bar.label)
                    .font(.app(.caption2))
                    .foregroundStyle(Palette.secondaryInk)
                    .minimumScaleFactor(0.6)
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .frame(maxWidth: CGFloat(bars.count) * (Self.widest + Self.gap))
        .measuringWidth($width)
        .contentShape(Rectangle())
        .planGraphPointer($pointer, index: 0)
        .onTapGesture { location in
            if let year = bar(at: location.x)?.id.year, shownYears.contains(year) { select(year) }
        }
        .overlay(alignment: .topLeading) { callout }
        .frame(maxWidth: .infinity, alignment: .leading)
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("In and out")
        .accessibilityChartDescriptor(summary)
        .accessibilityActions {
            ForEach(shownYears.sorted(by: >), id: \.self) { year in
                Button("Show \(String(year))") { select(year) }
            }
        }
    }

    /// A place for each bar, as wide as every other.
    private func row(@ViewBuilder _ content: @escaping (InAndOutBar) -> some View) -> some View {
        HStack(spacing: Self.gap) {
            ForEach(bars) { bar in
                content(bar)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    /// "54%", "–" without a rate, nothing for a month without money in and
    /// out.
    private func rate(_ bar: InAndOutBar) -> String {
        guard let period = bar.period else { return " " }
        return period.rate.map { AmountFormat.percent($0, digits: 0, locale: locale) } ?? "–"
    }

    @ViewBuilder
    private func shape(_ bar: InAndOutBar) -> some View {
        let shape = RoundedRectangle(cornerRadius: 3, style: .continuous)
        if let period = bar.period, period.rate != nil {
            let saved = bar.saved
            VStack(spacing: saved > 0 && saved < 1 ? 2 : 0) {
                if saved < 1 {
                    shape.fill(ChartStyle.color(for: PlanMoneyInOutColor.spent).opacity(PlanMoneyInOutColor.lighter))
                }
                if saved > 0 {
                    shape.fill(Palette.accent)
                        .frame(height: max(3, CGFloat(saved) * Self.height))
                }
            }
            .opacity(money.isSoFar(period) ? 0.6 : 1)
        } else if bar.isToCome {
            shape.strokeBorder(Palette.border, style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
        } else {
            shape.fill(Palette.page)
        }
    }

    /// The plan's own rate, across the bars.
    @ViewBuilder
    private var planLine: some View {
        if let share = planRate?.doubleValue, share > 0, share < 1 {
            Line()
                .stroke(Palette.ink.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .frame(height: 1)
                .offset(y: -CGFloat(share) * Self.height)
        }
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            var path = Path()
            path.move(to: CGPoint(x: rect.minX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            return path
        }
    }

    // MARK: At the pointer

    private func bar(at x: CGFloat) -> InAndOutBar? {
        guard width > 0, !bars.isEmpty else { return nil }
        return bars[min(max(Int(x / width * CGFloat(bars.count)), 0), bars.count - 1)]
    }

    @ViewBuilder
    private var callout: some View {
        if let pointer, let period = bar(at: pointer.x)?.period {
            InAndOutCallout(money: money, period: period, maxWidth: PlanGraphCallout.width(in: width))
                .offset(x: PlanGraphCallout.leading(at: pointer.x, in: width), y: 24)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }

    private var summary: ChartSummary {
        let locale = self.locale
        let points = bars.compactMap { bar in
            bar.period?.rate.map { rate in
                (bar.period.map { AmountFormat.mediumDate($0.through, locale: locale) } ?? bar.label,
                 rate.doubleValue * 100)
            }
        }
        let words = [money.belowZeroWords(locale: locale), money.withoutRateWords(locale: locale)].compactMap { $0 }
        return ChartSummary(title: "In and out",
                            summary: (["How much of what came in after tax was saved."] + words).joined(separator: " "),
                            xTitle: "Date", yTitle: "Saved",
                            series: [ChartSummary.Series(name: "Savings rate", points: points)],
                            describeValue: { AmountFormat.percent($0 / 100, digits: 0, locale: locale) })
    }
}

/// What a bar of *In and out* reads: its last day, with "so far" or what it
/// covers, then "Came in 5.240 €", "Pension 520 €", "Tax −4.310 €", "Spent
/// −3.000 €" and "One-offs 20.000 €", those there are, what they add up to,
/// "You saved −1.550 €", and the savings rate, or why there's none.
private struct InAndOutCallout: View {
    let money: PlanMoneyInOut
    let period: MoneyInOutPeriod
    let maxWidth: CGFloat

    @Environment(\.locale) private var locale

    var body: some View {
        ChartCallout(maxWidth: maxWidth) {
            ChartCalloutDate(period.through.dateValue, detail: money.calloutDetail(period, locale: locale))
            if let pay = period.pay {
                row("Came in", pay.moneyIn)
                if pay.pension != 0 { row("Pension", pay.pension) }
                if pay.tax != 0 { row("Tax", -pay.tax) }
                row("Spent", -pay.spent)
                if pay.oneOffs != 0 { row("One-offs", pay.oneOffs) }
                Divider()
                row("You saved", pay.saved)
            }
            Group {
                if let rate = period.rate {
                    HStack(spacing: 4) {
                        Text("Savings rate")
                            .foregroundStyle(Palette.secondaryInk)
                        Spacer(minLength: 4)
                        Text(verbatim: AmountFormat.percent(rate, digits: 0, locale: locale))
                            .monospacedDigit()
                    }
                } else if let why = period.noRate {
                    Text(verbatim: why.words)
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .font(.app(.caption2))
        }
    }

    private func row(_ title: String, _ amount: Decimal) -> some View {
        ChartCalloutRow(title, amount: amount.doubleValue, currency: money.currency)
    }
}
