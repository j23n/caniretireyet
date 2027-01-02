import Model
import Planner
import SwiftUI
import Testing
import Tracker
@testable import CanIRetireYet

/// Each screen of the app with a made-up library, kept as a picture
/// (``ScreenCapture``) for a person or an agent to look at (App/README.md,
/// "Screenshots"). Each screen opens as ``ScreenLaunch`` opens it: the main
/// plan calculated with the real planner and fewer runs. A screen whose
/// plan never calculates is an issue. One at a time: each calculates a plan.
@MainActor
@Suite(.serialized)
struct ScreenshotTests {
    @Test func today() async throws {
        try await keep("today", .example, .today)
    }

    /// Ahead: your last Monday with the plan's chart, the tiles, and your
    /// life ahead with when you stop on it.
    @Test func ahead() async throws {
        try await keep("ahead", .example, .ahead)
    }

    /// Before it's calculated: the chapters without their money.
    @Test func aheadBeforeCalculating() async throws {
        try await keep("ahead-uncalculated", .example, .ahead, calculates: false)
    }

    /// Ahead while stopping two years sooner is tried: your pick, what's
    /// tried in a row, and *Undo* and *Keep*.
    @Test func trying() async throws {
        try await keep("trying", .example, .trying)
    }

    /// A new event's sheet: its form, then *With this change*. On iPhone;
    /// on the Mac a sheet is a window of its own.
    @Test func newEvent() async throws {
        try await keep("new-event", .example, .newEvent)
    }

    /// The Target mix sheet of a plan with a mix of its own and changes
    /// with age. On iPhone; on the Mac a sheet is a window of its own,
    /// which the picture of the main window leaves out.
    @Test func targetMix() async throws {
        try await keep("target-mix", .example, .targetMix)
    }

    /// The sheets of the changes to try. On the Mac a sheet is a window of
    /// its own, so it's drawn by itself there.
    @Test(arguments: [("pick-day", ScreenLaunch.Screen.pickDay, TryDoor.pickDay), ("levers", .levers, .levers),
                      ("ideas", .ideas, .ideas), ("something-ahead", .somethingAhead, .somethingAhead),
                      ("mix", .mix, .mix), ("how-sure", .howSure, .howSure)])
    func changesToTry(_ name: String, _ screen: ScreenLaunch.Screen, _ door: TryDoor) async throws {
        #if os(macOS)
        let launch = ScreenLaunch(.us, screen: screen)
        let main = try #require(launch.library.settings.mainPlan)
        try await page(name, launch: launch, stack: false) { TryDoorSheet(door: door, planID: main) }
        #else
        try await keep(name, .us, screen)
        #endif
    }

    /// A month once you've stopped: who pays and what goes out.
    @Test func retirementMonth() async throws {
        try await page("ahead-retirement-month", launch: ScreenLaunch(.us, screen: .today), stack: false) {
            RetirementMonthSheet(planID: PreviewLibrary.us.settings.mainPlan ?? "base")
        }
    }

    /// The plans beside each other.
    @Test func comparePlans() async throws {
        try await keep("compare-plans", .us, .comparePlans)
    }

    // MARK: Budget

    /// The latest month against its budgets; where there's room, changing
    /// them is beside it.
    @Test func budget() async throws {
        try await keep("budget", .us, .budget)
    }

    @Test func budgetYear() async throws {
        try await keep("budget-year", .us, .budgetYear)
    }

    /// A smaller budget being tried, with *Undo* and *Keep*.
    @Test func budgetBeingTried() async throws {
        try await keep("budget-try", .us, .budget) { model in
            guard let plan = model.library.mainPlan else { return }
            let budget = plan.spending.amount(of: "eating-out", .working)
            model.trials.change(plan.id) { $0.spending.setBudget(budget * 3 / 4, of: "eating-out", from: plan.spending) }
        } isReady: { $0.trials.outcome.effect != nil }
    }

    /// Before the plan has a budget: where to start with one.
    @Test func firstBudget() async throws {
        try await page("first-budget", calculates: true, editing: { library in
            guard let main = library.settings.mainPlan else { return }
            library.plans[main]?.spending.lines = []
        }) { ChangeBudgetScreen() }
    }

