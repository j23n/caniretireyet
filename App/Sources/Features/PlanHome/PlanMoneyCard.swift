import Charts
import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// Your money until the plan's end, in the middle one of the futures, with
/// the day you stop on it and what you'd have then.
struct PlanMoneyCard: View {
    let results: PlanResults

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        let stop = stop
        VStack(alignment: .leading, spacing: Metrics.m) {
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    title
                    Spacer(minLength: Metrics.m)
                    whenYouStop(stop)
                }
                VStack(alignment: .leading, spacing: 2) {
                    title
                    whenYouStop(stop)
                }
            }
            chart(stop)
        }
        .calmCard()
    }

    private var title: some View {
        Text("Your money")
            .font(.app(.headline))
            .foregroundStyle(Palette.ink)
    }

    @ViewBuilder
    private func whenYouStop(_ stop: FanPoint?) -> some View {
        if let stop {
            let amount = ShortAmount.text(Decimal(stop.p50), currency: results.currency, locale: locale)
            AmountSentenceText("\(amount: amount) when you stop")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .lineLimit(1)
        }
    }

    /// The point the day you stop is nearest to.
    private var stop: FanPoint? {
        guard let date = results.headline.earliestMonday?.dateValue else { return nil }
        return results.portfolio.min {
            abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
        }
    }

    private func chart(_ stop: FanPoint?) -> some View {
        let hides = redactionReasons.hidesAmounts
        return Chart {
            ForEach(results.portfolio) { point in
                AreaMark(x: .value("Date", point.date), y: .value("Your money", point.p50))
                    .foregroundStyle(Calm.quiet)
                    .interpolationMethod(.monotone)
                    .accessibilityHidden(true)
                LineMark(x: .value("Date", point.date), y: .value("Your money", point.p50))
                    .foregroundStyle(Calm.link)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                    .interpolationMethod(.monotone)
                    .spokenValueHidden(hides)
            }
            if let stop {
                RuleMark(x: .value("Date", stop.date))
                    .foregroundStyle(Calm.link)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    .accessibilityHidden(true)
                PointMark(x: .value("Date", stop.date), y: .value("Your money", stop.p50))
                    .symbol {
                        Circle()
                            .fill(Palette.card)
                            .stroke(Calm.link, lineWidth: 2.5)
                            .frame(width: 13, height: 13)
                    }
                    .accessibilityHidden(true)
            }
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: decades.map(\.date)) { value in
                AxisValueLabel(anchor: .top) {
                    if let date = value.as(Date.self), let decade = decades.first(where: { $0.date == date }) {
                        Text(verbatim: decade.date == decades.first?.date ? "age \(decade.age)" : "\(decade.age)")
                            .font(.app(.caption))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .frame(height: 150)
        .privacySensitiveInFeedback()
    }

    /// The birthdays at 40, 50 and so on in the plan's years.
    private var decades: [(age: Int, date: Date)] {
        guard let birthDate = library.settings.person?.birthDate, let first = results.portfolio.first?.date,
              let last = results.portfolio.last?.date else { return [] }
        return stride(from: 10, through: 120, by: 10).map { (age: $0, date: birthDate.adding(years: $0).dateValue) }
            .filter { $0.date >= first && $0.date <= last }
    }
}
