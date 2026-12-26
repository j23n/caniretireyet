import Charts
import Model
import SwiftUI
import Tracker

/// An account's value over time in its own currency (UI.md, "Account
/// detail"), over what was put in, so the part between them is what it grew
/// by. The line is in ink, like all actual history.
///
/// - A value that couldn't be worked out (a price missing, or a rate for a
///   position priced in another currency) is a gap, never drawn as zero;
///   the note under the chart says what's missing.
/// - What was put in is a dashed line in the accent with its words on it
///   (``AccountChartData/Comparison``). Without one, the value is filled
///   down to zero.
/// - The value axis includes zero, with round ticks that read apart
///   (``AmountScale``), unless both lines start at the same value: then what
///   sets them apart is what the chart is for. While amounts are hidden it
///   reads in multiples of the latest value (`1×`, `2×`).
/// - Time ticks fit the chart's width (``TimeTicks``).
/// - Drag across it to read a day: the value, what was paid, and what was
///   put in since the point before. The callout stays inside the chart.
struct AccountHistoryChart: View {
    let data: AccountChartData
    /// What was put in and taken out.
    var savedTicks: [AccountSavedTick]
    /// The currency of the points and the saved amounts: the account's.
    var currency: CurrencyCode
    var height: CGFloat = 170

    @State private var selectedDate: Date?
    @State private var width: CGFloat = ChartStyle.defaultWidth
    @Environment(\.redactionReasons) private var redactionReasons

    /// Whether amounts are hidden: the axis is relative, and VoiceOver doesn't read them.
    private var hidesAmounts: Bool { redactionReasons.hidesAmounts }
    private var points: [ChartPoint] { data.points }

    var body: some View {
        if points.count < 2 {
            ChartPlaceholder(text: "The history appears after the account's second value.", height: height)
        } else {
            chart
                .frame(height: height)
                .measuringWidth($width)
                .privacySensitiveInFeedback()
                .accessibilityChartDescriptor(summary)
        }
    }

    private var scale: AmountScale {
        AmountScale(values: points.filter(\.isComplete).map(\.value) + data.basis.map(\.value),
                    includesZero: data.comparison?.startsAtTheValue != true)
    }

    /// The whole span, gaps included.
    private var dateRange: ClosedRange<Date> {
        let first = points.first?.date ?? Date()
        return first...max(first, data.end)
    }

    private var chart: some View {
        let scale = self.scale
        return Chart {
            history(over: max(0, scale.domain.lowerBound))
            whatWasPutIn
            if let selected = selectedPoint {
                selection(selected)
            } else if let last = points.last(where: \.isComplete) {
                PointMark(x: .value("Date", last.date), y: .value("Value", last.value))
                    .foregroundStyle(Palette.accent)
                    .symbolSize(50)
                    .spokenValueHidden(hidesAmounts)
            }
        }
        .chartXScale(domain: dateRange)
        .chartYScale(domain: scale.domain)
        .chartXSelection(value: $selectedDate)
        .chartYAxis {
            amountAxis(hidesAmounts: hidesAmounts, scale: scale,
                       relativeTo: points.last(where: \.isComplete)?.value)
        }
        .chartXAxis {
            dateAxis(TimeTicks(domain: dateRange, plotWidth: ChartText.plotWidth(chartWidth: Double(width))))
        }
    }

    /// The value, and its fill down to what was put in, else to `floor`.
    @ChartContentBuilder
    private func history(over floor: Double) -> some ChartContent {
        ForEach(points.completeRuns) { run in
            ForEach(run.points) { point in
                AreaMark(x: .value("Date", point.date),
                         yStart: .value("Put in", data.basis(on: point.date) ?? floor),
                         yEnd: .value("Value", point.value),
                         series: .value("Series", "Fill \(run.id)"))
                    .foregroundStyle(Palette.accent.opacity(0.13))
                    .spokenValueHidden(hidesAmounts)
                LineMark(x: .value("Date", point.date), y: .value("Value", point.value),
                         series: .value("Series", "Value \(run.id)"))
                    .foregroundStyle(Palette.ink)
                    .lineStyle(StrokeStyle(lineWidth: Metrics.lineWidth, lineCap: .round, lineJoin: .round))
                    .spokenValueHidden(hidesAmounts)
            }
        }
        ForEach(data.marksPoints ? points.filter(\.isComplete) : points.isolatedPoints) { point in
            PointMark(x: .value("Date", point.date), y: .value("Value", point.value))
                .foregroundStyle(Palette.ink)
                .symbolSize(20)
                .spokenValueHidden(hidesAmounts)
        }
    }