    @Test func changeBudget() async throws {
        try await page("budget-change", calculates: true) { ChangeBudgetScreen() }
    }

    /// A category with a budget, one that fills up over the months, and
    /// everything else.
    @Test(arguments: ["groceries", "travel", nil] as [CategoryID?])
    func budgetCategory(_ category: CategoryID?) async throws {
        try await page("budget-category-\(category?.rawValue ?? "rest")", calculates: true) {
            BudgetCategoryScreen(category: category)
        }
    }

    /// Giving pay a job: turning it on, giving November's pay its jobs, and
    /// moving money for what's over.
    @Test func payJobs() async throws {
        try await page("pay-jobs-off", calculates: true) { PayJobsScreen() }
        var launch = ScreenLaunch(.us, screen: .today)
        launch.library = PreviewLibrary.withPayJobs(given: false)
        try await page("pay-jobs-give", launch: launch, size: CGSize(width: 560, height: 1500)) { GiveJobsScreen() }
        try await page("pay-jobs-give-kept", launch: launch) { GiveJobsScreen().defaultScrollAnchor(.bottom) }
        try await page("pay-jobs-on", launch: launch) { PayJobsScreen() }
        try await page("pay-jobs-cover", launch: launch) { MoveMoneyScreen(move: .cover(.group("bills"))) }
        try await page("pay-jobs-move", launch: launch) { MoveMoneyScreen(move: .take(.cushion)) }
        launch.library = PreviewLibrary.withPayJobs(given: true)
        try await page("pay-jobs-category", launch: launch) { BudgetCategoryScreen(category: "bills") }
    }

    /// Budget and Today while pay waits for a job, and Budget once it has one.
    @Test(arguments: [("budget-pay-waiting", ScreenLaunch.Screen.budget, false), ("budget-pay-given", .budget, true),
                      ("today-pay-waiting", .today, false)])
    func budgetWithPayJobs(_ name: String, _ screen: ScreenLaunch.Screen, _ given: Bool) async throws {
        var launch = ScreenLaunch(.us, screen: screen)
        let runs = launch.library.plans.mapValues(\.simulation.runs)
        launch.library = PreviewLibrary.withPayJobs(given: given)
        for (id, runs) in runs { launch.library.plans[id]?.simulation.runs = runs }
        let main = try #require(launch.library.settings.mainPlan)
        let model = launch.model()
        try await ScreenCapture.keep(root(model), named: name) {
            model.plans.results(of: main) != nil || model.plans.errors[main] != nil
        }
        #expect(model.plans.errors[main] == nil, "The main plan didn't calculate.")
    }

    @Test func regularPayments() async throws {
        try await page("budget-regular") { RegularPaymentsScreen() }
    }

    @Test func sorting() async throws {
        let launch = ScreenLaunch(.us, screen: .budgetSort)
        let month = try #require(launch.library.months.values.filter { !$0.lines.isEmpty }.map(\.month).max())
        try await page("budget-sort", launch: launch) { SortScreen(months: [month]) }
    }

    /// A transaction, and splitting it over several categories.
    @Test func splitting() async throws {
        let lines = PreviewLibrary.us.months.values.flatMap(\.lines).filter { $0.category == "shopping" }
        let line = try #require(lines.max { $0.key < $1.key })
        try await page("transaction") { BankLineScreen(key: line.key) }
        try await page("split") { SplitScreen(key: line.key) }
    }

    // MARK: So far and the accounts

    /// So far: this year against January's plan, the savings rate and money
    /// in and out by month, and year by year.
    @Test func soFar() async throws {
        try await keep("so-far", .example, .soFar)
    }

    /// A savings plan since 2018 and check-ins from October 2025: the years
    /// before are valued from prices.
    @Test func soFarWithALongHistory() async throws {
        try await keep("so-far-long", .longHistory, .soFar)
    }

    /// The accounts, with net worth's chart and what you hold.
    @Test func accounts() async throws {
        try await keep("accounts", .example, .accounts)
    }

    /// *Prices* and every account's transactions, which open over the accounts.
    @Test(arguments: [("prices", ScreenLaunch.Screen.prices), ("transactions-all", .allTransactions)])
    func pagesOverTheAccounts(_ name: String, _ screen: ScreenLaunch.Screen) async throws {
        try await keep(name, .us, screen)
    }

