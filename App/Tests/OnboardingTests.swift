import Foundation
import Model
import Planner
import Testing
@testable import CanIRetireYet

/// First launch's order and words, the starting estimates it leaves, and
/// the answer after an import (UI.md, "Empty states and first launch",
/// "Today", "Import").
struct OnboardingTests {
    private let english = Locale(identifier: "en_US")

    // MARK: The tour

    @Test func theAnswerComesBeforeTheFiles() {
        #expect(OnboardingStep.allCases == [.welcome, .you, .money, .later, .answer, .records, .keepUp, .notes])
        #expect(OnboardingStep.allCases.filter(\.comesAfterCreating) == [.answer, .records, .keepUp, .notes])
        #expect(OnboardingStep.later.next == .answer)
        #expect(OnboardingStep.notes.next == nil)
    }

    @Test func eachStepFollowsTheOneBefore() {
        #expect(OnboardingStep.welcome.previous == nil)
        #expect(OnboardingStep.you.previous == .welcome)
        #expect(OnboardingStep.answer.previous == .later)
        #expect(OnboardingStep.records.previous == .answer)
        #expect(OnboardingStep.keepUp.previous == .records)
    }

    /// *Back* from the answer goes to the questions while the library holds
    /// just what the tour added, and *See My Answer* then replaces it.
    @MainActor
    @Test func backFromTheAnswerReplacesWhatTheTourAdded() async throws {
        let model = AppModel.preview(Library(settings: LibrarySettings()), defaults: "onboarding-back-tests")
        let tour = model.onboarding
        tour.currency = model.library.library.settings.baseCurrency
        tour.age = 40
        tour.answers.cash = 10_000
        tour.answers.spendingPerMonth = 2_000
        tour.step = .later
        await tour.seeAnswer(library: model.library, plans: model.plans, navigation: model.navigation,
                             preferences: model.preferences)
        #expect(tour.step == .answer)
        let first = try #require(tour.tourRecords)
        #expect(first.estimates.count == 1)
        #expect(tour.previousStep(in: model.library.library, answerIsRunning: false) == .later)
        #expect(tour.previousStep(in: model.library.library, answerIsRunning: true) == nil)

        tour.step = .later
        tour.answers.cash = 25_000
        tour.answers.investments = 5_000
        tour.age = 41
        tour.currency = tour.currency == "USD" ? "EUR" : "USD"
        await tour.seeAnswer(library: model.library, plans: model.plans, navigation: model.navigation,
                             preferences: model.preferences)
        let second = try #require(tour.tourRecords)
        let library = model.library.library
        #expect(!tour.openedExistingLibrary)
        #expect(second.plan == first.plan)
        #expect(second.estimates.count == 2)
        #expect(Set(library.accounts.keys) == Set(second.estimates))
        #expect(Set(library.plans.keys) == Set(second.plan.map { [$0] } ?? []))
        #expect(library.settings.mainPlan == second.plan)
        #expect(library.settings.baseCurrency == tour.currency)
        #expect(library.settings.person?.birthDate == tour.birthCalendarDate)
        #expect(library.accounts.values.allSatisfy { $0.currency == tour.currency })
        #expect(Set(library.months.values.flatMap(\.valuations)) == second.values)
    }

    /// Once something else is in the library, such as an imported account,
    /// the answer has no *Back*.
    @MainActor
    @Test func anImportEndsBackFromTheAnswer() async throws {
        let model = AppModel.preview(Library(settings: LibrarySettings()), defaults: "onboarding-import-tests")
        let tour = model.onboarding
        tour.currency = model.library.library.settings.baseCurrency
        tour.age = 40
        tour.answers.cash = 10_000
        tour.answers.spendingPerMonth = 2_000
        tour.step = .later
        await tour.seeAnswer(library: model.library, plans: model.plans, navigation: model.navigation,
                             preferences: model.preferences)
        let records = try #require(tour.tourRecords)
        #expect(tour.previousStep(in: model.library.library, answerIsRunning: false) == .later)

        var newAccount = model.library.library
        newAccount.accounts["bank"] = Account(id: "bank", name: "Bank", kind: .cash, currency: tour.currency,
                                              opened: "2026-01-01")
        #expect(tour.previousStep(in: newAccount, answerIsRunning: false) == nil)

        // The starter spreadsheet's columns match the estimates by name, so
        // its values land in them.
        var intoEstimate = model.library.library
        let estimate = try #require(records.estimates.first)
        intoEstimate.upsert(Valuation(account: estimate, date: "2026-11-30", balance: 12_000, source: .manual))
        #expect(tour.previousStep(in: intoEstimate, answerIsRunning: false) == nil)
    }

