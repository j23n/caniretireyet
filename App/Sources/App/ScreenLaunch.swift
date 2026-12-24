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
/// `whatIf`, What if with the age lever moved; `newEvent`, a new event's
/// sheet with *With this change*; `targetMix`, the Target mix sheet of the
/// first plan with changes with age; `spendingGroup`, the new design's page
/// of the main plan's groceries, and `lifeAhead`, `laterMonth`, `plans`,
/// `howSure`, `mix`, `ideas`, `somethingAhead`, `pickDay` and `going`, its
/// other pages; `budget`, `budgetCategories`, `budgetYear`, `budgetLines`,
/// `budgetLine`, `budgetSplit`, `budgetSort`, `budgetChange` and
/// `budgetRegular`, its Budget; `monthSorted` and `monthClosed`, the end
/// of a month after `checkIn`; `settings`, Settings in a sheet;
/// `add`, what its "+" adds; `paidInCash` and `countCash`, a wallet's two
/// pages; `files`, a bank's file it brings in;
/// `soFar`; `spending`, So far at
/// *Where your money went*; `accounts`, the accounts list, and
/// `accountsOverTime`, `typedBalance`, `addAccount`, `holding` and
/// `addTrade`, the new design's over time, the home's balance to type, a
/// new account's kinds, Directa's fund and a trade of it;
/// `tradesAccount` or `cashAccount`, an account's
/// details; `checkIn`, the October check-in under way, from
/// `CheckInPreviewData`). The main plan is calculated at once, with fewer runs than it
/// says, so the plan's screens fill in quickly; not with `-screenNoRun`.
/// `-screenLibrary empty` opens first launch instead, on the step `-screen`
/// names (``OnboardingStep``: `welcome`, `you`, `money`, `later`,
/// `answer`, `records`, `keepUp` or `notes`), with made-up answers
/// (``sampleAnswers``). `-screenLibrary dayOne` opens the library the tour
/// leaves, on its first day. With
/// `-screenNewDesign`, it opens in the new design's frame (UI.md, "The new
/// design"). With `-screenHidesAmounts`, amounts are hidden, as with the eye button. The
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
        /// The library the tour leaves (``ScreenLaunch/createdLibrary``),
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
        /// So far: the year, the savings rate, money in and out, year by year.
        case soFar
        /// So far scrolled to *Where your money went*, once the plan is calculated.
        case spending
        /// What if, its age lever two years sooner: a sheet on iPhone, the
        /// levers on the page on the Mac.
        case whatIf
        /// A new event's sheet, with *With this change*.
        case newEvent
        case targetMix
        /// Groceries of the main plan's spending, in the new design.
        case spendingGroup
        /// The new design's pages over Plan.
        case lifeAhead, laterMonth, plans, howSure, mix, ideas, somethingAhead, pickDay, going
        /// The new design's Budget: the latest month, with every category, the
        /// year, the transactions, one of them, splitting it, sorting, and
        /// changing it.
        case budget, budgetCategories, budgetYear, budgetLines, budgetLine, budgetSplit, budgetSort, budgetChange,
             budgetRegular
        /// What the new design's "+" adds.
        case add
        /// The new design's pages to type what was paid in cash and to count
        /// what's left, with ``PreviewLibrary/withWallet``.
        case paidInCash, countCash
        /// The new design's bank files, with a made-up October to bring in.
        case files
        /// The accounts: on iPhone pushed on Today's stack, on the Mac
        /// *All Accounts*.
        case accounts
        /// The new design's Accounts over time.
        case accountsOverTime
        /// The new design's page to type the home's value, and its sheet to
        /// add an account.
        case typedBalance, addAccount
        /// The new design's page of Directa's fund, and of a new trade of it.
        case holding, addTrade
        /// Directa's details: a trades account's holdings, trades and statements.
        case tradesAccount
        /// Conto Fineco's details: a current account's values with money in,
        /// money out and what moved.
        case cashAccount
        /// The check-in, under way (``CheckInPreviewData/fill(_:)``); in the
        /// new design, what the month still needs.
        case checkIn
        /// The new design's September once it's sorted, and what October's
        /// check-in changed.
        case monthSorted, monthClosed
        /// Settings, in its sheet.
        case settings

        /// The account whose details the screen shows; `nil` for the others.
        var account: AccountID? {
            switch self {
            case .tradesAccount: "directa"
            case .cashAccount: "conto-fineco"
            default: nil
            }
        }
    }

    var library: Library
    var screen: Screen
    /// Whether the main plan is calculated at launch.
    var calculates: Bool
    /// Whether amounts are hidden, as with the eye button.
    var hidesAmounts: Bool
    /// Whether the new design's frame shows.
    var usesNewDesign = false
    /// The step of first launch to open on, with ``Sample/empty``; `nil`
    /// with a library.
    var onboardingStep: OnboardingStep?
    /// Whether it's the tour's day, as with ``Sample/dayOne``.
    var isFirstDay = false
    /// Whether the person has Plus; without it, Plus's actions open the
    /// paywall, with made-up prices.
    var hasPlus = true

    /// `sample` on `screen`; ``Sample/empty`` opens first launch's welcome.
    init(_ sample: Sample, screen: Screen, calculates: Bool = true, hidesAmounts: Bool = false) {
        library = switch screen {
        case .budgetSort: Self.unsorted(sample.library)
        case .paidInCash, .countCash: PreviewLibrary.withWallet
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

    /// First launch on `step`. Before *See My Answer* there's no library;
    /// from the answer on, the library is the one *See My Answer* leaves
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
        usesNewDesign = arguments.contains("-screenNewDesign")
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

    /// Made-up answers to the tour's questions: some cash, investments
    /// and a pension pot, a home with a mortgage, pay and spending, a state
    /// pension from 67.
    static let sampleAnswers = StarterAnswers(
        cash: 18_000, investments: 42_000, pension: 25_000, pensionFromAge: 67, home: 320_000, mortgage: 190_000,
        payPerMonth: 3_800, spendingPerMonth: 2_600, statePensionPerMonth: 1_100, statePensionFromAge: 67,
        retirementAge: nil, investmentTax: Decimal(string: "0.26"))

    /// What *See My Answer* leaves, for first launch's last steps: the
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

    /// Opens a page of the plan from its row in the sidebar, on the Mac and
    /// iPad, or over Plan on iPhone. The root view sets the layout once it
    /// appears, so the device decides here.
    @MainActor
    private func open(_ row: SidebarItem, page: PlanPage, in navigation: AppNavigation) {
        #if os(iOS)
        guard UIDevice.current.userInterfaceIdiom == .pad else {
            navigation.showPlanPage(page)
            return
        }
        #endif
        navigation.sidebarSelection = row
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
        model.preferences.usesNewDesign = usesNewDesign
        let navigation = model.navigation
        navigation.isNewDesign = usesNewDesign
        let main = library.settings.mainPlan
        switch screen {
        case .today:
            navigation.showToday()
        case .ahead:
            navigation.showPlan(usesNewDesign ? nil : main)
        case .spendingGroup:
            navigation.showPlan()
            navigation.planPath.append(PlanPage.group("groceries"))
        case .lifeAhead: open(.life, page: .life, in: navigation)
        case .laterMonth: navigation.showPlanPage(.laterMonth)
        case .plans: navigation.showPlanPage(.plans)
        case .howSure: navigation.showPlanPage(.howSure)
        case .mix: navigation.showPlanPage(.mix)
        case .ideas: open(.ideas, page: .ideas, in: navigation)
        case .somethingAhead: navigation.showPlanPage(.somethingAhead)
        case .pickDay: navigation.showPlanPage(.pickDay)
        case .going: navigation.showPlanPage(.going)
        case .budget: navigation.showBudget()
        case .budgetCategories: navigation.showBudget(BudgetPlace(showsCategories: true))
        case .budgetYear: navigation.showBudget(BudgetPlace(part: .year))
        case .budgetLines: navigation.showBudget(BudgetPlace(part: .transactions))
        case .budgetLine, .budgetSplit:
            navigation.showBudget(BudgetPlace(part: .transactions))
            let lines = library.months.values.flatMap(\.lines).filter { $0.category == "shopping" }
            if let last = lines.max(by: { $0.key < $1.key }) {
                navigation.budgetPath.append(BudgetPage.transaction(last.key))
                if screen == .budgetSplit { navigation.budgetPath.append(BudgetPage.split(last.key)) }
            }
        case .budgetSort, .monthSorted:
            navigation.showBudget()
            if let last = library.months.values.filter({ !$0.lines.isEmpty }).map(\.month).max() {
                navigation.budgetPath.append(BudgetPage.sort(last))
            }
        case .add:
            navigation.sheet = .add
        case .files:
            let file = FileManager.default.temporaryDirectory.appendingPathComponent(ImportPreviewData.octoberFileName)
            try? Data(ImportPreviewData.october.utf8).write(to: file)
            navigation.startImport(file)
        case .budgetChange:
            navigation.showBudget()
            navigation.budgetPath.append(BudgetPage.change)
        case .budgetRegular:
            navigation.showBudget()
            navigation.budgetPath.append(BudgetPage.regular)
        case .soFar, .spending:
            navigation.showSoFar()
        case .whatIf:
            navigation.showPlan(main, at: PlanRoute(sheet: .whatIf))
        case .newEvent:
            navigation.showPlan(main, at: PlanRoute(sheet: .newEvent))
        case .targetMix:
            let plans = library.plans.values.sorted { $0.id.rawValue < $1.id.rawValue }
            navigation.showPlan(plans.first { !$0.portfolio.targetMixByAge.isEmpty }?.id ?? main,
                                at: PlanRoute(sheet: .targetMix))
        case .accounts:
            // Both layouts', since the root view sets the layout once it appears.
            navigation.tab = usesNewDesign ? .accounts : .today
            navigation.todayPath.append(TodayPage.accounts)
            navigation.sidebarSelection = .accounts
        case .accountsOverTime:
            navigation.tab = .accounts
            navigation.sidebarSelection = .accounts
            navigation.accountsPart = .overTime
        case .typedBalance:
            navigation.tab = .accounts
            navigation.sidebarSelection = .accounts
            navigation.accountsPath.append(AccountID("casa"))
            navigation.accountsPath.append(AccountsPage.balance("casa"))
        case .paidInCash, .countCash:
            navigation.tab = .accounts
            navigation.sidebarSelection = .accounts
            navigation.accountsPath.append(PreviewLibrary.wallet)
            navigation.accountsPath.append(screen == .paidInCash ? AccountsPage.pay(PreviewLibrary.wallet)
                : .count(PreviewLibrary.wallet))
        case .holding, .addTrade:
            navigation.tab = .accounts
            navigation.sidebarSelection = .accounts
            navigation.accountsPath.append(AccountID("directa"))
            navigation.accountsPath.append(screen == .holding ? AccountsPage.holding("directa", "vwce")
                : .trade("directa", "vwce"))
        case .addAccount:
            navigation.tab = .accounts
            navigation.sidebarSelection = .accounts
            navigation.newAccount()
        case .tradesAccount, .cashAccount:
            // Both layouts', as above.
            if let account = screen.account {
                navigation.tab = usesNewDesign ? .accounts : .today
                navigation.todayPath.append(TodayPage.accounts)
                navigation.todayPath.append(account)
                navigation.sidebarSelection = .accounts
                navigation.accountsPath.append(account)
            }
        case .checkIn:
            CheckInPreviewData.fill(model)
            // Both layouts', as above.
            navigation.isCheckInPresented = true
            navigation.sidebarSelection = .checkIn
        case .settings:
            navigation.showSettings()
        case .monthClosed:
            CheckInPreviewData.fill(model)
            Task {
                // Saving it calculates the plan.
                _ = try? await model.checkIn.save()
                navigation.isCheckInSaved = true
                navigation.isCheckInPresented = true
                navigation.sidebarSelection = .checkIn
            }
        }
        if calculates, screen != .monthClosed, let main {
            // As the root view does once a library is open; a library in
            // memory is open from the start. What if then moves the age
            // lever two years sooner and runs it, as letting go of it does.
            let movesLever = screen == .whatIf
            let showsSpending = screen == .spending
            Task {
                let results = await model.plans.run(main)
                if showsSpending {
                    // The tiles over it settle first: they grow with the results.
                    try? await Task.sleep(for: .seconds(1))
                    navigation.soFarOpening = SoFarOpening(showsSpending: true)
                }
                guard let results, movesLever,
                      let age = results.headline.earliestAge else { return }
                model.plans.setWhatIf(PlanWhatIf(retirementAge: age - 2), for: main)
                _ = await model.plans.run(main, .whatIf)
            }
        }
        return model
    }

    /// First launch on `step`, with ``sampleAnswers`` given. Before *See My
    /// Answer*, a store without a library, which would create one in a new
    /// temporary folder; from the answer on, ``library`` in memory, with
    /// onboarding still showing as *See My Answer* leaves it, and the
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
            model = AppModel(preferences: preferences, library: .needingSetup(in: folder, preferences: preferences),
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