    /// Each kind of account's page: one that records trades, a current
    /// account, savings, a pension that needs a new value, a home, a
    /// mortgage, and a closed one.
    @Test(arguments: [("account-trades", ScreenLaunch.Sample.us, "brokerage"), ("account-cash", .us, "checking"),
                      ("account-savings", .us, "savings"), ("account-pension", .us, "401k"),
                      ("account-home", .example, "casa"), ("account-mortgage", .example, "mutuo-casa"),
                      ("account-closed", .example, "old-bank")])
    func accountPage(_ name: String, _ sample: ScreenLaunch.Sample, _ account: String) async throws {
        let id = AccountID(rawValue: account)
        try await keep(name, sample, .accounts, calculates: false) { model in
            model.navigation.showAccounts(selecting: id)
        }
        #if os(macOS)
        // All of it, as narrow as on iPhone.
        try await page(name + "-whole", launch: ScreenLaunch(sample, screen: .today, calculates: false),
                       size: CGSize(width: 402, height: 1_600)) { AccountDetailScreen(accountID: id) }
        #endif
    }

    /// What an account's page leaves to pages of their own: every trade, its
    /// years, every value; and what you own by kind of asset.
    @Test func pagesOverAnAccount() async throws {
        try await page("account-all-trades") { AccountTradesScreen(id: "brokerage") }
        try await page("account-income", .example) { AccountIncomeScreen(id: "directa") }
        try await page("account-all-values") { AccountValuesScreen(id: "savings") }
        try await page("allocation") { AllocationScreen() }
    }

    /// *Closed* opened in place.
    @Test func accountsWithClosedOpen() async throws {
        UserDefaults.standard.set(true, forKey: "accounts.showsClosed")
        defer { UserDefaults.standard.removeObject(forKey: "accounts.showsClosed") }
        let launch = ScreenLaunch(.example, screen: .today, calculates: false)
        // It's the page's last section.
        try await page("accounts-closed", launch: launch, size: CGSize(width: 402, height: 900)) {
            AccountsScreen(group: .cash).defaultScrollAnchor(.bottom)
        }
    }

    /// One thing an account holds: its price against what was paid, and its trades.
    @Test func holding() async throws {
        try await keep("holding", .us, .holding)
    }

    /// The Files page before and after made-up files were added
    /// (``PreviewFiles``), and Today after them.
    @Test func files() async throws {
        try await keep("files", .us, .files)
        try await keep("files-added", .us, .filesAdded, isReady: { $0.files.latest != nil && !$0.files.isAdding })
        let model = ScreenLaunch(.us, screen: .filesAdded).model()
        await model.start()
        while model.files.latest == nil { try await Task.sleep(for: .milliseconds(200)) }
        model.navigation.showToday()
        try await ScreenCapture.keep(root(model), named: "today-files-added") { true }
    }

    /// The Files page's sheets: an account's files, typing a value, setting a balance, and whose a file is.
    @Test func fileSheets() async throws {
        let model = ScreenLaunch(.us, screen: .filesAdded, calculates: false).model()
        await model.start()
        while model.files.latest == nil { try await Task.sleep(for: .milliseconds(200)) }
        var sheets: [(String, FilesSheet)] = [("files-account", .account("checking")), ("files-value", .value("401k")),
                                               ("files-balance", .balance("checking", nil))]
        if let waiting = model.files.overview().unfiled.first { sheets.append(("files-whose", .filing(waiting.id))) }
        for (name, sheet) in sheets {
            try await ScreenCapture.keep(FilesSheetView(sheet: sheet).appEnvironment(model), named: name) { true }
        }
        // One that's off, and the correction among the account's transactions.
        model.files.setBalance(16_700, of: "checking", on: "2026-12-31", saying: "Set")
        await model.files.settle()
        try await ScreenCapture.keep(FilesSheetView(sheet: .balance("checking", "2026-12-31")).appEnvironment(model),
                                     named: "files-balance-set") { true }
        try await ScreenCapture.keep(NavigationStack { AccountTransactionsScreen(id: "checking").appDestinations() }
            .appEnvironment(model), named: "files-balance-correction") { true }
    }

    @Test func addTrade() async throws {
        try await page("add-trade", stack: false) { AddTradeSheet(account: "brokerage", instrument: "vti") }
    }

