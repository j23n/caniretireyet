import Glance
import Model
import Planner
import SwiftUI
import Tracker

// The chosen year's check-ins (UI.md, "Month by month"), and the table of
// their figures.

/// A check-in of a year against the one before it (the year's start for
/// the first): your money then, what you saved and what markets did since.
struct PlanYearCheckIn: Identifiable {
    var date: CalendarDate
    var money: Decimal
    var saved: Decimal
    var markets: Decimal
    /// How the money changed since the check-in before.
    var change: Decimal
    var id: CalendarDate { date }

    /// The check-ins in `year` the check-in list shows, as its line is
    /// drawn at (`Valuator.moneyCheckInDates`), oldest first.
    static func rows(of year: PlanProgressYear, valuator: Valuator) -> [PlanYearCheckIn] {
        let dates = valuator.moneyCheckInDates(in: .planAssets, through: year.to).filter { $0 > year.from }
        var rows: [PlanYearCheckIn] = []
        var previous = year.from
        for date in dates {
            let change = valuator.change(from: previous, to: date, in: .planAssets).total
            rows.append(PlanYearCheckIn(date: date, money: change.end, saved: change.saved, markets: change.market,
                                        change: change.change))
            previous = date
        }
        return rows
    }
}

/// The year's check-ins as a table, in the sheet *All figures* opens,
/// newest first: the month, the money in the plan, what you saved and what
/// markets did since the check-in before, the earliest age it recorded,
/// and how that moved ("1 sooner", "same").
struct PlanYearCheckIns: View {
    let card: PlanProgressTimeline.Card
    let history: PlanAnswerHistory

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    private struct Row: Identifiable {
        var date: CalendarDate
        var money: Decimal
        var saved: Decimal
        var markets: Decimal
        var age: Int?
        var moved: Int?
        var id: CalendarDate { date }
    }

    /// Each check-in of the year against the one before (the year's start for the first), newest first.
    private var rows: [Row] {
        let year = card.year
        var rows: [Row] = []
        var previousAge = year.answerFrom?.earliestAge
        for checkIn in PlanYearCheckIn.rows(of: year, valuator: library.valuator) {
            let age = history.points.first { $0.date == checkIn.date }?.earliestAge
            var moved: Int?
            if let age, let previousAge { moved = age - previousAge }
            rows.append(Row(date: checkIn.date, money: checkIn.money, saved: checkIn.saved,
                            markets: checkIn.markets, age: age, moved: moved))
            if let age { previousAge = age }
        }
        return rows.reversed()
    }

    var body: some View {
        let rows = self.rows
        VStack(alignment: .leading, spacing: Metrics.s) {
            Text("Check-ins")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if rows.isEmpty {
                Text("No check-ins this year: what you held is valued at its prices.")
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                // No modifiers on the rows themselves: they'd turn each into one cell.
                Grid(alignment: .leading, horizontalSpacing: Metrics.l, verticalSpacing: 7) {
                    GridRow {
                        header("Month")
                        header("Money").gridColumnAlignment(.trailing)
                        header("You saved").gridColumnAlignment(.trailing)
                        header("Markets").gridColumnAlignment(.trailing)
                        header("Age").gridColumnAlignment(.trailing)
                        header("Moved").gridColumnAlignment(.trailing)
                    }
                    ForEach(rows) { row in
                        Divider()
                        GridRow {
                            Text(AmountFormat.monthName(row.date, locale: locale))
                                .foregroundStyle(Palette.ink)
                                .privacySensitiveInFeedback()
                            AmountText(row.money, currency: card.currency)
                            AmountText(row.saved, currency: card.currency)
                            AmountText(row.markets, currency: card.currency, signed: true)
                                .foregroundStyle(row.markets < 0 ? Palette.orangeStroke : Palette.ink)
                            Text(row.age.map { "\($0)" } ?? "–")
                                .monospacedDigit()
                                .privacySensitiveInFeedback()
                            Text(Self.moved(row.moved))
                                .foregroundStyle(Self.movedColor(row.moved))
                                .privacySensitiveInFeedback()
                        }
                    }
                }
                .lineLimit(1)
            }
        }
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    /// A column's header: small and grey.
    private func header(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.app(.subheadline))
            .foregroundStyle(Palette.mutedInk)
    }

    /// "1 y sooner", "2 y later", "same"; empty without ages to compare.
    static func moved(_ change: Int?) -> String {
        guard let change else { return "" }
        guard change != 0 else { return "same" }
        return "\(abs(change)) y \(change < 0 ? "sooner" : "later")"
    }

    private static func movedColor(_ change: Int?) -> Color {
        guard let change, change != 0 else { return Palette.mutedInk }
        return change < 0 ? Palette.accent : Palette.orangeStroke
    }
}

