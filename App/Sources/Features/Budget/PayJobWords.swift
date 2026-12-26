import Foundation
import Model
import Planner
import Tracker

/// The words of giving pay a job (UI.md, "Giving pay a job").
struct PayJobWords {
    let budget: BudgetWords
    let accounts: [AccountID: Account]
    /// The plan's one-offs by name, each with its year.
    var oneOffs: [String: (event: PlanEvent, year: Int)] = [:]

    @MainActor
    init(library: LibraryStore, budgets: BudgetStore, locale: Locale) {
        budget = BudgetWords(settings: library.settings, currency: library.settings.baseCurrency, locale: locale,
                             spending: (library.mainPlan ?? library.sortedPlans.first)?.spending)
        accounts = library.library.accounts
        for job in budgets.payPlan?.kept ?? [] {
            if case .event(let name) = job.target { oneOffs[name] = budgets.oneOff(name) }
        }
    }

    init(budget: BudgetWords, accounts: [AccountID: Account]) {
        self.budget = budget
        self.accounts = accounts
    }

    func amount(_ amount: Decimal) -> String { budget.amount(amount) }

    // MARK: A job

    func name(_ target: JobTarget) -> String {
        switch target {
        case .group(let id): budget.name(id)
        case .everythingElse: BudgetWords.everythingElse
        case .account(let id): accounts[id]?.name ?? id.rawValue
        case .event(let name): name
        case .tax: "Tax"
        case .cushion: "Cushion"
        }
    }

    func emoji(_ target: JobTarget) -> String {
        switch target {
        case .group(let id): budget.emoji(id)
        case .everythingElse: budget.emoji(nil)
        case .account(let id):
            switch accounts[id]?.group {
            case .investments?: "📈"
            case .cryptoAndGold?: "🪙"
            case .pension?: "🏖️"
            case .property?: "🏡"
            case .debts?: "💳"
            default: "🏦"
            }
        case .event(let name): oneOffs[name]?.event.emoji ?? "🎯"
        case .tax: "🏛️"
        case .cushion: "🛟"
        }
    }

    func tint(_ target: JobTarget) -> CategoryTint {
        switch target {
        case .group(let id): budget.tint(id)
        case .everythingElse: .neutral
        case .account(let id): CategoryTint(accounts[id]?.group == .investments ? .green : .blue)
        case .event: CategoryTint(.violet)
        case .tax: CategoryTint(.red)
        case .cushion: CategoryTint(.yellow)
        }
    }

    /// Whether the name is the person's own, which a feedback screenshot hides.
    func isPersonal(_ target: JobTarget) -> Bool {
        switch target {
        case .group(let id): !budget.settings.category(id).isBuiltIn
        case .account, .event: true
        case .everythingElse, .tax, .cushion: false
        }
    }

    /// Under a job's name while it's given something: "39 € left", "42 €
    /// over", "1.250 € of 2.000 €", "As every month", "32.000 € in 2031".
    func detail(_ job: PayPlan.Job, giving: Decimal) -> AmountSentence? {
        switch job.target {
        case .group where job.savesUp:
            if job.over > 0 { return "\(amount: amount(job.over)) over" }
            guard let fullAt = job.fullAt else { return "\(amount: amount(job.left)) saved up" }
            return "\(amount: amount(job.left)) of \(amount: amount(fullAt))"
        case .group, .everythingElse:
            if job.over.rounded(scale: 0) > 0 { return "\(amount: amount(job.over)) over" }
            return job.left.rounded(scale: 0) > 0 ? "\(amount: amount(job.left)) left" : "All used"
        case .account, .tax:
            guard let usual = job.monthly, usual > 0 else {
                return job.left > 0 ? "\(amount: amount(job.left)) waiting" : nil
            }
            return usual == giving ? "As every month" : "Usually \(amount: amount(usual))"
        case .event(let name):
            guard let oneOff = oneOffs[name] else {
                return job.left > 0 ? "\(amount: amount(job.left)) so far" : nil
            }
            return "\(amount: amount(-oneOff.event.amount)) in \(String(oneOff.year))"
        case .cushion:
            return "\(amount: amount(job.left)) so far"
        }
    }

    /// What a job has where money moves: "145 € left", "2 € over", "All
    /// used", "1.250 € saved up", "500 € kept", "Nothing yet".
    func standing(_ target: JobTarget, in plan: PayPlan) -> AmountSentence {
        let left = plan.left(target), savesUp = plan.jobs.first { $0.target == target }?.savesUp == true
        let isSpending = switch target {
        case .group: !savesUp
        case .everythingElse: true
        case .account, .event, .tax, .cushion: false
        }
        switch left.rounded(scale: 0) {
        case 0: return isSpending ? "All used" : "Nothing yet"
        case let rounded where rounded < 0: return "\(amount: amount(-left)) over"
        default:
            if isSpending { return "\(amount: amount(left)) left" }
            return savesUp ? "\(amount: amount(left)) saved up" : "\(amount: amount(left)) kept"
        }
    }

