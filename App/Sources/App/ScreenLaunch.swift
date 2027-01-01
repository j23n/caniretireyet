#if DEBUG
import Foundation
import Model
import Planner
import SwiftUI

/// A screen of the app with a made-up library, for its screenshots
/// (App/ScreenTests, `make screenshots`) and for opening a screen by hand:
/// `-screenLibrary example` (or `longHistory`, `longAccountName` or `us`) opens a
/// made-up library in memory, with the real planner, no network and settings
/// of its own, and `-screen` the screen to start on (`today`; `ahead`;
/// `trying`, Ahead with something tried; `levers`, `ideas`, `pickDay`,
/// `howSure` and `mix`, the changes to try; `newEvent`, a new event's
/// sheet with *With this change*; `somethingAhead`, a cost or income to try;
/// `targetMix`, the Target mix sheet of the first plan with changes with
/// age; `comparePlans`, the plans side by side; `budget`, `budgetYear`, `budgetRetirement`, `budgetCategory`,
/// `budgetChange`, `budgetSort`, `budgetRegular` and `budgetCategories`, Budget and its sheets;
/// `soFar`; `accounts`, the accounts list; `tradesAccount` or `cashAccount`, an account's details;
/// `holding`, one thing an account holds; `transactions`, an account's
/// transactions; `statements`, `prices` and `allTransactions`, the pages
/// over the accounts; `walletAccount`, a wallet, `paidInCash` and `countCash`, what it is for;
/// `settings`, Settings in a sheet; `checkIn`, the October check-in under way, from
/// `CheckInPreviewData`, or with `us` December's, with no number in yet;
/// `checkInReady`, `us`'s with every number in). The main plan is calculated at once, with fewer runs than it
/// says, so the plan's screens fill in quickly; not with `-screenNoRun`.
/// `-screenLibrary empty` opens first launch instead, on the step `-screen`
/// names (``OnboardingStep``: `welcome`, `numbers` or `answer`), with
/// made-up answers (``sampleAnswers``). `-screenLibrary dayOne` opens the
/// library first launch leaves, on its first day. With `-screenHidesAmounts`, amounts are hidden, as with the eye button. The
/// person has Plus, without the App Store; with `-screenWithoutPlus` they
/// don't, and Plus's actions open the paywall (UI.md, "Plus"), with made-up
/// prices and nothing to buy. Debug builds only.
struct ScreenLaunch {
    /// The made-up libraries: ``PreviewLibrary/library``,
    /// ``PreviewLibrary/withLongHistory``,
    /// ``PreviewLibrary/withLongAccountName`` and ``PreviewLibrary/us``; or
    /// none, for first launch.
    enum Sample: String, CaseIterable {
        case example
        case longHistory
        case longAccountName
        /// A US person's library, in dollars.
        case us
        /// No library yet: first launch, on ``ScreenLaunch/onboardingStep``.
        case empty
        /// The library first launch leaves (``ScreenLaunch/createdLibrary``),
        /// on its first day.
        case dayOne

        var library: Library {
            switch self {
            case .example: PreviewLibrary.library
            case .longHistory: PreviewLibrary.withLongHistory
            case .longAccountName: PreviewLibrary.withLongAccountName
            case .us: PreviewLibrary.us
            case .empty: Library()
            case .dayOne: ScreenLaunch.createdLibrary
            }
        }
    }