    @Test func everyStepAfterTheWelcomeIsNumbered() {
        #expect(OnboardingStep.allCases.compactMap(\.number) == [1, 2, 3, 4, 5, 6, 7])
        #expect(OnboardingStep.count == 7)
        #expect(OnboardingStep.welcome.number == nil)
        #expect(OnboardingStep.keepUp.number == 6)
        #expect(OnboardingStep.notes.number == 7)
    }

    /// *Keep your answer up to date* starts on typing your balances, and
    /// suggests each estimate's name without "(estimate)", the investments
    /// by what they become.
    @MainActor
    @Test func keepingUpStartsOnTypingWithTheEstimatesNamed() {
        let model = OnboardingModel(locale: english)
        #expect(model.keepUp == .type)
        let cash = Account(id: "cash-and-savings-estimate", name: "Cash and savings (estimate)", kind: .savings,
                           currency: .eur, opened: "2026-10-15", tags: [Account.startingEstimateTag])
        let investments = Account(id: "investments-estimate", name: "Investments (estimate)", kind: .other,
                                  currency: .eur, opened: "2026-10-15", tags: [Account.startingEstimateTag])
        #expect(OnboardingKeepUpText.suggestedName(cash) == "Cash and savings")
        #expect(OnboardingKeepUpText.kindName(cash) == "Savings")
        #expect(OnboardingKeepUpText.kindName(investments) == "Investments")
    }

    /// Typing your balances makes the estimates accounts of your own, with
    /// a backup; the tour's records are what it added.
    @MainActor
    @Test func typingYourBalancesMakesTheEstimatesYourAccounts() async throws {
        let model = AppModel.preview(Library(settings: LibrarySettings()), defaults: "onboarding-keep-up-tests")
        let tour = model.onboarding
        tour.currency = model.library.library.settings.baseCurrency
        tour.age = 40
        tour.answers.cash = 10_000
        tour.answers.investments = 20_000
        tour.answers.spendingPerMonth = 2_000
        tour.step = .later
        await tour.seeAnswer(library: model.library, plans: model.plans, navigation: model.navigation,
                             preferences: model.preferences)
        let estimates = model.library.library.openStartingEstimates
        #expect(estimates.count == 2)
        let cash = try #require(estimates.first { $0.kind == .savings })
        try await model.library.adoptStartingEstimates(names: [cash.id: "Conto"])
        #expect(model.library.library.openStartingEstimates.isEmpty)
        #expect(model.library.library.accounts[cash.id]?.name == "Conto")
        #expect(model.library.library.accounts.values.allSatisfy { $0.values == .typed })
    }

    /// The answer is an age, so *About you* doesn't go on without one;
    /// the picker starts unset.
    @MainActor
    @Test func aboutYouWaitsForAnAge() {
        let model = OnboardingModel(locale: english)
        model.step = .you
        #expect(model.age == nil)
        #expect(!model.canContinue)
        model.age = 40
        #expect(model.canContinue)
        #expect(model.currentAge == 40)
    }

    /// The age chosen is saved as a birth date half a year past the last
    /// birthday, so it gives back the same age.
    @Test func anAgeBecomesABirthDate() {
        for today: CalendarDate in ["2026-10-17", "2026-08-31", "2028-02-29", "2026-01-01"] {
            for age in [18, 40, 100] {
                let birth = YouSettings.birthDate(forAge: age, today: today)
                #expect(birth.wholeYears(to: today) == age)
                #expect(birth.wholeYears(to: today.adding(months: 5)) == age)
            }
        }
        #expect(YouSettings.birthDate(forAge: 40, today: "2026-10-17") == "1986-04-17")
    }