    // MARK: The pay

    /// "November’s pay".
    func pay(_ month: YearMonth) -> String { "\(budget.month(month))’s pay" }

    /// Under the amount without a job: "6.100 € came in, Nov 15 and Nov 30",
    /// and what earlier pay left.
    func cameIn(_ plan: PayPlan, month: BudgetMonth?) -> AmountSentence {
        var sentence: AmountSentence = "\(amount: amount(plan.pay)) came in"
        let days = Set((month?.lines(.cameIn) ?? []).filter { $0.kind == .cameIn }.map(\.line.date)).sorted()
        if !days.isEmpty, days.count <= 3 {
            sentence.append(words: ", " + Wording.list(days.map { AmountFormat.shortDate($0, locale: budget.locale) }))
        }
        let before = (plan.toGive - plan.pay).rounded(scale: 0)
        if before > 0 { sentence += ", and \(amount: amount(before)) was left from before" }
        if before < 0 { sentence += ", and \(amount: amount(-before)) of it was given before" }
        return sentence
    }

    /// Where the money is: "in Checking", "in 3 accounts".
    func place(_ balance: BudgetBalance) -> String {
        guard balance.accounts.count == 1, let account = balance.accounts.first else {
            return "in \(balance.accounts.count) accounts"
        }
        return "in \(accounts[account]?.name ?? account.rawValue)"
    }

    /// "as of Nov 30".
    func asOf(_ balance: BudgetBalance) -> String? {
        balance.asOf.map { "as of \(AmountFormat.shortDate($0, locale: budget.locale))" }
    }

    /// Under the month's name: "Eating out is 29 € over", "All of it has a
    /// job". Pay without one has a card of its own.
    func standing(_ plan: PayPlan) -> AmountSentence {
        let over = plan.overspent.filter { $0.over.rounded(scale: 0) > 0 }
        if over.count == 1, let one = over.first { return "\(name(one.target)) is \(amount: amount(one.over)) over" }
        if over.count > 1 { return AmountSentence("\(over.count) categories are over") }
        return plan.withoutJob.rounded(scale: 0) == 0 ? "All of it has a job" : "No category is over now"
    }

    /// The month's bar: a piece for each job, the cushion, and what has none.
    func pieces(_ plan: PayPlan) -> [BudgetStrip.Piece] {
        plan.jobs.map { BudgetStrip.Piece(id: "\($0.target)", amount: $0.left, color: tint($0.target).accent) }
            + [BudgetStrip.Piece(id: "cushion", amount: plan.cushion, color: tint(.cushion).accent)]
    }
}

/// The pay's jobs as they're being given (``GiveJobsView``): nothing is saved
/// until it's done.
struct JobsDraft: Hashable {
    /// What it started from.
    let plan: PayPlan
    let month: YearMonth
    var amounts: JobAmounts

    /// `nil` when no pay came in.
    init?(_ plan: PayPlan) {
        guard let month = plan.payMonth else { return nil }
        self.plan = plan
        self.month = month
        amounts = plan.proposal()
    }

    /// What still has no job; below zero, more was given than there is.
    var open: Decimal { plan.toGive - amounts.total }

    /// Whether something would change.
    var isChanged: Bool { amounts != plan.given }

    /// Steps an amount to the next ten, or fifty for what's kept.
    mutating func step(_ target: JobTarget, up: Bool, by size: Decimal) {
        let steps = amounts[target] / size
        let next = up ? steps.rounded(down: true) + 1 : steps.rounded(down: false) - 1
        amounts[target] = max(minimum(of: target), next * size)
    }

    /// Zero, or below it what was moved from the job to another this month.
    func minimum(of target: JobTarget) -> Decimal { min(0, plan.given[target]) }

    /// Puts all that's left in one place.
    mutating func putRest(on target: JobTarget) {
        amounts[target] += open
    }

    /// Where the rest is offered to go: what saves up and isn't full, the
    /// account that usually gets the most, the plan's next one-off, and the
    /// cushion.
    var places: [JobTarget] {
        let kept = plan.kept
        let saving = kept.first { job in job.savesUp && job.fullAt.map { plan.left(job.target, giving: amounts) < $0 } ?? true }
        let account = kept.first { if case .account = $0.target { true } else { false } }
        let event = kept.first { if case .event = $0.target { true } else { false } }
        return [saving, account, event].compactMap { $0?.target } + [.cushion]
    }
}

private extension Decimal {
    /// To a whole number: toward zero, or up.
    func rounded(down: Bool) -> Decimal {
        var value = self, result = Decimal()
        NSDecimalRound(&result, &value, 0, down ? .down : .up)
        return result
    }
}