    enum Screen: String, CaseIterable {
        case today
        /// The main plan on Ahead.
        case ahead
        /// So far: the year, in and out, month by month, milestones.
        case soFar
        /// Ahead with stopping two years sooner tried.
        case trying
        /// A new event's sheet, with *With this change*.
        case newEvent
        case targetMix
        /// The sheets of the changes to try (``TryDoor``).
        case pickDay, levers, ideas, somethingAhead, mix, howSure
        /// The plans side by side.
        case comparePlans
        /// Budget: the latest month, the year, groceries, changing the
        /// budgets, sorting, what's paid regularly and the categories.
        case budget, budgetYear, budgetRetirement, budgetCategory, budgetChange, budgetSort, budgetRegular
        case budgetCategories
        /// The accounts, with what's to do and what you hold.
        case accounts
        /// *Month by month*, *Prices* and every account's transactions, over
        /// the accounts.
        case statements, prices, allTransactions
        /// A trades account's details: its holdings, trades and statements.
        case tradesAccount
        /// A current account's details: its values with money in, money out
        /// and what moved.
        case cashAccount
        /// One thing the trades account holds.
        case holding
        /// The current account's transactions.
        case transactions
        /// A wallet's details, typing what was paid in cash, and counting
        /// what's left, with ``PreviewLibrary/withWallet``.
        case walletAccount, paidInCash, countCash
        /// The check-in, under way (``CheckInPreviewData/fill(_:)``).
        case checkIn
        /// The US library's check-in with every number in, ready to save
        /// (``CheckInPreviewData/fillNumbers(_:)``).
        case checkInReady
        /// Settings, in its sheet.
        case settings
    }

    var library: Library
    var screen: Screen
    /// Whether the main plan is calculated at launch.
    var calculates: Bool
    /// Whether amounts are hidden, as with the eye button.
    var hidesAmounts: Bool
    /// The step of first launch to open on, with ``Sample/empty``; `nil`
    /// with a library.
    var onboardingStep: OnboardingStep?
    /// Whether it's first launch's day, as with ``Sample/dayOne``.
    var isFirstDay = false
    /// Whether the person has Plus; without it, Plus's actions open the
    /// paywall, with made-up prices.
    var hasPlus = true

    /// `sample` on `screen`; ``Sample/empty`` opens first launch's welcome.
    init(_ sample: Sample, screen: Screen, calculates: Bool = true, hidesAmounts: Bool = false) {
        library = switch screen {
        case .budgetSort: Self.unsorted(sample.library)
        case .walletAccount, .paidInCash, .countCash: PreviewLibrary.withWallet
        default: sample.library
        }
        self.screen = screen
        self.calculates = calculates
        self.hidesAmounts = hidesAmounts
        onboardingStep = sample == .empty ? .welcome : nil
        isFirstDay = sample == .dayOne
        for id in library.plans.keys {
            library.plans[id]?.simulation.runs = 400
        }
    }

    /// First launch on `step`. Before *Continue* there's no library;
    /// from the answer on, the library is the one *Continue* leaves
    /// (``createdLibrary``).
    init(firstLaunchAt step: OnboardingStep) {
        library = step.comesAfterCreating ? Self.createdLibrary : Library()
        screen = .today
        calculates = false
        hidesAmounts = false
        onboardingStep = step
    }

    /// `nil` without `-screenLibrary` and a library it knows.
    init?(arguments: [String]) {
        func value(of name: String) -> String? {
            guard let index = arguments.firstIndex(of: name), arguments.indices.contains(index + 1) else {
                return nil
            }
            return arguments[index + 1]
        }
        guard let sample = value(of: "-screenLibrary").flatMap(Sample.init(rawValue:)) else { return nil }
        if sample == .empty {
            self.init(firstLaunchAt: value(of: "-screen").flatMap(OnboardingStep.init(rawValue:)) ?? .welcome)
            return
        }
        self.init(sample, screen: value(of: "-screen").flatMap(Screen.init(rawValue:)) ?? .today,
                  calculates: !arguments.contains("-screenNoRun"),
                  hidesAmounts: arguments.contains("-screenHidesAmounts"))
        hasPlus = !arguments.contains("-screenWithoutPlus")
    }

    /// `library` with some of its spending not sorted yet.
    private static func unsorted(_ library: Library) -> Library {
        var library = library
        for var line in library.months.values.flatMap(\.lines) where ["eating-out", "health"].contains(line.category) {
            line.category = nil
            library.upsert(line)
        }
        return library
    }

