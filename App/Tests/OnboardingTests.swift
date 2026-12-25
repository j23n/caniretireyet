import Foundation
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// First launch's order and words, the starting estimates it leaves, and
/// the answer after an import (UI.md, "Empty states and first launch",
/// "Today", "Import").
struct OnboardingTests {
    private let english = Locale(identifier: "en_US")

    // MARK: The steps

    @Test func onePageComesBeforeTheAnswer() {
        #expect(OnboardingStep.allCases == [.welcome, .numbers, .answer])
        #expect(OnboardingStep.allCases.filter(\.comesAfterCreating) == [.answer])
        #expect(OnboardingStep.welcome.next == .numbers)
        #expect(OnboardingStep.answer.next == nil)
    }

    /// *Back* from the answer goes to the numbers while the library holds
    /// just what first launch added, and *Continue* then replaces it.
    @MainActor
    @Test func backFromTheAnswerReplacesWhatWasAdded() async throws {
        let model = AppModel.preview(Library(settings: LibrarySettings()), defaults: "onboarding-back-tests")
        let start = model.onboarding
        start.currency = model.library.library.settings.baseCurrency
        start.age = 40
        start.answers.cash = 10_000
        start.answers.payPerMonth = 3_000
        start.answers.spendingPerMonth = 2_000
        start.step = .numbers
        await start.seeAnswer(library: model.library, plans: model.plans, navigation: model.navigation,
                              preferences: model.preferences)
        #expect(start.step == .answer)
        let first = try #require(start.starterRecords)
        #expect(first.estimates.count == 1)
        #expect(start.canGoBack(in: model.library.library, answerIsRunning: false))
        #expect(!start.canGoBack(in: model.library.library, answerIsRunning: true))

        start.step = .numbers
        start.answers.cash = 25_000
        start.answers.investments = 5_000
        start.age = 41
        start.currency = start.currency == "USD" ? "EUR" : "USD"
        await start.seeAnswer(library: model.library, plans: model.plans, navigation: model.navigation,
                              preferences: model.preferences)
        let second = try #require(start.starterRecords)
        let library = model.library.library
        #expect(!start.openedExistingLibrary)
        #expect(second.plan == first.plan)
        #expect(second.estimates.count == 2)
        #expect(Set(library.accounts.keys) == Set(second.estimates))
        #expect(Set(library.plans.keys) == Set(second.plan.map { [$0] } ?? []))
        #expect(library.settings.mainPlan == second.plan)
        #expect(library.settings.baseCurrency == start.currency)
        #expect(library.settings.person?.birthDate == start.birthCalendarDate)
        #expect(library.accounts.values.allSatisfy { $0.currency == start.currency })
        #expect(Set(library.months.values.flatMap(\.valuations)) == second.values)
    }

    /// Once something else is in the library, such as an imported account,
    /// the answer has no *Back*.
    @MainActor
    @Test func anImportEndsBackFromTheAnswer() async throws {
        let model = AppModel.preview(Library(settings: LibrarySettings()), defaults: "onboarding-import-tests")
        let start = model.onboarding
        start.currency = model.library.library.settings.baseCurrency
        start.age = 40
        start.answers.cash = 10_000
        start.answers.payPerMonth = 3_000
        start.answers.spendingPerMonth = 2_000
        start.step = .numbers
        await start.seeAnswer(library: model.library, plans: model.plans, navigation: model.navigation,
                              preferences: model.preferences)
        let records = try #require(start.starterRecords)
        #expect(start.canGoBack(in: model.library.library, answerIsRunning: false))

        var newAccount = model.library.library
        newAccount.accounts["bank"] = Account(id: "bank", name: "Bank", kind: .cash, currency: start.currency,
                                              opened: "2026-01-01")
        #expect(!start.canGoBack(in: newAccount, answerIsRunning: false))

        // A file whose columns match the estimates by name adds values to them.
        var intoEstimate = model.library.library
        let estimate = try #require(records.estimates.first)
        intoEstimate.upsert(Valuation(account: estimate, date: "2026-11-30", balance: 12_000, source: .manual))
        #expect(!start.canGoBack(in: intoEstimate, answerIsRunning: false))
    }

