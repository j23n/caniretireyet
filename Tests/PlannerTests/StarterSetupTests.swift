import Foundation
import Model
@testable import Planner
import Testing
import TestSupport
import Tracker

/// First launch's starting estimates, its first plan and the lever on its answer.
struct StarterSetupTests {
    let today: CalendarDate = "2026-10-15"

    var answers: StarterAnswers {
        StarterAnswers(cash: d("18000"), investments: d("42000"), pension: d("31000"), pensionFromAge: 67,
                       home: d("250000"), mortgage: d("100000"), payPerMonth: d("3400"), spendingPerMonth: d("2600"),
                       statePensionPerMonth: d("1450"), statePensionFromAge: 67, retirementAge: nil,
                       investmentTax: d("0.26375"))
    }

    func emptyLibrary(country: CountryCode? = "DE") -> Library {
        Library(settings: LibrarySettings(baseCurrency: .eur, person: Person(birthDate: "1992-05-14"),
                                          taxResidence: country))
    }

    @Test func nothingYetIsAnEstimateOfZero() throws {
        var library = emptyLibrary()
        let ids = StarterSetup.addEstimates(StarterAnswers(cash: 0), to: &library, on: today)
        let cash = try #require(ids.first)
        #expect(ids.count == 1)
        #expect(library.valuations(for: cash).map(\.balance) == [0])
        for nothing in [StarterAnswers(investments: 0), StarterAnswers(pension: 0),
                        StarterAnswers(investments: 0, home: 200_000)] {
            var library = emptyLibrary()
            StarterSetup.addEstimates(nothing, to: &library, on: today)
            #expect(library.accounts.values.filter { $0.kind == .savings }.count == 1)
        }
        var some = emptyLibrary()
        #expect(StarterSetup.addEstimates(StarterAnswers(cash: 0, investments: 500), to: &some, on: today).count == 1)
    }

    /// The bank file's month in place of the guesses; spending in retirement
    /// that was set apart stays.
    @Test func aTypicalMonthReplacesTheGuesses() {
        var plan = PlanDocument(id: "base", name: "Base", retirement: PlanRetirement(age: .earliest),
                                spending: PlanSpending(working: 0, retired: 0))
        plan.setMonthly(payPerMonth: 3400, spendingPerMonth: 2600, asOf: today)
        let month = TypicalMonth(months: ["2026-09"], cameIn: d("3388.40"), spent: d("2214.60"))
        #expect(plan.differs(from: month))
        #expect(!plan.differs(from: TypicalMonth(months: ["2026-09"], cameIn: 3380, spent: 2650)))
        plan.setMonthly(from: month, asOf: today)
        #expect(plan.monthlyPay == 3390)
        #expect(plan.monthlySpending == 2210)
        #expect(plan.spending.retired == 26_520)
        plan.spending.retired = 20_000
        plan.work = []
        plan.setMonthly(from: TypicalMonth(months: ["2026-09"], cameIn: 900, spent: 2000), asOf: today)
        #expect(plan.spending.working == 24_000)
        #expect(plan.spending.retired == 20_000)
        #expect(plan.work.isEmpty)
    }

    @Test func eachAmountBecomesAnEstimateAccount() throws {
        var library = emptyLibrary()
        let ids = StarterSetup.addEstimates(answers, to: &library, on: today)
        #expect(ids.count == 5)
        let accounts = ids.compactMap { library.accounts[$0] }
        #expect(accounts.map(\.kind) == [.savings, .other, .pensionFund, .property, .mortgage])
        #expect(accounts.allSatisfy { $0.isStartingEstimate && $0.opened == today && $0.currency == .eur })
        #expect(accounts.allSatisfy { $0.country == "DE" && $0.name.hasSuffix("(estimate)") })
        let pension = try #require(accounts.first { $0.kind == .pensionFund })
        #expect(pension.availableFromAge == 67)
        #expect(pension.includedInPlan)
        let home = try #require(accounts.first { $0.kind == .property })
        #expect(!home.includedInPlan)
        #expect(home.includedInNetWorth)
        let mortgage = try #require(accounts.first { $0.kind == .mortgage })
        #expect(!mortgage.includedInPlan)
        #expect(mortgage.includedInNetWorth)
        #expect(library.valuations(for: mortgage.id).map(\.balance) == [d("-100000")])
        let investments = try #require(accounts.first { $0.kind == .other })
        #expect(investments.effectiveAssetClasses == .single(.equity))
        #expect(library.openStartingEstimates.count == 5)
        let values = ids.flatMap { library.valuations(for: $0) }
        #expect(values.compactMap(\.balance).reduce(0, +) == d("241000"))
        #expect(values.allSatisfy { $0.date == today })
    }