    /// An account's transactions, to search.
    @Test func transactions() async throws {
        try await keep("transactions", .us, .transactions)
    }

    /// An account's form, with whether the budget counts it.
    @Test func editAccount() async throws {
        try await page("edit-account") { EditAccountSheet(accountID: "checking") }
    }

    @Test func newAccount() async throws {
        try await page("new-account") { NewAccountScreen() }
    }

    /// A wallet: its page, typing what was paid with it, and counting what's left.
    @Test(arguments: [("account-wallet", ScreenLaunch.Screen.walletAccount), ("cash-paid", .paidInCash),
                      ("cash-count", .countCash)])
    func cash(_ name: String, _ screen: ScreenLaunch.Screen) async throws {
        try await keep(name, .example, screen)
    }

    /// An account whose name and institution are longer than fit beside
    /// its value: the institution goes under the name and both wrap, and
    /// its value stays on one line in the column of the others'.
    @Test func accountsWithALongName() async throws {
        try await keep("accounts-long-name", .longAccountName, .accounts)
    }

    /// A US person's app, in dollars (``PreviewLibrary/us``), for the website
    /// and the App Store.
    @Test(arguments: [ScreenLaunch.Screen.today, .ahead, .budget, .accounts, .trying, .filesKnown])
    func usScreens(_ screen: ScreenLaunch.Screen) async throws {
        let name = switch screen {
        case .filesKnown: "files"
        default: screen.rawValue
        }
        // On the Mac the ideas beside the chart are worked out one after the
        // other.
        #if os(macOS)
        let settle: Duration = .seconds(screen == .ahead || screen == .trying ? 60 : 2)
        #else
        let settle: Duration = .seconds(2)
        #endif
        try await keep("us-" + name, .us, screen, settle: settle, isReady: { model in
            screen != .filesKnown || model.files.latest != nil && !model.files.isAdding
        })
    }

    /// First launch, with no library: each of its steps, with made-up
    /// answers, as ``ScreenLaunch`` opens it. It's ready once onboarding has
    /// taken the step. On the answer, the library is the one
    /// *Continue* leaves, and it waits for the answer.
    @Test(arguments: OnboardingStep.allCases)
    func firstLaunch(_ step: OnboardingStep) async throws {
        let model = ScreenLaunch(firstLaunchAt: step).model()
        try await ScreenCapture.keep(root(model), named: "first-launch-\(step.rawValue)") {
            model.navigation.requestedOnboardingStep == nil
                && (step != .answer || model.plans.checkInAnswer?.isRunning == false)
        }
    }

    /// What the bars on Today open.
    @Test func whatChanged() async throws {
        let valuator = Valuator(library: PreviewLibrary.us)
        let change = try #require(valuator.changeSinceLastCheckIn(asOf: .today()))
        try await page("what-changed", stack: true) {
            WhatChangedScreen(moved: valuator.whatMoved(change), today: .today())
        }
    }

    /// Today on first launch's day: the starting estimates as accounts.
    @Test func todayOnDayOne() async throws {
        try await keep("today-day-one", .dayOne, .today)
    }

    // Settings is in a sheet or a window of its own, so on the Mac it's drawn by itself.

    /// Settings as it opens, and on the Mac beside each of its pages. On
    /// iPhone and iPad its sheet, then the pages by themselves.
    @Test func settings() async throws {
        let pages = SettingsPage.allCases.filter { $0 != .categories && $0 != .general }
        #if os(macOS)
        let launch = ScreenLaunch(.example, screen: .today, calculates: false)
        let size = CGSize(width: 760, height: 620)
        try await page("settings", launch: launch, size: size, stack: false) { SettingsScreen() }
        for opened in pages {
            try await page("settings-\(opened.rawValue)", launch: launch, size: size, stack: false) {
                SettingsScreen(opening: opened)
            }
        }
        #else
        try await keep("settings", .example, .settings, calculates: false)
        for opened in pages {
            try await page("settings-\(opened.rawValue)", .example) { SettingsPageView(page: opened) }
        }
        #endif
    }

