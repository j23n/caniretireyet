import Foundation
import Model
import Observation
import Planner
import Tracker

/// The budget's months for the new design's screens (UI.md, "The new
/// design"): what came in and what went out (`BudgetMonth`), worked out
/// once for each state of the library.
@Observable @MainActor
final class BudgetStore {
    @ObservationIgnored private let library: LibraryStore
    /// The library's state the months below are for.
    @ObservationIgnored private var revision: Int?
    @ObservationIgnored private var months: [YearMonth: BudgetMonth] = [:]
    @ObservationIgnored private var habits: SpendingHabits??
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
        habits = nil
        regular = nil
    }

    func month(_ month: YearMonth) -> BudgetMonth {
        follow()
        if let known = months[month] { return known }
        let found = library.valuator.budgetMonth(month, in: library.library)
        months[month] = found
        return found
    }

    /// Several months, in the order given. Those not known yet are worked
    /// out together, which reads the library once.
    func months(_ wanted: [YearMonth]) -> [BudgetMonth] {
        follow()
        let missing = wanted.filter { months[$0] == nil }
        for found in library.valuator.budgetMonths(missing, in: library.library) { months[found.month] = found }
        return wanted.map { month($0) }
    }

    /// The month the screens open on.
    var latestMonth: YearMonth {
        follow()
        return library.library.latestBudgetMonth(today: .today())
    }

    /// The `count` months up to `last`, oldest first.
    func months(_ count: Int, through last: YearMonth) -> [BudgetMonth] {
        months((0..<count).reversed().map { last.adding(months: -$0) })
    }

    /// The months the screens can go to, from the first with a record to
    /// ``latestMonth``.
    var monthRange: ClosedRange<YearMonth> {
        follow()
        return library.library.budgetMonths(today: .today())
    }

    /// The years with something to show, oldest first, each with its months
    /// in ``monthRange``. Without any, the latest month's year.
    var years: [BudgetYear] {
        let range = monthRange
        var all: [YearMonth] = []
        var month = range.lowerBound
        while month <= range.upperBound {
            all.append(month)
            month = month.next
        }
        let years = Dictionary(grouping: months(all), by: \.month.year)
            .map { BudgetYear(year: $0.key, months: $0.value) }
            .sorted { $0.year < $1.year }
        return years.filter { !$0.isEmpty || $0.year == range.upperBound.year }
    }

    /// What's usually spent a month on each group.
    var spendingHabits: SpendingHabits? {
        follow()
        if let habits { return habits }
        let found = SpendingHabits(months(SpendingHabits.months(in: library.library)))
        habits = .some(found)
        return found
    }

    /// What's paid at a steady interval, as of ``latestMonth``.
    var regularPayments: RegularPayments {
        follow()
        if let regular { return regular }
        let found = RegularPayments(months(RegularPayments.months, through: latestMonth), settings: library.settings)
        regular = found
        return found
    }

    /// The main plan's budget for `month`: the one it was closed with, else
    /// the plan's now, with the change being tried when it's `plan`.
    func budget(for month: YearMonth, plan: PlanDocument?) -> MonthBudget? {
        follow()
        if let closed = library.library.closedBudget(for: month) { return closed }
        return plan?.monthBudget(for: month, accounts: [], birthDate: library.settings.person?.birthDate)
    }

    /// Whether `month` was closed with a budget, which stays as it was.
    func keepsBudget(_ month: YearMonth) -> Bool {
        follow()
        return library.library.closedBudget(for: month) != nil
    }

    /// What `group`'s spending in `month` splits into, each category against
    /// its part of the budget, as `plan` divides it. A month closed with
    /// another budget for the group shows none for its categories, since
    /// only the group's was kept.
    func parts(of group: CategoryID, in month: BudgetMonth, plan: PlanDocument?) -> [BudgetMonth.GroupUse] {
        let birthDate = library.settings.person?.birthDate
        let now = plan?.monthBudget(for: month.month, accounts: [], birthDate: birthDate)?.amounts[group]
        let isSame = budget(for: month.month, plan: plan)?.amounts[group] == now
        let parts = isSame ? plan?.monthBudget(ofCategoriesIn: group, for: month.month, birthDate: birthDate) : nil
        return month.uses(in: group, of: parts ?? [:])
    }
}