    /// A mortgage is entered as what's owed: negative is a mistake, and on
    /// its own it isn't something you have.
    /// *Type your balances*: the estimates become typed accounts of your
    /// own, named as you typed or without "(estimate)", the investments a
    /// brokerage recorded as a balance; their values stay, and the day's
    /// values are no longer only estimates'.
    @Test func estimatesBecomeTypedAccounts() throws {
        var library = emptyLibrary()
        let ids = StarterSetup.addEstimates(answers, to: &library, on: today)
        #expect(library.valuesAreStartingEstimates(on: today))
        let adopted = library.adoptStartingEstimates()
        #expect(Set(adopted) == Set(ids))
        #expect(library.openStartingEstimates.isEmpty)
        let accounts = ids.compactMap { library.accounts[$0] }
        #expect(accounts.map(\.name) == ["Cash and savings", "Investments", "Pension", "Home", "Mortgage"])
        #expect(accounts.map(\.kind) == [.savings, .brokerage, .pensionFund, .property, .mortgage])
        #expect(accounts.allSatisfy { $0.values == .typed && $0.acceptsTypedValues && $0.notes == nil })
        let investments = try #require(library.accounts[ids[1]])
        #expect(investments.valuation == .balance && investments.assetClasses == .single(.equity))
        #expect(investments.typedValuesRecordSaved)
        #expect(ids.allSatisfy { library.valuations(for: $0).count == 1 })
        #expect(!library.valuesAreStartingEstimates(on: today))
        #expect(library.adoptStartingEstimates().isEmpty)
    }

    /// A check-in confirms them one at a time.
    @Test func oneEstimateBecomesATypedAccount() {
        var library = emptyLibrary()
        let ids = StarterSetup.addEstimates(answers, to: &library, on: today)
        #expect(library.adoptStartingEstimates(only: [ids[0]]) == [ids[0]])
        #expect(Set(library.openStartingEstimates.map(\.id)) == Set(ids.dropFirst()))
    }

    /// The first number typed for an estimate at a check-in says that nothing
    /// moved, so Trends' money in and out stays on.
    @Test func anEstimatesFirstNumberKeepsTrendsOn() throws {
        var library = emptyLibrary()
        let ids = StarterSetup.addEstimates(answers, to: &library, on: today)
        let date: CalendarDate = "2026-10-31"
        let valuator = Valuator(library: library)
        let missing = valuator.missingNumbers(valuator.checkInGroups(on: date, in: library))
        for id in ids.prefix(3) {
            let number = try #require(missing.first { $0.account == id })
            #expect(number.asks == .worth)
            library.adoptStartingEstimates(only: [id])
            library.record(TypedNumber(worth: number.worth + 1000), for: number)
        }
        // Cash and investments are what Trends stands on.
        #expect(ids.prefix(2).allSatisfy { library.accounts[$0]?.typedValuesCountInTrends == true })
        #expect(library.accountsTurningOffTrends.isEmpty)
        #expect(library.valuations(for: ids[0]).last?.interest == 0)
        #expect(library.valuations(for: ids[1]).last?.saved == 0)
        #expect(library.valuations(for: ids[2]).last?.saved == 0)
    }

    @Test func aMortgageIsOwed() {
        #expect(StarterAnswers(home: d("200000"), mortgage: d("-1")).hasNegativeAmount)
        #expect(!StarterAnswers(mortgage: d("80000")).hasStartingAmounts)
        #expect(StarterAnswers(home: d("200000"), mortgage: d("80000")).hasStartingAmounts)
    }

