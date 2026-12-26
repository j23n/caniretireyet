import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// Giving pay a job (PROGRESS.md, "Giving pay a job"): what each job has
/// left always adds up to what's in the accounts on budget.
struct PayPlanTests {
    private static func line(_ date: CalendarDate, _ id: BankLineID, _ amount: Decimal, _ kind: StatementClass = .spending,
                             _ category: CategoryID? = nil, to other: AccountID? = nil, of account: AccountID = "conto") -> BankLine {
        BankLine(account: account, date: date, id: id, amount: amount, statementClass: kind, otherAccount: other, category: category)
    }

    /// January is over and February under way: 2,000 before, 3,000 of pay each month.
    private static func library(_ more: [BankLine] = []) -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "broker", name: "Broker", kind: .brokerage, currency: .eur, opened: "2020-01-01"),
        ])
        let lines = [
            line("2026-01-05", "pay1", 3_000, .income), line("2026-01-08", "g1", -350, .spending, "groceries"),
            line("2026-01-09", "h1", -900, .spending, "home"), line("2026-01-15", "b1", -500, .transfer, to: "broker"),
            line("2026-01-20", "x1", -80), line("2026-02-05", "pay2", 3_000, .income),
            line("2026-02-08", "g2", -460, .spending, "groceries"), line("2026-02-15", "b2", -600, .transfer, to: "broker"),
        ] + more
        lines.forEach { library.upsert($0) }
        library.upsert(Valuation(account: "conto", date: "2025-12-31", balance: 2_000, source: .manual))
        let sum = lines.filter { $0.account == "conto" }.reduce(Decimal(2_000)) { $0 + $1.amount }
        library.upsert(Valuation(account: "conto", date: "2026-02-20", balance: sum, source: .manual))
        return library
    }

    private static func budget(_ month: YearMonth) -> MonthBudget {
        MonthBudget(month: month, amounts: ["groceries": 400, "home": 900, "travel": 100], rest: 150, accounts: [])
    }

    private static let settings = LibrarySettings(categories: [
        SpendingCategory(id: "travel", name: "Travel", fillsUpSince: "2026-01", fullAt: 250),
    ])

    private static func plan(_ jobs: PayJobs, _ library: Library = library(), through last: YearMonth = "2026-02",
                             events: [String] = []) throws -> PayPlan {
        let valuator = Valuator(library: library)
        let months = valuator.budgetMonths(last == "2026-01" ? ["2026-01"] : ["2026-01", "2026-02"], in: library)
        let budgets = Dictionary(uniqueKeysWithValues: months.map { ($0.month, budget($0.month)) })
        return try #require(PayPlan(jobs, months: months, budgets: budgets, budget: budget(last),
                                    usual: JobAmounts([.account("broker"): 500]), events: events,
                                    balance: valuator.budgetBalance(of: months[months.count - 1], in: library, on: last.lastDay),
                                    settings: settings))
    }

    private static func started(_ library: Library = library()) -> PayJobs {
        let january = Valuator(library: library).budgetMonth("2026-01", in: library)
        return PayJobs(since: "2026-01", start: PayPlan.start(in: january, budget: budget("2026-01"), saved: ["travel": 120]))
    }

    private static func sum(_ plan: PayPlan) -> Decimal {
        plan.jobs.reduce(0) { $0 + $1.left } + plan.cushion + plan.withoutJob
    }

    @Test func whatsLeftAddsUpToTheBalance() throws {
        var jobs = Self.started()
        jobs["2026-01"] = JobAmounts([.group("groceries"): 350, .group("home"): 900, .group("travel"): 100,
                                      .everythingElse: 80, .account("broker"): 500, .cushion: 1_070])
        let plan = try Self.plan(jobs)
        #expect(plan.balance == BudgetBalance(accounts: ["conto"], amount: 5_110, asOf: "2026-02-20"))
        #expect(plan.left(.group("groceries")) == -60)
        #expect(plan.left(.group("home")) == 900)
        #expect(plan.left(.group("travel")) == 220)
        #expect(plan.left(.everythingElse) == 150)
        // 100 more than was kept for it went to the broker, from the cushion.
        #expect(plan.left(.account("broker")) == 0)
        #expect(plan.withoutJob == 3_000)
        #expect(plan.cushion == 900)
        #expect(Self.sum(plan) == plan.balance.amount)
        #expect(plan.overspent.map(\.target) == [.group("groceries")])
        #expect(plan.payMonth == "2026-02")
        #expect(plan.toGive == 3_000)
    }

    @Test func payRefillsWhatWasUsed() throws {
        var jobs = Self.started()
        jobs["2026-01"] = try Self.plan(jobs, through: "2026-01").proposal()
        jobs["2026-01"][.cushion] = 3_000 - jobs["2026-01"].total
        let proposal = try Self.plan(jobs).proposal()
        #expect(proposal[.group("groceries")] == 460)
        #expect(proposal[.group("home")] == 0)
        // It saves up to 250, and has 220.
        #expect(proposal[.group("travel")] == 30)
        #expect(proposal[.account("broker")] == 500)
    }

    @Test func payThatDoesntReachGoesToWhatsOverFirst() throws {
        var jobs = Self.started()
        jobs["2026-01"] = JobAmounts([.cushion: 5_950])
        let plan = try Self.plan(jobs)
        #expect(plan.withoutJob == 50)
        let proposal = plan.proposal()
        #expect(proposal.total == 50)
        #expect(proposal[.group("groceries")] == 50)
        #expect(Self.sum(plan) == plan.balance.amount)
    }

    @Test func aLittleLeftWithoutAJobDoesntAskAgain() throws {
        var jobs = Self.started()
        jobs["2026-01"] = JobAmounts([.cushion: 3_000])
        #expect(try Self.plan(jobs).isWaiting)
        jobs["2026-02"] = JobAmounts([.cushion: 1_500])
        #expect(try Self.plan(jobs).isWaiting)
        jobs["2026-02"] = JobAmounts([.cushion: 2_700])
        #expect(try !Self.plan(jobs).isWaiting)
    }

    @Test func movingMoneyChangesNothingElse() throws {
        var jobs = Self.started()
        jobs["2026-01"] = JobAmounts([.cushion: 1_000])
        let before = try Self.plan(jobs)
        jobs.move(410, from: .cushion, to: .group("groceries"), in: "2026-02")
        let after = try Self.plan(jobs)
        #expect(after.left(.group("groceries")) == before.left(.group("groceries")) + 410)
        #expect(after.cushion == before.cushion - 410)
        #expect(after.withoutJob == before.withoutJob)
        // What it moved isn't pay that was given, so there's as much to give.
        #expect(after.toGive == before.toGive)
        #expect(after.withoutJob == after.toGive - after.given.total)
    }

    @Test func aGroupWithoutABudgetIsEverythingElse() throws {
        let library = Self.library([Self.line("2026-02-10", "s1", -40, .spending, "shopping")])
        var jobs = Self.started(library)
        #expect(try Self.plan(jobs, library).left(.everythingElse) == 30)
        // Once it's given something it has its own, from that month on.
        jobs["2026-02"] = JobAmounts([.group("shopping"): 100])
        let plan = try Self.plan(jobs, library)
        #expect(plan.left(.group("shopping")) == 60)
        #expect(plan.left(.everythingElse) == 70)
        #expect(Self.sum(plan) == plan.balance.amount)
    }

    @Test func oneOffsAndMoneyBackAddUpToo() throws {
        let library = Self.library([
            Self.line("2026-02-10", "gift", 5_000, .oneOff), Self.line("2026-02-11", "back", 60, .spending, "groceries"),
            Self.line("2026-02-12", "home", 200, .transfer, to: "broker"),
        ])
        var jobs = Self.started(library)
        jobs["2026-02"] = JobAmounts([.event("New car"): 700])
        let plan = try Self.plan(jobs, library, events: ["New car", "Roof"])
        #expect(plan.kept.map(\.target) == [.group("travel"), .account("broker"), .event("New car"), .event("Roof")])
        #expect(plan.left(.event("New car")) == 700)
        #expect(plan.withoutJob == 5_300)
        #expect(Self.sum(plan) == plan.balance.amount)
    }

    @Test func moreThanTheBudgetIsBeyondIt() throws {
        let jobs = Self.started()
        let plan = try Self.plan(jobs)
        var amounts = plan.proposal()
        #expect(plan.beyondBudget(amounts) == 0)
        amounts[.group("groceries")] += 70
        amounts[.group("travel")] += 25
        amounts[.cushion] += 300
        #expect(plan.beyondBudget(amounts) == 95)
        #expect(plan.left(.group("groceries"), giving: amounts) == 470)
    }

    @Test func whatUsuallyMovesIsInEveryMonth() {
        let library = Self.library()
        let months = Valuator(library: library).budgetMonths(["2026-01", "2026-02"], in: library)
        #expect(PayPlan.usualMoves(months) == JobAmounts([.account("broker"): 600]))
        let before = Valuator(library: library).budgetMonths(["2025-12", "2026-01"], in: library)
        #expect(PayPlan.usualMoves(before).isEmpty)
    }

    /// The card was paid after its last statement, so nothing is owed twice.
    @Test func aCardPaidSinceItsStatementIsntOwedTwice() {
        var library = Self.library()
        library.accounts["card"] = Account(id: "card", name: "Card", kind: .creditCard, currency: .eur, opened: "2020-01-01")
        library.upsert(Valuation(account: "card", date: "2025-12-31", balance: 0, source: .manual))
        library.upsert(Self.line("2026-01-12", "c1", -70, .spending, "groceries", of: "card"))
        library.upsert(Valuation(account: "card", date: "2026-01-31", balance: -70, source: .manual))
        let january = Valuator(library: library).budgetMonth("2026-01", in: library)
        #expect(Valuator(library: library).budgetBalance(of: january, in: library, on: "2026-01-31").amount == 3_100)
        library.upsert(Self.line("2026-02-06", "paid", -70, .transfer, to: "card"))
        library.upsert(Valuation(account: "conto", date: "2026-02-20", balance: 5_040, source: .manual))
        let valuator = Valuator(library: library)
        let february = valuator.budgetMonth("2026-02", in: library)
        #expect(february.cardsWaiting == ["card"])
        #expect(valuator.budgetBalance(of: february, in: library, on: "2026-02-28").amount == 5_040)
    }
}
