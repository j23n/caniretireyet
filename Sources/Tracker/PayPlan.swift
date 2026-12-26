import Foundation
import Model

/// What the money in the accounts on budget is for, while pay gets a job
/// (``Model/PayJobs``; PROGRESS.md, "Giving pay a job"). In the base
/// currency.
///
/// What each job has left and ``withoutJob`` and ``cushion`` always add up
/// to ``balance``: what no job explains is the cushion's.
public struct PayPlan: Hashable, Sendable {
    /// What one job has.
    public struct Job: Hashable, Sendable, Identifiable {
        public var target: JobTarget
        /// What's left for it. Below zero when more was spent than it had.
        public var left: Decimal
        /// What it gets a month: a group's budget, or what usually moves to
        /// an account or goes to tax. `nil` for neither.
        public var monthly: Decimal?
        /// Whether it saves up, so each pay adds to what's left
        /// (``Model/SpendingCategory/fillsUpSince``).
        public var savesUp: Bool
        /// What it saves up at most.
        public var fullAt: Decimal?

        public var id: JobTarget { target }

        /// What was spent beyond what it had.
        public var over: Decimal { max(0, -left) }

        /// What brings it back to what it gets a month: what was used of it,
        /// and what it went over. One that saves up gets its month's amount
        /// again until it's full.
        public var refill: Decimal {
            guard let monthly else { return over }
            guard savesUp else { return max(0, monthly - left) }
            let wanted = monthly + over
            return fullAt.map { min(wanted, max(0, $0 - left)) } ?? wanted
        }

        public init(target: JobTarget, left: Decimal, monthly: Decimal? = nil, savesUp: Bool = false,
                    fullAt: Decimal? = nil) {
            self.target = target
            self.left = left
            self.monthly = monthly
            self.savesUp = savesUp
            self.fullAt = fullAt
        }
    }

    /// The latest month counted.
    public var month: YearMonth
    /// What's in the accounts on budget.
    public var balance: BudgetBalance
    /// What's spent from: the groups with a budget, the largest first, then
    /// everything else. Those that save up are in ``kept``.
    public var spending: [Job]
    /// What's kept: the groups that save up, tax, what's on its way to other
    /// accounts, and one-offs. The cushion is apart.
    public var kept: [Job]
    /// Pay that has no job yet. Below zero when more was given than came in.
    public var withoutJob: Decimal
    /// The latest month pay came in, whose amounts are given next. `nil`
    /// before any came in.
    public var payMonth: YearMonth?
    /// What ``payMonth``'s pay is.
    public var pay: Decimal
    /// What was given in ``payMonth`` already.
    public var given: JobAmounts

    /// What has no other job.
    public var cushion: Decimal {
        balance.amount - withoutJob - (spending + kept).reduce(0) { $0 + $1.left }
    }

    /// All there is to give in ``payMonth``: its pay, and what earlier pay
    /// left without a job.
    public var toGive: Decimal { withoutJob + given.total }

    /// Whether new pay waits for a job: none of ``payMonth``'s was given one,
    /// or what's without one is a quarter of it or more. Less was left on
    /// purpose, so it doesn't ask again.
    public var isWaiting: Bool {
        withoutJob >= 1 && (given.isEmpty || withoutJob * 4 >= pay)
    }

    /// What's left to spend.
    public var leftToSpend: Decimal { spending.reduce(0) { $0 + $1.left } }

    /// Every job but the cushion.
    public var jobs: [Job] { spending + kept }

    /// The jobs more was spent on than they had, the most first.
    public var overspent: [Job] { spending.filter { $0.over > 0 }.sorted { ($1.over) < ($0.over) } }

    public func left(_ target: JobTarget) -> Decimal {
        target == .cushion ? cushion : jobs.first { $0.target == target }?.left ?? 0
    }

