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
    }

    func month(_ month: YearMonth) -> BudgetMonth {
        follow()
        if let known = months[month] { return known }
        let found = library.valuator.budgetMonth(month, in: library.library)
        months[month] = found
        return found
    }

    /// The month the screens open on.
    var latestMonth: YearMonth {
        follow()
        return library.library.latestBudgetMonth(today: .today())
    }

    /// The `count` months up to `last`, oldest first.
    func months(_ count: Int, through last: YearMonth) -> [BudgetMonth] {
        (0..<count).reversed().map { month(last.adding(months: -$0)) }
    }

    /// What's usually spent a month on each group.
    var spendingHabits: SpendingHabits? {
        follow()
        if let habits { return habits }
        let found = SpendingHabits(SpendingHabits.months(in: library.library).map { month($0) })
        habits = .some(found)
        return found
    }

    /// The main plan's budget for `month`: the one it was closed with, else
    /// the plan's now, with the change being tried when it's `plan`.
    func budget(for month: YearMonth, plan: PlanDocument?) -> MonthBudget? {
        follow()
        if let closed = library.library.closedBudget(for: month) { return closed }
        return plan?.monthBudget(for: month, accounts: [], birthDate: library.settings.person?.birthDate)
    }
}
