import Foundation
import Model

/// Something a plan pays for once, later, and what it comes to a month
/// until then (UI.md, "Changing the budget").
public struct ExpenseAhead: Hashable, Sendable, Identifiable {
    /// Its place among the plan's events.
    public var index: Int
    public var event: PlanEvent
    /// About when it's paid.
    public var date: CalendarDate
    /// Its amount divided by the months from today to its own, to the cent.
    public var perMonth: Decimal

    public var id: Int { index }
    /// What it costs, above zero.
    public var amount: Decimal { -event.amount }
}

extension PlanDocument {
    /// What the plan pays for once after `today` and before its end, the
    /// soonest first.
    public func expensesAhead(in library: Library, birthDate: CalendarDate, today: CalendarDate) -> [ExpenseAhead] {
        let start = startDate(in: library, today: today), end = birthDate.adding(years: effectiveEndAge)
        return events.enumerated().compactMap { index, event -> ExpenseAhead? in
            let date = event.day(start: start, birthDate: birthDate)
            guard event.amount < 0, date > today, date < end else { return nil }
            let months = (date.year - today.year) * 12 + date.month - today.month
            return ExpenseAhead(index: index, event: event, date: date,
                                perMonth: (-event.amount / Decimal(max(1, months))).rounded(scale: 2))
        }
        .sorted { ($0.date, $0.index) < ($1.date, $1.index) }
    }
}

extension PlanEvent {
    /// About when it happens. A year without a month is its middle, or in
    /// the plan's first year its end, since the plan still counts it.
    func day(start: CalendarDate, birthDate: CalendarDate) -> CalendarDate {
        switch timing {
        case .age(let age): return birthDate.adding(years: age)
        case .year(let year):
            let month = month ?? (year == start.year ? 12 : 6)
            return (YearMonth(year: year, month: month) ?? start.yearMonth).lastDay
        }
    }
}