    /// Made-up answers for first launch: some cash, investments and a
    /// pension pot, pay and spending, a state pension from 67.
    static let sampleAnswers = StarterAnswers(
        cash: 18_000, investments: 42_000, pension: 25_000, pensionFromAge: 67,
        payPerMonth: 3_800, spendingPerMonth: 2_600, statePensionPerMonth: 1_100, statePensionFromAge: 67,
        retirementAge: nil, investmentTax: Decimal(string: "0.26"))

    /// What *Continue* leaves, for first launch's answer: the
    /// example library's settings, ``sampleAnswers``'s starting estimates
    /// on ``PreviewLibrary/latestCheckIn``, and the starter plan "Base
    /// case" completed with them, as the main plan.
    static var createdLibrary: Library {
        var settings = PreviewLibrary.library.settings
        settings.mainPlan = nil
        var library = Library(settings: settings)
        let date = PreviewLibrary.latestCheckIn
        let answers = sampleAnswers
        StarterSetup.addEstimates(answers, to: &library, on: date, taken: [])
        if var plan = PlanEditing.starterPlan(
            id: "base-case", name: PlanEditing.starterPlanName, library: library, asOf: date,
            payPerMonth: answers.payPerMonth, spendingPerMonth: answers.spendingPerMonth,
            retirementAge: answers.retirementAge) {
            StarterSetup.complete(&plan, with: answers, asOf: date)
            StarterSetup.addPensionContribution(answers, to: &plan, in: library)
            plan.simulation.runs = 400
            library.plans[plan.id] = plan
            library.settings.mainPlan = plan.id
        }
        return library
    }

    /// The account whose details the screen shows; `nil` for the others.
    private var account: AccountID? {
        let isUS = library.settings.baseCurrency == .usd
        return switch screen {
        case .tradesAccount, .holding: isUS ? "brokerage" : "directa"
        case .cashAccount, .transactions: isUS ? "checking" : "conto-fineco"
        case .walletAccount, .paidInCash, .countCash: PreviewLibrary.wallet
        default: nil
        }
    }

    @MainActor
    func model() -> AppModel {
        let suite = "screen-launch"
        UserDefaults().removePersistentDomain(forName: suite)
        if let onboardingStep {
            return firstLaunchModel(on: onboardingStep, defaults: suite)
        }
        let model = AppModel.preview(library, planEngine: PlannerPlanEngine(), defaults: suite,
                                     plus: hasPlus ? .lifetime : .free)
        model.preferences.hidesAmounts = hidesAmounts
        let navigation = model.navigation
        #if os(iOS)
        // The root view sets it once it appears, and a page of its own in
        // the sidebar is pushed on iPhone.
        if UIDevice.current.userInterfaceIdiom == .phone { navigation.layout = .tabs }
        #endif
        let main = library.settings.mainPlan
        switch screen {
        case .today:
            navigation.showToday()
        case .ahead:
            navigation.showPlan(main)
        case .trying:
            // Once its results are there, below.
            navigation.showPlan(main)
        case .pickDay: navigation.showPlan(main, at: PlanRoute(sheet: .change(.pickDay)))
        case .levers: navigation.showPlan(main, at: PlanRoute(sheet: .change(.levers)))
        case .ideas: navigation.showPlan(main, at: PlanRoute(sheet: .change(.ideas)))
        case .somethingAhead: navigation.showPlan(main, at: PlanRoute(sheet: .change(.somethingAhead)))
        case .mix: navigation.showPlan(main, at: PlanRoute(sheet: .change(.mix)))
        case .howSure: navigation.showPlan(main, at: PlanRoute(sheet: .change(.howSure)))
        case .comparePlans:
            if let main { navigation.showPlanPage(.comparePlans, of: main) }
        case .budget: navigation.showBudget()
        case .budgetYear: navigation.showBudget(BudgetPlace(part: .year))
        case .budgetRetirement: navigation.showBudget(BudgetPlace(part: .retirement))
        case .budgetCategory: navigation.showBudget(sheet: .category("groceries"))
        case .budgetChange: navigation.showBudget(sheet: .change)
        case .budgetRegular: navigation.showBudget(sheet: .regular)
        case .budgetCategories: navigation.showBudget(sheet: .categories)
        case .budgetSort:
            navigation.showBudget(sheet: .sort(library.months.values.filter { !$0.lines.isEmpty }.map(\.month)
                .max().map { [$0] } ?? []))
        case .soFar:
            navigation.showSoFar()
        case .newEvent:
            navigation.showPlan(main, at: PlanRoute(sheet: .newEvent))
        case .targetMix:
            let plans = library.plans.values.sorted { $0.id.rawValue < $1.id.rawValue }
            navigation.showPlan(plans.first { !$0.portfolio.targetMixByAge.isEmpty }?.id ?? main,
                                at: PlanRoute(sheet: .targetMix))
        case .accounts, .tradesAccount, .cashAccount, .holding, .transactions, .walletAccount, .paidInCash,
             .countCash:
            navigation.showAccounts(selecting: account)
            if let account, let page = page(over: account) { navigation.accountsPath.append(page) }
        case .statements, .prices, .allTransactions:
            navigation.showAccounts()
            navigation.accountsPath.append(screen == .statements ? AccountsPage.statements
                : screen == .prices ? .prices : .transactions(nil))
        case .checkIn, .checkInReady:
            CheckInPreviewData.fill(model)
            if screen == .checkInReady { CheckInPreviewData.fillNumbers(model) }
            // Both layouts', since the root view sets the layout once it appears.
            navigation.isCheckInPresented = true
            navigation.sidebarSelection = .checkIn
        case .settings:
            navigation.showSettings()
        }
        if calculates, let main {
            // As the root view does once a library is open; a library in
            // memory is open from the start. Then what's tried, if anything.
            let tries = screen == .trying || screen == .pickDay
            Task {
                let results = await model.plans.run(main)
                guard let results, tries,
                      let age = results.headline.earliestAge else { return }
                model.trials.change(main) { $0.retirement.age = .age(age - 2) }
            }
        }
        return model
    }