    @Test func categories() async throws {
        try await page("categories") { CategoriesScreen() }
        try await page("category") { CategoryEditor(category: PreviewLibrary.us.settings.category("travel")) }
        try await page("category-inside") {
            CategoryEditor(category: PreviewLibrary.us.settings.category("groceries"), listsInside: true)
        }
        try await page("rules") { RulesScreen() }
    }

    /// What shows while the app is locked.
    @Test func locked() async throws {
        let model = ScreenLaunch(.us, screen: .today, calculates: false).model()
        try await ScreenCapture.keep(LockedView(lock: model.lock).appEnvironment(model), named: "locked") { true }
    }

    #if os(macOS)
    /// The panel of the menu bar item.
    @Test func menuBar() async throws {
        let launch = ScreenLaunch(.us, screen: .today)
        try await page("menu-bar", launch: launch, size: CGSize(width: 320, height: 480), stack: false) { MenuBarPanel() }
    }
    #endif

    // With the eye on (UI.md, "Privacy"): amounts are placeholders, words
    // stay, and charts keep their shape with a relative value axis.

    @Test func todayWithAmountsHidden() async throws {
        try await keep("today-hidden", .example, .today, hidesAmounts: true)
    }

    @Test func aheadWithAmountsHidden() async throws {
        try await keep("ahead-hidden", .example, .ahead, hidesAmounts: true)
    }

    @Test func soFarWithAmountsHidden() async throws {
        try await keep("so-far-hidden", .example, .soFar, hidesAmounts: true)
    }

    @Test func budgetWithAmountsHidden() async throws {
        try await keep("budget-hidden", .us, .budget, hidesAmounts: true)
    }

    // MARK: Keeping a picture

    private func keep(_ name: String, _ sample: ScreenLaunch.Sample, _ screen: ScreenLaunch.Screen,
                      calculates: Bool = true, hidesAmounts: Bool = false,
                      settle: Duration = .seconds(2), prepare: (AppModel) -> Void = { _ in },
                      isReady: (AppModel) -> Bool = { _ in true }) async throws {
        let launch = ScreenLaunch(sample, screen: screen, calculates: calculates, hidesAmounts: hidesAmounts)
        let main = try #require(launch.library.settings.mainPlan)
        let model = launch.model()
        prepare(model)
        try await ScreenCapture.keep(root(model), named: name, settle: settle) {
            !calculates || model.plans.results(of: main) != nil && isReady(model) || model.plans.errors[main] != nil
        }
        #expect(model.plans.errors[main] == nil, "The main plan didn't calculate.")
    }

    /// A page drawn by itself, such as one the app shows in a sheet, which
    /// on the Mac is a window of its own.
    private func page(_ name: String, _ sample: ScreenLaunch.Sample = .us, calculates: Bool = false,
                      editing edit: (inout Library) -> Void = { _ in },
                      @ViewBuilder _ view: () -> some View) async throws {
        var launch = ScreenLaunch(sample, screen: .today, calculates: calculates)
        edit(&launch.library)
        try await page(name, launch: launch, view)
    }

    private func page(_ name: String, stack: Bool, @ViewBuilder _ view: () -> some View) async throws {
        try await page(name, launch: ScreenLaunch(.us, screen: .today, calculates: false), stack: stack, view)
    }

    private func page(_ name: String, launch: ScreenLaunch, size: CGSize = CGSize(width: 560, height: 800),
                      stack: Bool = true, @ViewBuilder _ view: () -> some View) async throws {
        let main = try #require(launch.library.settings.mainPlan)
        let model = launch.model()
        await model.start()
        let view = view()
        try await ScreenCapture.keep(content(view, stack: stack).appEnvironment(model), named: name, size: size) {
            !launch.calculates || model.plans.results(of: main) != nil || model.plans.errors[main] != nil
        }
    }

    @ViewBuilder
    private func content(_ view: some View, stack: Bool) -> some View {
        if stack {
            NavigationStack { view.appDestinations() }
        } else {
            view
        }
    }

    /// The window's content, as the app's own window has it.
    @ViewBuilder
    private func root(_ model: AppModel) -> some View {
        #if os(macOS)
        FixedMinimumSize(minWidth: 900, minHeight: 600) {
            RootView()
        }
        .appEnvironment(model)
        .task { await model.start() }
        #else
        RootView()
            .appEnvironment(model)
            .task { await model.start() }
        #endif
    }
}