    /// The dashed line under the value, with its words at its end.
    @ChartContentBuilder
    private var whatWasPutIn: some ChartContent {
        ForEach(data.basis) { point in
            LineMark(x: .value("Date", point.date), y: .value("Put in", point.value),
                     series: .value("Series", "Put in"))
                .foregroundStyle(Palette.accent)
                .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .spokenValueHidden(hidesAmounts)
        }
        if let comparison = data.comparison, let last = data.basis.last, selectedDate == nil {
            PointMark(x: .value("Date", last.date), y: .value("Put in", last.value))
                .symbolSize(0)
                .annotation(position: isUnderWhatWasPutIn ? .topLeading : .bottomLeading, spacing: 2,
                            overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                    Text(verbatim: comparison.words)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.accentDeep)
                }
                .accessibilityHidden(true)
        }
    }

    /// The day that's read. Its callout stays inside the chart, never over
    /// the header above it.
    @ChartContentBuilder
    private func selection(_ selected: ChartPoint) -> some ChartContent {
        RuleMark(x: .value("Date", selected.date))
            .foregroundStyle(Palette.axis)
            .lineStyle(StrokeStyle(lineWidth: 1))
            .annotation(position: .top, spacing: 4,
                        overflowResolution: .init(x: .fit(to: .chart), y: .fit(to: .chart))) {
                callout(for: selected)
            }
        if selected.isComplete {
            PointMark(x: .value("Date", selected.date), y: .value("Value", selected.value))
                .foregroundStyle(Palette.ink)
                .symbolSize(60)
                .spokenValueHidden(hidesAmounts)
        }
    }

    /// Whether it's worth less than what was put in at the end, so the
    /// words go over their line and not on the value's.
    private var isUnderWhatWasPutIn: Bool {
        guard let last = data.basis.last, let value = points.last(where: \.isComplete)?.value else { return false }
        return value < last.value
    }

    private var selectedPoint: ChartPoint? {
        guard let selectedDate else { return nil }
        return points.nearest(to: selectedDate)
    }

    /// What was put in after the point before `point`, up to `point`.
    private func saved(upTo point: ChartPoint) -> Decimal? {
        guard let before = points.last(where: { $0.date < point.date })?.date else { return nil }
        let amounts = savedTicks.filter { $0.date.dateValue > before && $0.date.dateValue <= point.date }.map(\.amount)
        return amounts.isEmpty ? nil : amounts.reduce(0, +)
    }

    private func callout(for point: ChartPoint) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(point.date, format: .dateTime.day().month(.abbreviated).year())
                .font(.app(.caption2))
                .foregroundStyle(Palette.secondaryInk)
            if point.isComplete {
                AmountText(Decimal(wholeNumber: point.value), currency: currency)
                    .font(.app(.caption).weight(.semibold))
            } else {
                Text("Can't be valued: see below")
                    .font(.app(.caption).weight(.semibold))
                    .foregroundStyle(Palette.secondaryInk)
            }
            if let comparison = data.comparison, let basis = data.basis(on: point.date) {
                HStack(spacing: 4) {
                    Text(verbatim: comparison.words)
                        .foregroundStyle(Palette.secondaryInk)
                    AmountText(Decimal(wholeNumber: basis), currency: currency)
                }
                .font(.app(.caption2))
            }
            if let saved = self.saved(upTo: point) {
                HStack(spacing: 4) {
                    Text(saved < 0 ? "Taken out" : "Put in")
                        .foregroundStyle(Palette.secondaryInk)
                    AmountText(abs(saved), currency: currency)
                }
                .font(.app(.caption2))
            }
        }
        .padding(Metrics.s)
        .frame(maxWidth: 200, alignment: .leading)
        .calloutBackground()
    }

    private var summary: ChartSummary {
        let complete = points.filter(\.isComplete)
        let described = complete.map { (AmountFormat.mediumDate(CalendarDate($0.date, in: .current)), $0.value) }
        var text = "Value over \(points.count) dates"
        if let first = complete.first, let last = complete.last, !hidesAmounts {
            text += ", from \(AmountFormat.amount(Decimal(wholeNumber: first.value), currency: currency)) "
                + "to \(AmountFormat.amount(Decimal(wholeNumber: last.value), currency: currency))"
        }
        text += "."
        let missing = points.count - complete.count
        if missing > 0 {
            text += " \(missing == 1 ? "1 date" : "\(missing) dates") can't be valued and \(missing == 1 ? "is" : "are") left out."
        }
        if let comparison = data.comparison, let last = data.basis.last, !hidesAmounts {
            let amount = AmountFormat.amount(Decimal(wholeNumber: last.value), currency: currency)
            text += " \(comparison.words.capitalizedFirst): \(amount)."
        }
        return ChartSummary(
            title: "Account value", summary: text, xTitle: "Date", yTitle: "Value",
            series: [ChartSummary.Series(name: "Value", points: described)]
                + (data.comparison.map { comparison in
                    [ChartSummary.Series(name: comparison.words.capitalizedFirst, points: data.basis.map {
                        (AmountFormat.mediumDate(CalendarDate($0.date, in: .current)), $0.value)
                    })]
                } ?? []),
            describeValue: ChartStyle.spokenAmount(currency: currency, hidden: hidesAmounts))
    }
}