    /// The mortgage is asked once the home has a value; without one, it's
    /// left out.
    @Test func aMortgageGoesWithAHome() {
        #expect(!StarterAnswers(mortgage: d("80000")).asksForMortgage)
        #expect(StarterAnswers(home: d("200000")).asksForMortgage)
        var library = emptyLibrary()
        let ids = StarterSetup.addEstimates(StarterAnswers(cash: d("5000"), home: 0, mortgage: d("80000")),
                                            to: &library, on: today)
        #expect(ids.compactMap { library.accounts[$0]?.kind } == [.savings])
    }

    /// Other debts are a loan, owed, in net worth but not the plan, whose
    /// spending pays it off; replaced by a real loan.
    @Test func otherDebtsAreALoanTheyPlanLeavesOut() throws {
        var library = emptyLibrary()
        let ids = StarterSetup.addEstimates(StarterAnswers(cash: d("5000"), otherDebts: d("12000")), to: &library,
                                            on: today)
        let loan = try #require(ids.compactMap { library.accounts[$0] }.first { $0.kind == .loan })
        #expect(loan.name == "Other debts (estimate)" && loan.isStartingEstimate)
        #expect(loan.includedInNetWorth && !loan.includedInPlan)
        #expect(library.valuations(for: loan.id).map(\.balance) == [d("-12000")])
        #expect(loan.kindsReplacingEstimate == [.loan])
        #expect(StarterAnswers(otherDebts: d("-1")).hasNegativeAmount)
        #expect(!StarterAnswers(otherDebts: d("12000")).hasStartingAmounts)
    }

    /// What's paid into the pension a month is a contribution into its
    /// estimate, on top of pay, so pay less spending still saves as much;
    /// a pot of nothing but what's paid in is an estimate of 0.
    @Test func paidIntoThePensionIsAContribution() async throws {
        var answers = answers
        answers.pensionPerMonth = d("300")
        var library = emptyLibrary()
        StarterSetup.addEstimates(answers, to: &library, on: today)
        var plan = Sample.plan(retire: .earliest, endAge: 90, retired: "0", runs: 50)
        StarterSetup.complete(&plan, with: answers, asOf: today)
        StarterSetup.addPensionContribution(answers, to: &plan, in: library)
        let pot = try #require(library.openStartingEstimates.first { $0.kind == .pensionFund })
        #expect(plan.contributions == [PlanContribution(account: pot.id, perYear: d("3600"), onTopOfPay: true)])
        // The pay stays what reaches the bank account: 3,400 a month.
        #expect(plan.work.map(\.netIncome) == [d("40800")])
        #expect(plan.spending.working == d("31200"))
        let result = try await Planner.run(plan: plan, library: library,
                                           options: PlannerOptions(maxRetirementAge: 70,
                                                                   solveSustainableSpending: false))
        #expect(!result.issues.contains { $0.code == "planner.contributionOutsidePlan" })
        // A whole working year saves the pay less spending, and the pension's 3,600 on top.
        let year = try #require(result.expectedPath.years.first { $0.fraction == 1 && $0.workingShare == 1 })
        #expect(close(year.savings, 40_800 - 31_200 + 3_600))
        #expect(year.income.map(\.amount).reduce(0, +) == 44_400)

        var empty = emptyLibrary()
        let ids = StarterSetup.addEstimates(StarterAnswers(cash: d("5000"), pensionFromAge: 60, pensionPerMonth: d("200")),
                                            to: &empty, on: today)
        let started = try #require(ids.compactMap { empty.accounts[$0] }.first { $0.kind == .pensionFund })
        #expect(started.availableFromAge == 60)
        #expect(empty.valuations(for: started.id).map(\.balance) == [0])
        #expect(StarterAnswers(pensionPerMonth: d("200")).asksForPensionAge)
        #expect(!StarterAnswers(pension: 0).asksForPensionAge)
        #expect(StarterAnswers(pensionPerMonth: d("-1")).hasNegativeAmount)
    }