    /// - Parameters:
    ///   - months: every month from ``Model/PayJobs/since`` to the latest, in order.
    ///   - budgets: each month's budget. A month without one spends from the
    ///     groups that have been given something, and everything else.
    ///   - budget: the budget the next pay fills up.
    ///   - usual: what usually moves to each account and goes to tax
    ///     (``usualMoves(_:)``).
    ///   - events: the one-offs of the plan to offer, in order.
    public init?(_ jobs: PayJobs, months: [BudgetMonth], budgets: [YearMonth: MonthBudget], budget: MonthBudget?,
                 usual: JobAmounts, events: [String] = [], balance: BudgetBalance, settings: LibrarySettings) {
        guard let last = months.last else { return nil }
        month = last.month
        self.balance = balance

        var left = jobs.start.amounts
        var known = Set(jobs.start.amounts.keys)
        // Amounts given in a month after the last one count at once, such as on a device that's behind.
        let later = jobs.months.filter { $0.key > last.month || $0.key < jobs.since }.values
        for month in months {
            let given = jobs[month.month].amounts
            for (target, amount) in given { left[target, default: 0] += amount }
            known.formUnion(given.keys)
            let budgeted = budgets[month.month]?.amounts.filter { $0.value > 0 }.keys.map(JobTarget.group) ?? []
            known.formUnion(budgeted)
            for (target, amount) in Self.used(by: month, known: known) {
                let had = left[target] ?? 0
                switch target {
                case .group, .everythingElse: left[target] = had - amount
                // What moved beyond what was kept for it comes from the cushion.
                default: left[target] = had - min(max(0, amount), max(0, had))
                }
            }
        }
        for amounts in later { for (target, amount) in amounts.amounts { left[target, default: 0] += amount } }
        left[.cushion] = nil

        let cameIn = months.reduce(0) { $0 + $1.recordedIn }
        withoutJob = cameIn - jobs.months.values.reduce(0) { $0 + $1.total }
        let payMonth = months.last { $0.recordedIn > 0 }
        self.payMonth = payMonth?.month
        pay = payMonth?.recordedIn ?? 0
        given = payMonth.map { jobs[$0.month] } ?? JobAmounts()

        func job(_ group: CategoryID) -> Job {
            let category = settings.category(group)
            return Job(target: .group(group), left: left[.group(group)] ?? 0, monthly: budget?.amounts[group] ?? 0,
                       savesUp: category.fillsUp, fullAt: category.fullAt)
        }
        let budgeted = budget?.amounts.filter { $0.value > 0 } ?? [:]
        let groups = budgeted.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
        let others = left.compactMap { target, amount -> CategoryID? in
            guard case .group(let id) = target, amount != 0, budgeted[id] == nil else { return nil }
            return id
        }.sorted()
        let all = (groups + others).map(job)
        spending = all.filter { !$0.savesUp }
        let rest = Job(target: .everythingElse, left: left[.everythingElse] ?? 0, monthly: budget?.rest ?? 0)
        if rest.left != 0 || rest.monthly != 0 { spending.append(rest) }

        kept = all.filter(\.savesUp)
        if (left[.tax] ?? 0) != 0 || usual[.tax] > 0 {
            kept.append(Job(target: .tax, left: left[.tax] ?? 0, monthly: usual[.tax]))
        }
        let accounts = Set(left.keys).union(usual.amounts.keys).compactMap { target -> (AccountID, Job)? in
            guard case .account(let id) = target else { return nil }
            let job = Job(target: target, left: left[target] ?? 0, monthly: usual[target])
            return job.left == 0 && usual[target] == 0 ? nil : (id, job)
        }
        kept += accounts.sorted { ($1.1.monthly ?? 0, $0.0) < ($0.1.monthly ?? 0, $1.0) }.map(\.1)
        let gone = left.compactMap { target, amount -> String? in
            guard case .event(let name) = target, amount != 0, !events.contains(name) else { return nil }
            return name
        }.sorted()
        kept += (events + gone).map { Job(target: .event($0), left: left[.event($0)] ?? 0) }
    }

    /// What `month` used of each job, by the groups `known` by then. What
    /// was spent on another group is everything else's.
    private static func used(by month: BudgetMonth, known: Set<JobTarget>) -> [JobTarget: Decimal] {
        var used: [JobTarget: Decimal] = [:]
        for entry in month.spending.entries where known.contains(.group(entry.category)) {
            used[.group(entry.category)] = entry.amount
        }
        used[.everythingElse] = month.spent - used.values.reduce(0, +)
        used[.tax] = month.tax
        for move in month.moves { if let account = move.account { used[.account(account)] = move.amount } }
        return used
    }

    /// What every job had when `month` began, so that what's left now is
    /// what its budget has left, and each account and tax that got its money
    /// already has nothing waiting.
    ///
    /// - Parameter saved: what each group that saves up has now.
    public static func start(in month: BudgetMonth, budget: MonthBudget, saved: [CategoryID: Decimal]) -> JobAmounts {
        var start = JobAmounts()
        for (group, amount) in budget.amounts where amount > 0 { start[.group(group)] = amount }
        for (group, amount) in saved { start[.group(group)] = amount + month.spending.amount(of: group) }
        start[.everythingElse] = budget.rest ?? 0
        start[.tax] = max(0, month.tax)
        for move in month.moves where move.amount > 0 { if let account = move.account { start[.account(account)] = move.amount } }
        return start
    }