/// An account's chart over all of its history, in a card.
private struct AccountHistoryPreview: View {
    let title: String
    let id: AccountID
    var library = PreviewLibrary.library
    var today = PreviewLibrary.latestCheckIn
    var change: (inout AccountChartData) -> Void = { _ in }

    var body: some View {
        let valuator = Tracker.Valuator(library: library)
        if let account = library.accounts[id] {
            let detail = AccountDetailData(account: account, library: library, valuator: valuator, today: today,
                                           stalenessThreshold: 45)
            Card(title) {
                AccountHistoryChart(data: chart(detail, valuator), savedTicks: detail.savedTicks,
                                    currency: detail.currency)
            }
        }
    }

    private func chart(_ detail: AccountDetailData, _ valuator: Tracker.Valuator) -> AccountChartData {
        var data = AccountChartData(detail, valuator: valuator, range: .all)
        change(&data)
        return data
    }
}

#Preview("Account history") {
    ScrollView {
        VStack(spacing: Metrics.l) {
            AccountHistoryPreview(title: "What was paid", id: "directa")
            AccountHistoryPreview(title: "Without interest", id: "conto-deposito")
            AccountHistoryPreview(title: "Without markets", id: "fondo-pensione")
            AccountHistoryPreview(title: "A home", id: "casa")
        }
        .padding()
    }
    .background(Palette.page)
}

#Preview("Dollar account, gaps and zero") {
    // Made-up: the same values with a missing stretch, and an account that's always been empty.
    ScrollView {
        VStack(spacing: Metrics.l) {
            AccountHistoryPreview(title: "US brokerage (US$)", id: PreviewLibrary.foreignAccount,
                                  library: PreviewLibrary.withForeignAccount)
            AccountHistoryPreview(title: "A stretch that can't be valued", id: "directa") { data in
                for index in data.points.indices where (10..<20).contains(index) { data.points[index].isComplete = false }
            }
            AccountHistoryPreview(title: "Always zero", id: "directa") { data in
                data.points = data.points.map { ChartPoint(date: $0.date, value: 0) }
                data.basis = []
                data.comparison = nil
            }
        }
        .padding()
    }
    .background(Palette.page)
}
