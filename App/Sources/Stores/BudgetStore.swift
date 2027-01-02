import Foundation
import Model
import Observation
import Planner
import Tracker

/// The budget's months (UI.md, "Budget"): what came in and what went out
/// (`BudgetMonth`), worked out once for each state of the library.
@Observable @MainActor
final class BudgetStore {
    @ObservationIgnored private let library: LibraryStore
    /// The library's state the months below are for.
    @ObservationIgnored private var revision: Int?
    @ObservationIgnored private var months: [YearMonth: BudgetMonth] = [:]
    @ObservationIgnored private var habits: SpendingHabits??
    @ObservationIgnored private var regular: RegularPayments?
    @ObservationIgnored private var pay: PayPlan??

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
        pay = nil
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

    /// The months of the last year with spending to sort, and how much, the
    /// latest last.
    var unsortedMonths: [(month: YearMonth, count: Int)] {
        months(12, through: latestMonth).map { ($0.month, SortQueue.unsorted($0).count) }.filter { $0.1 > 0 }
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

    /// What `group` saved up, month by month through `month`; `nil` when it
    /// starts over every month, or saves up only from later on.
    /// `counted` takes the place of its own month.
    func filling(of group: CategoryID, through month: YearMonth, plan: PlanDocument?,
                 counting counted: BudgetMonth? = nil) -> FillingUp? {
        let category = library.settings.category(group)
        guard let since = category.fillsUpSince else { return nil }
        let first = max(since, monthRange.lowerBound)
        guard first <= month else { return nil }
        let count = (month.year - first.year) * 12 + month.month - first.month + 1
        return FillingUp(months: months(count, through: month).map { known in
            let spent = known.month == counted?.month ? counted ?? known : known
            return (spent.month, budget(for: spent.month, plan: plan)?.amounts[group] ?? 0,
                    spent.spending.amount(of: group))
        }, fullAt: category.fullAt)
    }

    /// Each of `months`, in order, against its budget, with what the groups
    /// that save up put aside. A month without a budget is left out.
    func results(_ months: [YearMonth], plan: PlanDocument?) -> [BudgetResult] {
        guard let last = months.max() else { return [] }
        var fillings: [YearMonth: [CategoryID: FillingUp.Month]] = [:]
        for group in library.settings.allGroups where group.fillsUp {
            for month in filling(of: group.id, through: last, plan: plan)?.months ?? [] {
                fillings[month.month, default: [:]][group.id] = month
            }
        }
        return self.months(months).compactMap { month in
            budget(for: month.month, plan: plan).map {
                BudgetResult(month, budget: $0, filling: fillings[month.month] ?? [:])
            }
        }
    }

    func result(_ month: YearMonth, plan: PlanDocument?) -> BudgetResult? {
        results([month], plan: plan).first
    }

    /// A month against its budget as `counted` has it, such as a check-in's
    /// with its estimates.
    func result(counting counted: BudgetMonth, plan: PlanDocument?) -> BudgetResult? {
        guard let budget = budget(for: counted.month, plan: plan) else { return nil }
        var fillings: [CategoryID: FillingUp.Month] = [:]
        for group in library.settings.allGroups where group.fillsUp {
            fillings[group.id] = filling(of: group.id, through: counted.month, plan: plan, counting: counted)?
                .months.first { $0.month == counted.month }
        }
        return BudgetResult(counted, budget: budget, filling: fillings)
    }

    /// The month a group starts to save up in when it's switched on in a
    /// month of `year`: January, or the first month with a record.
    func fillingStart(in year: Int) -> YearMonth {
        max(YearMonth(year: year, month: 1) ?? latestMonth, monthRange.lowerBound)
    }

    // MARK: Giving pay a job

    /// The plan whose budgets pay fills up, as it's saved.
    private var payingPlan: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    /// What the money in the accounts on budget is for; `nil` while giving
    /// pay a job is off (``Model/LibrarySettings/payJobs``).
    var payPlan: PayPlan? {
        follow()
        if let pay { return pay }
        let found = library.settings.payJobs.flatMap { workOut($0) }
        pay = .some(found)
        return found
    }

    private func workOut(_ jobs: PayJobs) -> PayPlan? {
        let last = latestMonth, plan = payingPlan
        guard jobs.since <= last else { return nil }
        let count = (last.year - jobs.since.year) * 12 + last.month - jobs.since.month + 1
        let months = months(count, through: last)
        guard let latest = months.last else { return nil }
        var budgets: [YearMonth: MonthBudget] = [:]
        for month in months { budgets[month.month] = budget(for: month.month, plan: plan) }
        // The latest month may not have its transfers yet.
        var usual = PayPlan.usualMoves(self.months(3, through: last.previous))
        for (target, amount) in PayPlan.usualMoves(self.months(3, through: last)).amounts { usual[target] = amount }
        let current = plan?.monthBudget(for: last, accounts: [], birthDate: library.settings.person?.birthDate)
        return PayPlan(jobs, months: months, budgets: budgets, budget: current, usual: usual,
                       events: plan.map { oneOffsAhead(in: $0).map(\.name) } ?? [],
                       balance: library.valuator.budgetBalance(of: latest, in: library.library, on: .today()),
                       settings: library.settings)
    }

    /// The costs a plan still has ahead that money can be kept for, the
    /// next first, two at most.
    private func oneOffsAhead(in plan: PlanDocument) -> [PlanEvent] {
        let year = library.asOfDate.year
        let ahead = plan.events.compactMap { event -> (year: Int, event: PlanEvent)? in
            guard event.amount < 0, let when = self.year(of: event), when >= year else { return nil }
            return (when, event)
        }
        return Array(ahead.sorted { ($0.year, $0.event.name) < ($1.year, $1.event.name) }.map(\.event).prefix(2))
    }

    /// The plan's one-off with `name`, and the year it's in.
    func oneOff(_ name: String) -> (event: PlanEvent, year: Int)? {
        guard let event = payingPlan?.events.first(where: { $0.name == name }), let year = year(of: event) else { return nil }
        return (event, year)
    }

    private func year(of event: PlanEvent) -> Int? {
        switch event.timing {
        case .year(let year): year
        case .age(let age): library.settings.person?.birthDate.map { $0.year + age }
        }
    }

    /// What giving pay a job would start with: the latest pay there is, and
    /// what the budgets have left. `nil` without budgets, or without pay in
    /// the latest month or the one before.
    var payJobsStart: (jobs: PayJobs, plan: PayPlan)? {
        follow()
        let last = latestMonth
        guard payingPlan?.spending.hasBudgets == true,
              let first = [last, last.previous].first(where: { month($0).recordedIn > 0 }),
              let budget = budget(for: first, plan: payingPlan) else { return nil }
        var saved: [CategoryID: Decimal] = [:]
        for group in library.settings.allGroups where group.fillsUp {
            saved[group.id] = filling(of: group.id, through: first, plan: payingPlan)?.saved
        }
        let jobs = PayJobs(since: first, start: PayPlan.start(in: month(first), budget: budget, saved: saved))
        return workOut(jobs).map { (jobs, $0) }
    }

    func startPayJobs() throws {
        guard let start = payJobsStart else { return }
        try library.updateSettings { $0.payJobs = start.jobs }
    }

    /// Turns it off, which forgets every job.
    func stopPayJobs() throws { try library.updateSettings { $0.payJobs = nil } }

    /// Gives the pay of `month` its jobs, in place of those it had.
    func give(_ amounts: JobAmounts, in month: YearMonth) throws {
        try library.updateSettings { $0.payJobs?[month] = amounts }
    }

    /// Moves what one job has to another.
    func move(_ amount: Decimal, from source: JobTarget, to target: JobTarget) throws {
        let month = latestMonth
        try library.updateSettings { $0.payJobs?.move(amount, from: source, to: target, in: month) }
    }
}
