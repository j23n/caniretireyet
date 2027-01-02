import Foundation
import Model
import Observation
import Planner
import Tracker

/// What was spent (UI.md, "Spending"): what came in and what went out
/// in each month (`SpendingMonth`), worked out once for each state of the library.
@Observable @MainActor
final class SpendingStore {
    @ObservationIgnored private let library: LibraryStore
    /// The library's state the months below are for.
    @ObservationIgnored private var revision: Int?
    @ObservationIgnored private var months: [YearMonth: SpendingMonth] = [:]
    @ObservationIgnored private var regular: RegularPayments?

    init(library: LibraryStore) {
        self.library = library
    }

    /// Reads the library's revision, so a view that asks for a month
    /// follows the library.
    private func follow() {
        let now = library.revision
        guard revision != now else { return }
        revision = now
        months = [:]
        regular = nil
    }

    func month(_ month: YearMonth) -> SpendingMonth {
        follow()
        if let known = months[month] { return known }
        let found = library.valuator.spendingMonth(month, in: library.library)
        months[month] = found
        return found
    }

    /// Several months, in the order given. Those not known yet are worked
    /// out together, which reads the library once.
    func months(_ wanted: [YearMonth]) -> [SpendingMonth] {
        follow()
        let missing = wanted.filter { months[$0] == nil }
        for found in library.valuator.spendingMonths(missing, in: library.library) { months[found.month] = found }
        return wanted.map { month($0) }
    }

    /// The month the screens open on.
    var latestMonth: YearMonth {
        follow()
        return library.library.latestSpendingMonth(today: .today())
    }

    /// The last whole month, which Today, the menu bar and the widget look
    /// back at.
    var lastWholeMonth: YearMonth {
        follow()
        return library.library.lastWholeMonth(today: .today())
    }

    /// What was spent in the days of `moved` as Spending's card on Today
    /// says it, when that's the month they cover.
    func spent(in moved: WhatMoved) -> WhatMoved.SpentInMonth? {
        moved.spent(in: month(lastWholeMonth))
    }

    /// What the main plan has for `month`; `nil` without a plan that spends
    /// anything.
    func planned(in month: SpendingMonth) -> Decimal? {
        guard let plan = library.mainPlan ?? library.sortedPlans.first else { return nil }
        let planned = plan.plannedSpending(in: month, accounts: library.valuator.accounts,
                                           birthDate: library.settings.person?.birthDate)
        return planned > 0 ? planned : nil
    }

    /// The `count` months up to `last`, oldest first.
    func months(_ count: Int, through last: YearMonth) -> [SpendingMonth] {
        months((0..<count).reversed().map { last.adding(months: -$0) })
    }

    /// The months of the last year with spending to sort, and how much, the
    /// latest last.
    var unsortedMonths: [(month: YearMonth, count: Int)] {
        months(12, through: latestMonth).map { ($0.month, SortQueue.unsorted($0).count) }.filter { $0.1 > 0 }
    }

    /// The months the screens can go to, from the first with a record to
    /// ``latestMonth``.
    var monthRange: ClosedRange<YearMonth> {
        follow()
        return library.library.spendingMonths(today: .today())
    }

    /// The years with something to show, oldest first, each with its months
    /// in ``monthRange``. Without any, the latest month's year.
    var years: [SpendingYear] {
        let range = monthRange
        var all: [YearMonth] = []
        var month = range.lowerBound
        while month <= range.upperBound {
            all.append(month)
            month = month.next
        }
        let years = Dictionary(grouping: months(all), by: \.month.year)
            .map { SpendingYear(year: $0.key, months: $0.value) }
            .sorted { $0.year < $1.year }
        return years.filter { !$0.isEmpty || $0.year == range.upperBound.year }
    }

    /// What a month cost on average in the last year, as `plan`'s spending
    /// counts it.
    func averageMonth(for plan: PlanDocument) -> AverageMonth? {
        follow()
        return AverageMonth(months(AverageMonth.months(in: library.library)), for: plan,
                            accounts: library.valuator.accounts, birthDate: library.settings.person?.birthDate)
    }

    /// What's paid at a steady interval, as of ``latestMonth``.
    var regularPayments: RegularPayments {
        follow()
        if let regular { return regular }
        let found = RegularPayments(months(RegularPayments.months, through: latestMonth), settings: library.settings)
        regular = found
        return found
    }
}