    @MainActor
    @Test func aNegativeAmountKeepsTheMoneyStepFromGoingOn() {
        let model = OnboardingModel(locale: english)
        model.step = .money
        #expect(model.canContinue)
        model.answers.cash = -1
        #expect(!model.canContinue)
    }

    /// Without a birth date the answer step asks for one, so the tour
    /// doesn't start a run the planner would refuse.
    @MainActor
    @Test func theAnswerWaitsForABirthDate() throws {
        var library = Library(settings: LibrarySettings())
        StarterSetup.addEstimates(StarterAnswers(cash: 10_000), to: &library, on: "2026-10-15")
        let plan = try #require(PlanEditing.starterPlan(
            id: "base-case", name: PlanEditing.starterPlanName, library: library, asOf: "2026-10-15",
            payPerMonth: nil, spendingPerMonth: 2_000))
        library.plans[plan.id] = plan
        library.settings.mainPlan = plan.id
        let model = AppModel.preview(library, defaults: "onboarding-tests")
        model.onboarding.startAnswer(library: model.library, plans: model.plans)
        #expect(!model.onboarding.startedAnswer)
        #expect(model.plans.checkInAnswer == nil)
    }

    // MARK: Words

    @Test func theRevealIsTheLastMondayAtWork() {
        let british = Locale(identifier: "en_GB")
        let answer = RetirementAnswer(confidence: 0.9, earliestAge: 64, earliestDate: "2052-05-16")
        #expect(OnboardingText.revealLead(answer) == "Your last Monday at work could be")
        #expect(OnboardingText.revealTitle(answer, locale: british) == "13 May 2052")
        #expect(OnboardingText.revealTitle(RetirementAnswer(confidence: 0.9, canRetireNow: true)) == "Yes.")
        #expect(OnboardingText.revealTitle(RetirementAnswer(confidence: 0.9, earliestAge: 58)) == "Not yet.")
        #expect(OnboardingText.revealLead(RetirementAnswer(confidence: 0.9, earliestAge: 58)) == "Your first answer")
    }

    @Test func theRevealLineSaysTheAgeAndHowSure() {
        #expect(OnboardingText.revealLine(RetirementAnswer(confidence: 0.9, earliestAge: 58))
            == "At 58, in 9 of 10 futures.")
        #expect(OnboardingText.revealLine(RetirementAnswer(confidence: 0.9, canRetireNow: true))
            == "You could retire today, in at least 9 of 10 futures.")
        #expect(OnboardingText.revealLine(RetirementAnswer(confidence: 0.9))
            == "No age works in 9 of 10 futures yet.")
    }

    @Test func theAnswerIsTheDayThePlanScreenShows() throws {
        let answer = RetirementAnswer(confidence: 0.9, earliestAge: 52, earliestDate: "2050-06-22",
                                      earliestMonday: "2050-04-18")
        let day = StopDayShown(answer).title(locale: english)
        #expect(day != nil && OnboardingText.revealTitle(answer, locale: english) == day)
        #expect(OnboardingText.revealLine(answer) == "At 51, in 9 of 10 futures.")
    }

    @Test func theLeverSaysTheYearItWouldMakeIt() {
        let lever = OnboardingText.leverSentence(perMonth: 340, years: 2, lastMonday: "2052-05-13", currency: "EUR",
                                                 locale: english)
        #expect(lever.text.hasPrefix("Saving "))
        #expect(lever.text.hasSuffix(" more a month would make it 2050."))
        #expect(OnboardingText.leverSentence(perMonth: 340, years: 1, lastMonday: nil, currency: "EUR",
                                             locale: english).text.hasSuffix("would make it a year sooner."))
    }

    @Test func sharesOfPayAreWordsWhenClose() {
        #expect(OnboardingText.share(0.5, locale: english) == "half")
        #expect(OnboardingText.share(0.34, locale: english) == "a third")
        #expect(OnboardingText.share(0.25, locale: english) == "a quarter")
        #expect(OnboardingText.share(0.38, locale: english) == "38%")
    }

    @Test func theSavingLineFollowsPayAndSpending() throws {
        #expect(OnboardingText.savingLine(StarterAnswers(payPerMonth: 3_000), currency: .eur, locale: english) == nil)
        let saving = try #require(OnboardingText.savingLine(
            StarterAnswers(payPerMonth: 3_000, spendingPerMonth: 2_000), currency: .eur, locale: english))
        #expect(saving.parts.first == .words("You save about "))
        #expect(saving.parts.last == .words(" a month, a third of your pay."))
        #expect(saving.hasAmounts)
        let even = try #require(OnboardingText.savingLine(
            StarterAnswers(payPerMonth: 3_000, spendingPerMonth: 3_000), currency: .eur, locale: english))
        #expect(even.text == "You spend all you take home.")
        let short = try #require(OnboardingText.savingLine(
            StarterAnswers(payPerMonth: 3_000, spendingPerMonth: 3_300), currency: .eur, locale: english))
        #expect(short.parts.first == .words("You spend about "))
    }

    // MARK: Once you've stopped working

    @MainActor
    @Test func stoppingWorkDropsPayAndRetiresToday() {
        let model = OnboardingModel(locale: english)
        model.age = 70
        model.answers.payPerMonth = 3_000
        model.answers.spendingPerMonth = 2_500
        model.answers.retiredSpendingPerMonth = 2_000
        model.answers.pensionPerMonth = 300
        model.hasStoppedWorking = true
        let final = model.finalAnswers
        #expect(final.payPerMonth == nil)
        #expect(final.pensionPerMonth == nil)
        #expect(final.retiredSpendingPerMonth == nil)
        #expect(final.spendingPerMonth == 2_500)
        #expect(final.retirementAge == model.currentAge)
        model.hasStoppedWorking = false
        #expect(model.finalAnswers.payPerMonth == 3_000)
        #expect(model.finalAnswers.retirementAge == nil)
    }

    @Test func theRetiredAnswerSaysWhetherTheMoneyLasts() {
        let lasts = RetirementAnswer(confidence: 0.9, targetAge: 70, successAtTarget: 0.93, canRetireNow: true)
        #expect(OnboardingText.retiredTitle(lasts) == "Yes.")
        #expect(OnboardingText.retiredLine(lasts, endAge: 95)
            == "Your money lasts to 95 in at least 9 of 10 futures.")
        let short = RetirementAnswer(confidence: 0.9, targetAge: 70, successAtTarget: 0.78)
        #expect(OnboardingText.retiredTitle(short) == "Not quite.")
        #expect(OnboardingText.retiredLine(short, endAge: 95)
            == "Your money lasts to 95 in 7 of 10 futures. Your plan aims for 9 of 10.")
        let none = RetirementAnswer(confidence: 0.9, targetAge: 70, successAtTarget: 0.04)
        #expect(OnboardingText.retiredLine(none, endAge: 95)
            == "Your money lasts to 95 in fewer than 1 of 10 futures. Your plan aims for 9 of 10.")
    }

    /// Other debts and what's paid into a pension can't be negative, and
    /// the quick estimate pays the pension in as the plan will.
    @MainActor
    @Test func otherDebtsAndPensionPaidIn() throws {
        let model = OnboardingModel(locale: english)
        model.step = .money
        model.age = 40
        model.answers.cash = 10_000
        model.answers.payPerMonth = 3_000
        model.answers.spendingPerMonth = 2_000
        model.answers.otherDebts = -1
        #expect(!model.canContinue)
        model.answers.otherDebts = 8_000
        model.answers.pensionPerMonth = -1
        #expect(!model.canContinue)
        model.answers.pensionPerMonth = 250
        #expect(model.canContinue)
        let request = try #require(model.estimateRequest(today: "2026-10-20"))
        #expect(request.plan.contributions.map(\.perYear) == [3_000])
        #expect(request.plan.contributions.map(\.isPaidOnTopOfPay) == [true])
        #expect(request.plan.work.map(\.netIncome) == [36_000])
        #expect(request.library.accounts.values.map(\.kind).sorted { $0.rawValue < $1.rawValue }
            == [.loan, .pensionFund, .savings])
    }

    /// A hidden field's negative amount doesn't hold the tour up.
    @MainActor
    @Test func hiddenFieldsDontBlockContinuing() {
        let model = OnboardingModel(locale: english)
        model.step = .money
        model.answers.payPerMonth = -500
        #expect(!model.canContinue)
        model.hasStoppedWorking = true
        #expect(model.canContinue)
        // Spending in retirement is the next step's.
        model.hasStoppedWorking = false
        model.answers.payPerMonth = nil
        model.answers.retiredSpendingPerMonth = -500
        #expect(model.canContinue)
        model.step = .later
        #expect(!model.canContinue)
        // A mortgage without a home is left out.
        model.step = .money
        model.answers.mortgage = -1_000
        #expect(model.canContinue)
        model.answers.home = 300_000
        #expect(!model.canContinue)
    }

    @Test func theEstimateSaysWhetherTheMoneyLastsOnceRetired() {
        let lasts = RetirementAnswer(confidence: 0.9, targetAge: 70, successAtTarget: 0.95, canRetireNow: true)
        let short = RetirementAnswer(confidence: 0.9, earliestAge: 75, targetAge: 70, successAtTarget: 0.6)
        #expect(OnboardingEstimatePanel.title(lasts, hasStoppedWorking: true) == "Your money lasts")
        #expect(OnboardingEstimatePanel.title(short, hasStoppedWorking: true) == "Your money runs short")
        #expect(OnboardingEstimatePanel.title(short) == "You could retire at 75")
    }

    @Test func theRetiredAnswerSaysWhatYouCouldSpend() throws {
        let answer = RetirementAnswer(confidence: 0.9, sustainableSpending: 27_650)
        let line = try #require(OnboardingText.retiredSpendingLine(answer, currency: .eur, locale: english))
        #expect(line.parts.first == .words("Spending up to "))
        #expect(line.parts.last == .words(" a month lasts in 9 of 10 futures."))
        #expect(OnboardingText.retiredSpendingLine(RetirementAnswer(confidence: 0.9), currency: .eur) == nil)
    }

    // MARK: The starting estimates

    private func library(pension: Decimal? = 20_000, home: Decimal? = 300_000,
                         mortgage: Decimal? = nil) -> Library {
        var library = Library(settings: LibrarySettings())
        StarterSetup.addEstimates(StarterAnswers(cash: 10_000, pension: pension, home: home, mortgage: mortgage),
                                  to: &library, on: "2026-10-15")
        return library
    }

    /// The starter spreadsheet starts from the estimates, the mortgage as
    /// owed, as spreadsheets write a debt.
    @Test func theStarterSpreadsheetStartsFromTheEstimates() {
        let csv = StarterSpreadsheetButton.csv(for: library(mortgage: 120_000), on: "2026-10-20")
        #expect(csv == "Date,Home,Mortgage,Pension\n2026-10-20,300000,120000,20000\n")
    }

    // MARK: After an import

    @Test func theAnswerAfterAnImportComparesWithTheFirstSketch() {
        let sketch = RetirementAnswer(confidence: 0.9, earliestAge: 60)
        #expect(ImportAnswerFollowUp.change(from: sketch, to: RetirementAnswer(confidence: 0.9, earliestAge: 58))
            == "2 years sooner than your first sketch.")
        #expect(ImportAnswerFollowUp.change(from: sketch, to: RetirementAnswer(confidence: 0.9, earliestAge: 61))
            == "A year later than your first sketch.")
        #expect(ImportAnswerFollowUp.change(from: sketch, to: sketch) == "The same age as your first sketch.")
        #expect(ImportAnswerFollowUp.change(from: nil, to: sketch) == nil)
    }
}