    /// The page over `account`'s details that ``screen`` is, if it's one.
    private func page(over account: AccountID) -> AccountsPage? {
        switch screen {
        case .holding: .holding(account, library.settings.baseCurrency == .usd ? "vti" : "vwce")
        case .transactions: .transactions(account)
        case .paidInCash: .pay(account)
        case .countCash: .count(account)
        default: nil
        }
    }

    /// First launch on `step`, with ``sampleAnswers`` given. Before *Continue*, a store without a library, which would create one in a new
    /// temporary folder; from the answer on, ``library`` in memory, with
    /// onboarding still showing as *Continue* leaves it, and the
    /// answer being recorded.
    @MainActor
    private func firstLaunchModel(on step: OnboardingStep, defaults suite: String) -> AppModel {
        let model: AppModel
        if step.comesAfterCreating {
            model = AppModel.preview(library, planEngine: PlannerPlanEngine(), defaults: suite)
            model.navigation.finishesOnboarding = true
        } else {
            let preferences = AppPreferences(defaults: UserDefaults(suiteName: suite) ?? .standard)
            let folder = FileManager.default.temporaryDirectory
                .appendingPathComponent("screen-launch-\(UUID().uuidString)", isDirectory: true)
            model = AppModel(preferences: preferences, library: .needingSetup(in: folder),
                             prices: PriceStore(service: nil), planEngine: PlannerPlanEngine(),
                             plus: PlusStore(access: .lifetime))
        }
        let onboarding = model.onboarding
        onboarding.age = (library.settings.person?.birthDate ?? PreviewLibrary.library.settings.person?.birthDate)
            .map { $0.wholeYears(to: .today()) }
        onboarding.choose(country: PreviewLibrary.library.settings.taxResidence)
        onboarding.currency = PreviewLibrary.library.settings.baseCurrency
        onboarding.answers = Self.sampleAnswers
        if step.comesAfterCreating {
            onboarding.startAnswer(library: model.library, plans: model.plans)
        }
        model.navigation.requestedOnboardingStep = step
        return model
    }
}
#endif