    /// Replacing the pension's estimate hands its contribution to the real
    /// pension, whether the estimate is closed or removed.
    @Test func replacingThePensionHandsOverItsContribution() throws {
        for (opened, expected) in [(CalendarDate("2026-11-30"), "close"), (CalendarDate("2026-01-31"), "remove")] {
            var answers = answers
            answers.pensionPerMonth = d("500")
            var library = emptyLibrary()
            StarterSetup.addEstimates(answers, to: &library, on: today)
            var plan = Sample.plan(retire: .earliest, endAge: 90, retired: "0")
            StarterSetup.addPensionContribution(answers, to: &plan, in: library)
            library.plans[plan.id] = plan
            library.accounts["fondo"] = Account(id: "fondo", name: "Fondo", kind: .pensionFund, currency: .eur,
                                                opened: opened)
            library.accounts["tfr"] = Account(id: "tfr", name: "A TFR", kind: .tfr, currency: .eur, opened: opened)
            for id: AccountID in ["fondo", "tfr"] {
                library.upsert(Valuation(account: id, date: opened, balance: d("40000")))
            }
            let pot = try #require(library.openStartingEstimates.first { $0.kind == .pensionFund })
            let replacement = try #require(library.replacement(of: pot))
            #expect(expected == (replacement == .remove ? "remove" : "close"))
            library.handOverContributions(of: pot, replacement: replacement)
            #expect(library.plans[plan.id]?.contributions.map(\.account) == ["fondo"])
        }
    }

    @Test func nothingPaidInAddsNoContribution() {
        var library = emptyLibrary()
        StarterSetup.addEstimates(answers, to: &library, on: today)
        var plan = Sample.plan(retire: .earliest, endAge: 90, retired: "0")
        let before = plan
        StarterSetup.addPensionContribution(answers, to: &plan, in: library)
        #expect(plan == before)
    }

    @Test func amountsOfZeroOrNothingGetNoAccount() {
        var library = emptyLibrary()
        let ids = StarterSetup.addEstimates(StarterAnswers(cash: d("5000"), investments: 0, pension: nil),
                                            to: &library, on: today)
        #expect(ids.count == 1)
        #expect(library.accounts.count == 1)
    }

    @Test func idsAvoidAccountsThatExistOrDidNotLoad() {
        var library = emptyLibrary()
        let first = StarterSetup.addEstimates(StarterAnswers(cash: d("1")), to: &library, on: today)
        let taken = AccountID.make(from: "Investments (estimate)", existing: [AccountID]())
        let second = StarterSetup.addEstimates(StarterAnswers(cash: d("2"), investments: d("3")), to: &library,
                                               on: today, taken: [taken])
        #expect(Set(first + second).count == 3)
        #expect(!second.contains(taken))
        #expect(library.accounts.count == 3)
    }

    @Test func closedEstimatesAreNoLongerOpen() throws {
        var library = emptyLibrary()
        let ids = StarterSetup.addEstimates(answers, to: &library, on: today)
        let id = try #require(ids.first)
        library.accounts[id]?.closed = today
        #expect(library.openStartingEstimates.count == 4)
        #expect(!library.openStartingEstimates.contains { $0.id == id })
    }