    /// What usually moves to each account off budget, and goes to tax, in a
    /// month: the middle one of `months`' amounts, for those that got
    /// something in each.
    public static func usualMoves(_ months: [BudgetMonth]) -> JobAmounts {
        var amounts: [JobTarget: [Decimal]] = [:]
        for month in months {
            if month.tax > 0 { amounts[.tax, default: []].append(month.tax) }
            for move in month.moves where move.amount > 0 {
                if let account = move.account { amounts[.account(account), default: []].append(move.amount) }
            }
        }
        return JobAmounts(amounts.filter { $0.value.count == months.count }.mapValues { $0.sorted()[$0.count / 2] })
    }

    // MARK: Giving

    /// What ``payMonth`` would give each job: what it gave already, and as
    /// far as the pay without a job goes, what brings each back to what it
    /// gets a month. What's over comes first, then tax, spending and what's kept.
    public func proposal() -> JobAmounts {
        var amounts = given, money = max(0, withoutJob)
        func give(_ target: JobTarget, _ wanted: Decimal) {
            let amount = min(wanted, money)
            amounts[target] += amount
            money -= amount
        }
        for job in overspent { give(job.target, job.over) }
        for job in kept where job.target == .tax { give(job.target, job.refill) }
        for job in spending { give(job.target, max(0, job.refill - job.over)) }
        for job in kept where job.target != .tax { give(job.target, job.refill) }
        return amounts
    }

    /// What `target` has left once ``payMonth`` gives `amounts`.
    public func left(_ target: JobTarget, giving amounts: JobAmounts) -> Decimal {
        left(target) + amounts[target] - given[target]
    }

    /// What `amounts` puts into spending beyond the budgets, which the plan
    /// doesn't count on being spent.
    public func beyondBudget(_ amounts: JobAmounts) -> Decimal {
        jobs.reduce(0) { sum, job in
            guard let monthly = job.monthly else { return sum }
            switch job.target {
            case .group where job.savesUp: return sum + max(0, amounts[job.target] - given[job.target] - monthly - job.over)
            case .group, .everythingElse: return sum + max(0, left(job.target, giving: amounts) - monthly)
            default: return sum
            }
        }
    }
}

/// What's in the accounts on budget.
public struct BudgetBalance: Hashable, Sendable {
    /// The accounts counted, sorted.
    public var accounts: [AccountID]
    /// In the base currency, with what's owed on a card below zero.
    public var amount: Decimal
    /// The day of the latest value or line counted. `nil` without any.
    public var asOf: CalendarDate?

    public init(accounts: [AccountID], amount: Decimal, asOf: CalendarDate?) {
        self.accounts = accounts
        self.amount = amount
        self.asOf = asOf
    }
}

extension Valuator {
    /// What's in the accounts on budget that `month` counts: each one's
    /// latest value on or before `today`, and what its lines and the other
    /// accounts' lines moved since. So a card that was paid after its last
    /// statement isn't owed twice. A card that counts by its payments isn't
    /// counted, since what's bought with it isn't either.
    public func budgetBalance(of month: BudgetMonth, in library: Library, on today: CalendarDate) -> BudgetBalance {
        let counted = month.accounts.compactMap { accounts[$0] }
            .filter { !month.cardsByPayment.contains($0.id) && $0.isOpen(on: today) }
        let cards = CardLines(accounts: month.accounts.compactMap { accounts[$0] }, in: library)
        let lines = Dictionary(uniqueKeysWithValues: counted.map { account in
            (account.id, library.lines(for: account.id).filter { !$0.isRemoved && $0.date <= today })
        })
        var amount: Decimal = 0
        var asOf: CalendarDate?
        for account in counted {
            guard let value = latestValuation(for: account.id, onOrBefore: today) else { continue }
            amount += self.value(of: account, on: today).knownValue
            let own = (lines[account.id] ?? []).filter { $0.date > value.date }
            let known = max(value.date, own.last?.date ?? value.date)
            asOf = max(asOf ?? known, known)
            for line in own { amount += fx.convert(line.amount, from: account.currency, to: baseCurrency, on: line.date) ?? 0 }
            for other in counted where other.id != account.id {
                for line in lines[other.id] ?? [] where line.date > known {
                    let isMove = line.statementClass == .transfer || line.statementClass == .spending
                    guard isMove, (cards.payments[line.key] ?? line.otherAccount) == account.id else { continue }
                    amount -= fx.convert(line.amount, from: other.currency, to: baseCurrency, on: line.date) ?? 0
                }
            }
        }
        return BudgetBalance(accounts: counted.map(\.id), amount: amount.rounded(scale: 2), asOf: asOf)
    }
}