    /// The date needs your age, pay, spending and something you have; the
    /// rest is optional. Nothing is made up: the blanks start empty.
    @MainActor
    @Test func theDateWaitsForFourNumbers() {
        let model = OnboardingModel(locale: english)
        #expect(model.numbersMissing == 4)
        #expect(!model.canContinue)
        #expect(model.estimateRequest(today: "2026-10-20") == nil)
        model.age = 40
        model.answers.payPerMonth = 3_000
        model.answers.spendingPerMonth = 2_000
        #expect(model.numbersMissing == 1)
        model.answers.cash = 0
        #expect(model.numbersMissing == 0)
        #expect(model.canContinue)
        model.answers.payPerMonth = nil
        #expect(!model.canContinue)
        model.hasStoppedWorking = true
        #expect(model.canContinue)
        #expect(OnboardingText.missing(4, hasStoppedWorking: false) == "4 more numbers and your date appears.")
        #expect(OnboardingText.missing(1, hasStoppedWorking: true) == "1 more number and your answer appears.")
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

    /// A model with the four numbers in.
    @MainActor
    private func filledIn() -> OnboardingModel {
        let model = OnboardingModel(locale: english)
        model.age = 40
        model.answers.cash = 10_000
        model.answers.payPerMonth = 3_000
        model.answers.spendingPerMonth = 2_000
        return model
    }

    @MainActor
    @Test func aNegativeAmountKeepsContinueOff() {
        let model = filledIn()
        #expect(model.canContinue)
        model.answers.cash = -1
        #expect(!model.canContinue)
    }

    /// Without a birth date the answer step asks for one, so the start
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
        let model = filledIn()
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

    /// A hidden field's negative amount doesn't hold it up.
    @MainActor
    @Test func hiddenFieldsDontBlockContinuing() {
        let model = filledIn()
        model.answers.payPerMonth = -500
        #expect(!model.canContinue)
        model.hasStoppedWorking = true
        #expect(model.canContinue)
    }

    /// When no date works, the line names a lower spending that gives one.
    @Test func lessSpendingSaysTheYearItGives() {
        let less = OnboardingModel.LessSpending(spending: 3_600, less: 400, year: 2047)
        #expect(OnboardingText.lessSpending(less, currency: .eur, locale: english).text
            == "Spending €400 less a month would give you one, in 2047.")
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

    // MARK: Make your date firmer

    /// The bank's file comes first; the broker's shows once it's in, while
    /// the investments or the pension are rough.
    @MainActor
    @Test func theBankFileLeadsWhatMakesTheDateFirmer() throws {
        var library = library(home: nil)
        let plan = try #require(PlanEditing.starterPlan(
            id: "p", name: "P", library: library, asOf: "2026-10-15", payPerMonth: 3_000, spendingPerMonth: 2_000))
        #expect(FirmerDateCard.steps(library: library, plan: plan, sendsNote: false).map(\.step)
            == [.bankFile, .retiredSpending, .home, .note])
        library.upsert(BankLine(account: "bank", date: "2026-10-01", id: "a", amount: -20,
                                statementClass: .spending))
        var changed = plan
        changed.spending.retired = 18_000
        let steps = FirmerDateCard.steps(library: library, plan: changed, sendsNote: true)
        #expect(steps.map(\.step) == [.bankFile, .brokerFile, .retiredSpending, .home, .note])
        #expect(steps.filter(\.isDone).map(\.step) == [.bankFile, .retiredSpending, .note])
    }

    /// Today shows it while the estimates are open, until it's hidden.
    @MainActor
    @Test func hidingItKeepsItOffToday() {
        // The suite outlives the test run, and a hidden card with it.
        let suite = "firmer-date-tests"
        UserDefaults().removePersistentDomain(forName: suite)
        defer { UserDefaults().removePersistentDomain(forName: suite) }
        let model = AppModel.preview(library(), defaults: suite)
        #expect(FirmerDateCard.isShown(library: model.library.library, preferences: model.preferences))
        model.preferences.showsFirmerDate = false
        #expect(!FirmerDateCard.isShown(library: model.library.library, preferences: model.preferences))
        #expect(!FirmerDateCard.isShown(library: PreviewLibrary.library, preferences: AppPreferences(
            defaults: UserDefaults(suiteName: "firmer-date-tests-none") ?? .standard)))
    }

    /// A home and debts don't move the date, and not everyone has them.
    @MainActor
    @Test func aMissingHomeDoesntKeepItOnToday() throws {
        var library = self.library()
        for id in library.openStartingEstimates.map(\.id) { library.accounts[id] = nil }
        library.upsert(BankLine(account: "bank", date: "2026-10-01", id: "a", amount: -20,
                                statementClass: .spending))
        var plan = try #require(PlanEditing.starterPlan(
            id: "p", name: "P", library: library, asOf: "2026-10-15", payPerMonth: 3_000, spendingPerMonth: 2_000))
        plan.spending.retired = 18_000
        library.plans = ["p": plan]
        library.settings.mainPlan = "p"
        let model = AppModel.preview(library, defaults: "firmer-date-home-tests")
        model.preferences.showsFirmerDate = true
        model.preferences.notes.monthly = false
        #expect(FirmerDateCard.isShown(library: library, preferences: model.preferences))
        model.preferences.notes.monthly = true
        #expect(!FirmerDateCard.isShown(library: library, preferences: model.preferences))
    }

    // MARK: After an import

    /// The file's month is offered only while the plan has first launch's
    /// pay and spending, however they were changed.
    @MainActor
    @Test func thePlanKnowsWhetherItsMonthIsStillAGuess() async throws {
        let model = AppModel.preview(Library(settings: LibrarySettings()), defaults: "guessed-month-tests")
        let start = model.onboarding
        start.currency = model.library.library.settings.baseCurrency
        start.age = 40
        start.answers.cash = 10_000
        start.answers.payPerMonth = 3_000
        start.answers.spendingPerMonth = 2_000
        await start.seeAnswer(library: model.library, plans: model.plans, navigation: model.navigation,
                              preferences: model.preferences)
        let plan = try #require(model.library.mainPlan)
        #expect(model.preferences.guessedMonth == plan.monthFingerprint)

        var apart = plan
        apart.spending.retired = 18_000
        #expect(apart.monthFingerprint == plan.monthFingerprint)
        var typed = plan
        typed.spending.working = 25_000
        #expect(typed.monthFingerprint != plan.monthFingerprint)
        var fromFile = plan
        fromFile.setMonthly(from: TypicalMonth(months: ["2026-09"], cameIn: 3_400, spent: 2_000), asOf: "2026-10-15")
        #expect(fromFile.monthFingerprint != plan.monthFingerprint)
    }

    @MainActor
    @Test func theFilesMonthStandsNextToTheGuess() throws {
        let plan = try #require(PlanEditing.starterPlan(
            id: "p", name: "P", library: library(), asOf: "2026-10-15", payPerMonth: 3_000, spendingPerMonth: 2_000))
        let month = TypicalMonth(months: ["2026-07", "2026-08", "2026-09"], cameIn: 3_012, spent: 2_344)
        #expect(ImportAnswerFollowUp.monthLines(month, plan: plan, currency: .eur, locale: english).map(\.text) == [
            "You said you spend about €2,000 a month. Your file says €2,340, in a typical month of 3.",
            "You said you take home €3,000. Your file says €3,010.",
        ])
    }

    @MainActor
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