    @Test func completeSetsWorkSpendingPensionAndTax() {
        var plan = Sample.plan(retire: .earliest, endAge: 90, working: "30000", retired: "30000")
        StarterSetup.complete(&plan, with: answers, asOf: today)
        #expect(plan.spending.working == d("31200"))
        #expect(plan.spending.retired == d("31200"))
        #expect(plan.work == [WorkPhase(from: "2026-01-01", until: .retirement, netIncome: d("40800"),
                                       netIncomeYear: 2026)])
        #expect(plan.pensions == [PlanPension(name: "State pension", fromAge: 67, perYear: d("17400"))])
        #expect(plan.tax.investmentRate == d("0.26375"))
        #expect(plan.retirement.age == .earliest)
    }

    @Test func spendingInRetirementCanDiffer() {
        var plan = Sample.plan(retire: .earliest, endAge: 90, working: "30000", retired: "30000")
        var answers = answers
        answers.retiredSpendingPerMonth = d("2000")
        StarterSetup.complete(&plan, with: answers, asOf: today)
        #expect(plan.spending.working == d("31200"))
        #expect(plan.spending.retired == d("24000"))
        #expect(StarterAnswers(retiredSpendingPerMonth: d("-1")).hasNegativeAmount)
    }

    @Test func completeKeepsThePlanWithoutAnswers() {
        let base = Sample.plan(retire: .earliest, endAge: 90, working: "30000", retired: "30000",
                               pensions: [PlanPension(fromAge: 65, perYear: 1000)], investmentRate: "0.2")
        var plan = base
        StarterSetup.complete(&plan, with: StarterAnswers(statePensionPerMonth: d("500")), asOf: today)
        #expect(plan == base)
        StarterSetup.complete(&plan, with: StarterAnswers(retirementAge: 60), asOf: today)
        #expect(plan.retirement.age == .age(60))
    }

    @Test func leverIsATenthOfPayToTwoFigures() {
        #expect(StarterSetup.leverStep(for: answers) == 340)
        #expect(StarterSetup.leverStep(for: StarterAnswers(payPerMonth: d("4321"), spendingPerMonth: d("3000")))
            == 430)
        #expect(StarterSetup.leverStep(for: StarterAnswers(spendingPerMonth: d("2600"))) == 260)
        #expect(StarterSetup.leverStep(for: StarterAnswers(payPerMonth: d("50"), spendingPerMonth: d("40"))) == 10)
        #expect(StarterSetup.leverStep(for: StarterAnswers(payPerMonth: d("3000"), spendingPerMonth: d("100")))
            == nil)
        #expect(StarterSetup.leverStep(for: StarterAnswers()) == nil)
    }

    @Test func roundsToTwoFigures() {
        #expect(StarterSetup.roundedToTwoFigures(d("42")) == 42)
        #expect(StarterSetup.roundedToTwoFigures(d("1234")) == 1200)
        #expect(StarterSetup.roundedToTwoFigures(d("1250")) == 1300)
        #expect(StarterSetup.roundedToTwoFigures(d("98765")) == 99000)
        #expect(StarterSetup.roundedToTwoFigures(d("49.5")) == 50)
        #expect(StarterSetup.roundedToTwoFigures(d("12345678901234567890123")) == d("12000000000000000000000"))
    }

    @Test func savingMoreSpendsLessWhileWorking() {
        let plan = Sample.plan(retire: .earliest, endAge: 90, working: "30000", retired: "30000")
        let more = StarterSetup.savingMore(plan, perMonth: 300)
        #expect(more.spending.working == d("26400"))
        #expect(more.spending.retired == d("30000"))
        #expect(StarterSetup.savingMore(plan, perMonth: 5000).spending.working == 0)
    }

    @Test func theEstimatesAnswerAndTheLeverRetiresSooner() async throws {
        var library = emptyLibrary()
        StarterSetup.addEstimates(answers, to: &library, on: today)
        var plan = Sample.plan(retire: .earliest, endAge: 90, retired: "0", runs: 200)
        StarterSetup.complete(&plan, with: answers, asOf: today)
        let options = PlannerOptions(maxRetirementAge: 70, solveSustainableSpending: false)
        let result = try await Planner.run(plan: plan, library: library, options: options)
        let earliest = try #require(result.answer.earliestAge)
        let step = try #require(StarterSetup.leverStep(for: answers))
        let sooner = try await Planner.run(plan: StarterSetup.savingMore(plan, perMonth: step), library: library,
                                           options: options)
        let soonerAge = try #require(sooner.answer.earliestAge)
        #expect(soonerAge < earliest)

        // A rough amount has no purchase cost to record, also once it's an
        // account of your own; the first balance you type in it has.
        #expect(!result.issues.contains { $0.code == "planner.unknownCostBasis" })
        library.adoptStartingEstimates()
        let adopted = try await Planner.run(plan: plan, library: library, options: options)
        #expect(!adopted.issues.contains { $0.code == "planner.unknownCostBasis" })
        let investments = try #require(library.accounts.values.first { $0.kind == .brokerage })
        library.upsert(Valuation(account: investments.id, date: today, balance: 51_000))
        let typed = try await Planner.run(plan: plan, library: library, options: options)
        #expect(typed.issues.contains { $0.code == "planner.unknownCostBasis" })
    }

    /// A library with the estimates of ``answers`` on `today`, and a real
    /// current account valued from `from`.
    func libraryWithCurrentAccount(from: CalendarDate) -> (Library, [AccountID]) {
        var library = emptyLibrary()
        let ids = StarterSetup.addEstimates(answers, to: &library, on: today)
        library.accounts["girokonto"] = Account(id: "girokonto", name: "Girokonto", kind: .cash, currency: .eur,
                                                opened: from)
        library.upsert(Valuation(account: "girokonto", date: from, balance: d("4000")))
        library.upsert(Valuation(account: "girokonto", date: from.adding(days: 20), balance: d("4200")))
        return (library, ids)
    }

    @Test func realAccountsOfTheRightKindReplaceAnEstimate() throws {
        let (library, _) = libraryWithCurrentAccount(from: "2026-11-01")
        let cash = try #require(library.openStartingEstimates.first { $0.kind == .savings })
        #expect(library.accountsReplacing(cash).map(\.id) == ["girokonto"])
        #expect(library.replacement(of: cash) == .close(on: "2026-10-31", successor: "girokonto"))
        let pension = try #require(library.openStartingEstimates.first { $0.kind == .pensionFund })
        #expect(library.accountsReplacing(pension).isEmpty)
        #expect(library.replacement(of: pension) == nil)
    }

    @Test func aBrokersTradesReplaceTheInvestmentsOnceTheyHoldEnough() throws {
        var library = emptyLibrary()
        StarterSetup.addEstimates(StarterAnswers(investments: d("60000")), to: &library, on: today)
        let estimate = try #require(library.openStartingEstimates.first), before = library
        library.accounts["broker"] = Account(id: "broker", name: "Broker", kind: .brokerage, currency: .eur, opened: "2026-01-10")
        library.upsert(Trade(account: "broker", date: "2026-01-10", id: "a", type: .deposit, amount: d("1000")))
        #expect(library.replacement(of: estimate) == .remove)
        #expect(library.remainder(of: estimate, since: before, on: today) == d("59000"))
        library.upsert(Trade(account: "broker", date: "2026-01-11", id: "b", type: .deposit, amount: d("40000")))
        #expect(library.remainder(of: estimate, since: before, on: today) == 0)
        // Nothing has a price yet, so what it cost counts.
        library.upsert(Trade(account: "broker", date: "2026-01-12", id: "c", type: .buy, instrument: "fund", quantity: 10,
                             price: 4000, currency: .eur))
        #expect(library.remainder(of: estimate, since: before, on: today) == 0)
    }

    @Test func theRestOfAnEstimateStaysUntilItsOtherAccountsCome() throws {
        func add(_ id: AccountID, _ balance: String, to library: inout Library) {
            library.accounts[id] = Account(id: id, name: id.rawValue, kind: .cash, currency: .eur, opened: "2026-01-01")
            library.upsert(Valuation(account: id, date: "2026-01-31", balance: d(balance)))
        }
        func total(_ library: Library) -> Decimal? { Valuator(library: library).netWorth(on: today).total }
        var library = emptyLibrary()
        StarterSetup.addEstimates(StarterAnswers(cash: d("40000")), to: &library, on: today)
        let estimate = try #require(library.openStartingEstimates.first)
        var before = library
        add("one", "16000", to: &library)
        let rest = try #require(library.remainder(of: estimate, since: before, on: today))
        #expect(rest == d("24000"))
        library.lower(estimate, to: rest, since: before)
        #expect(total(library) == d("40000"))
        #expect(library.valuations(for: estimate.id).count == 1)
        // The same accounts say nothing new of it.
        #expect(library.remainder(of: estimate, since: library, on: today) == nil)

        before = library
        add("two", "2000", to: &library)
        #expect(library.remainder(of: estimate, since: before, on: today) == d("22000"))
        add("two", "9000", to: &library)
        #expect(library.remainder(of: estimate, since: before, on: today) == 0)
    }

    @Test func eachAccountLowersAnEstimateFromItsOwnFirstDay() throws {
        func add(_ id: AccountID, _ balance: String, from date: CalendarDate, to library: inout Library) throws {
            let before = library
            library.accounts[id] = Account(id: id, name: id.rawValue, kind: .cash, currency: .eur, opened: "2026-01-01")
            library.upsert(Valuation(account: id, date: date, balance: d(balance)))
            let estimate = try #require(library.openStartingEstimates.first)
            let rest = try #require(library.remainder(of: estimate, since: before, on: "2027-06-01"))
            library.lower(estimate, to: rest, since: before)
        }
        var library = emptyLibrary()
        let ids = StarterSetup.addEstimates(StarterAnswers(cash: d("40000")), to: &library, on: today)
        try add("one", "10000", from: "2027-03-01", to: &library)
        try add("two", "5000", from: "2027-01-01", to: &library)
        let estimate = try #require(ids.first)
        #expect(library.valuations(for: estimate).map(\.date) == [today, "2027-01-01", "2027-03-01"])
        #expect(library.valuations(for: estimate).map(\.balance) == [d("40000"), d("35000"), d("25000")])
    }

    @Test func historyFromBeforeTheEstimateRemovesIt() throws {
        let (library, _) = libraryWithCurrentAccount(from: "2026-01-31")
        let cash = try #require(library.openStartingEstimates.first { $0.kind == .savings })
        #expect(library.replacement(of: cash) == .remove)
    }

    @Test func theSuccessorIsOfTheEstimatesOwnKind() throws {
        var library = emptyLibrary()
        StarterSetup.addEstimates(StarterAnswers(home: d("200000"), mortgage: d("80000")), to: &library, on: today)
        for (id, kind) in [("mortgage", AccountKind.mortgage), ("home", .property)] {
            library.accounts[AccountID(id)] = Account(id: AccountID(id), name: id, kind: kind, currency: .eur,
                                                      opened: "2026-11-30")
            library.upsert(Valuation(account: AccountID(id), date: "2026-11-30", balance: d("1")))
        }
        let home = try #require(library.openStartingEstimates.first { $0.kind == .property })
        #expect(library.accountsReplacing(home).map(\.id) == ["home"])
        #expect(library.replacement(of: home) == .close(on: "2026-11-29", successor: "home"))
        let mortgage = try #require(library.openStartingEstimates.first { $0.kind == .mortgage })
        #expect(library.accountsReplacing(mortgage).map(\.id) == ["mortgage"])
        #expect(library.replacement(of: mortgage) == .close(on: "2026-11-29", successor: "mortgage"))
    }

    @Test func aSketchIsOnlyEstimates() {
        var (library, _) = libraryWithCurrentAccount(from: "2026-11-01")
        #expect(library.valuesAreStartingEstimates(on: today))
        #expect(!library.valuesAreStartingEstimates(on: "2026-11-01"))
        #expect(!library.valuesAreStartingEstimates(on: "2026-10-14"))
        library.upsert(Valuation(account: "girokonto", date: today, balance: d("1")))
        #expect(!library.valuesAreStartingEstimates(on: today))
    }

    @Test func countryDefaults() {
        #expect(CountryDefaults.currency(for: "DE") == .eur)
        #expect(CountryDefaults.currency(for: "GB") == .gbp)
        #expect(CountryDefaults.currency(for: "ZZ") == nil)
        #expect(CountryDefaults.statePensionAge(for: "DE") == 67)
        #expect(CountryDefaults.statePensionAge(for: "FR") == 64)
        #expect(CountryDefaults.statePensionAge(for: nil) == 67)
        #expect(CountryDefaults.pensionPotAge(for: "GB") == 57)
        #expect(CountryDefaults.pensionPotAge(for: "AT") == 65)
        #expect(CountryDefaults.investmentTax(for: "DE") == d("0.26375"))
        #expect(CountryDefaults.investmentTax(for: "NL") == nil)
        #expect(CountryDefaults.statePensionName(for: "US") == "Social Security")
        #expect(CountryDefaults.statePensionSource(for: "DE") == "your Renteninformation")
    }
}
