import Model
import Planner
import SwiftUI
import Testing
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

    /// What if with the age lever two years sooner: on iPhone its sheet,
    /// with *With these levers*; on the Mac the levers beside your date.
    @Test func whatIf() async throws {
        try await keep("what-if", .example, .whatIf)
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

    /// The accounts, with the net worth chart and the allocation.
    @Test func accounts() async throws {
        try await keep("accounts", .example, .accounts)
    }

    /// A trades account's details: its holdings, its trades by month in
    /// place of its values, its income and gains, and its statements.
    @Test func tradesAccount() async throws {
        try await keep("account-trades", .example, .tradesAccount)
    }

    /// A current account's details: its values with money in, money out and
    /// what moved between your own accounts.
    @Test func cashAccount() async throws {
        try await keep("account-cash", .example, .cashAccount)
    }

    /// An account whose name and institution are longer than fit beside
    /// its value: the institution goes under the name and both wrap, and
    /// its value stays on one line in the column of the others'. On iPhone
    /// the accounts list; on the Mac *All Accounts*.
    @Test func accountsWithALongName() async throws {
        try await keep("accounts-long-name", .longAccountName, .accounts)
    }

    /// The October check-in under way (`CheckInPreviewData`), after this
    /// month's files were imported: net worth and its change, the accounts
    /// the files updated and those they didn't. On iPhone in a full-screen
    /// cover; on the Mac the sidebar's Check-in page.
    @Test func checkIn() async throws {
        try await keep("check-in", .example, .checkIn)
    }

    /// A US person's app, in dollars (``PreviewLibrary/us``), for the
    /// website and the App Store: Plan with what each group costs in time,
    /// Budget, the accounts, what if, and the life ahead.
    @Test(arguments: [ScreenLaunch.Screen.ahead, .budget, .accounts, .ideas, .lifeAhead])
    func usScreens(_ screen: ScreenLaunch.Screen) async throws {
        let names: [ScreenLaunch.Screen: String] = [.ahead: "plan", .ideas: "what-if", .lifeAhead: "life"]
        try await keep("us-" + (names[screen] ?? screen.rawValue), .us, screen, newDesign: true,
                       settle: screen == .ideas ? .seconds(12) : .seconds(2), isReady: { model in
            screen != .ahead || model.plans.results(of: "base")?.groupTimes != nil
        })
    }

    /// First launch, with no library: each step of the tour, with made-up
    /// answers, as ``ScreenLaunch`` opens it. It's ready once onboarding has
    /// taken the step. From the answer on, the library is the one *See My
    /// Answer* leaves, and the answer step waits for the answer.
    @Test(arguments: OnboardingStep.allCases)
    func firstLaunch(_ step: OnboardingStep) async throws {
        let model = ScreenLaunch(firstLaunchAt: step).model()
        try await ScreenCapture.keep(root(model), named: "first-launch-\(step.rawValue)") {
            model.navigation.requestedOnboardingStep == nil
                && (step != .answer || model.plans.checkInAnswer?.isRunning == false)
        }
    }

    /// Today on the tour's day: the starting estimates as accounts.
    @Test func todayOnDayOne() async throws {
        try await keep("today-day-one", .dayOne, .today)
    }

    /// The new design's Plan on the tour's day: the rough amounts to replace,
    /// and the yearly notes offered.
    @Test func newDesignPlanOnDayOne() async throws {
        try await keep("new-plan-day-one", .dayOne, .ahead, newDesign: true)
    }

    /// The new design's Budget (a month, every category, the year, the
    /// transactions, one of them, splitting it, sorting and a sorted month),
    /// what a month still needs at its end, what the "+" adds, a bank's file,
    /// and its Accounts, now and over time, with one account, typing a
    /// balance, adding one, an account with trades, a holding and a trade.
    @Test(arguments: [ScreenLaunch.Screen.budget, .budgetCategories, .budgetYear, .budgetLines, .budgetLine,
                      .budgetSplit, .budgetSort, .monthSorted, .checkIn, .add, .paidInCash, .countCash, .files, .accounts,
                      .accountsOverTime, .cashAccount, .typedBalance, .addAccount, .tradesAccount, .holding, .addTrade])
    func newDesign(_ screen: ScreenLaunch.Screen) async throws {
        let names: [ScreenLaunch.Screen: String] = [.budgetCategories: "budget-categories",
                                                    .budgetYear: "budget-year",
                                                    .budgetLines: "budget-lines",
                                                    .budgetLine: "budget-line", .budgetSplit: "budget-split",
                                                    .budgetSort: "budget-sort",
                                                    .monthSorted: "month-sorted", .checkIn: "month-end",
                                                    .paidInCash: "cash", .countCash: "wallet",
                                                    .accountsOverTime: "accounts-over-time",
                                                    .cashAccount: "account", .typedBalance: "balance",
                                                    .addAccount: "account-kinds",
                                                    .tradesAccount: "broker", .addTrade: "trade"]
        try await keep("new-" + (names[screen] ?? screen.rawValue), .example, screen, newDesign: true)
    }

    /// Changing the budget: groceries 30 a month less.
    @Test func newDesignBudgetChange() async throws {
        try await keep("new-budget-change", .example, .budgetChange, newDesign: true, settle: .seconds(8),
                       prepare: { model in
            model.trials.change("base") { plan in
                let saved = plan.spending
                plan.spending.setBudget(saved.amount(of: "groceries", .working) - 360, of: "groceries", from: saved)
            }
            #expect(model.trials.trial != nil)
        })
    }

    /// Budget with amounts hidden: blocks of one size, bars without a length.
    @Test func newDesignBudgetWithAmountsHidden() async throws {
        try await keep("new-budget-hidden", .example, .budget, hidesAmounts: true, newDesign: true)
    }

    /// What a US person pays every month: the other example has one month of
    /// transactions.
    @Test func newDesignRegularPayments() async throws {
        try await keep("new-budget-regular", .us, .budgetRegular, newDesign: true)
    }

    /// The new design's settings, categories and Plus. Settings is in a
    /// sheet or a window of its own, so the pages are drawn by themselves.
    @Test func newDesignSettings() async throws {
        func keep(_ page: some View, _ name: String, hasPlus: Bool = true) async throws {
            var launch = ScreenLaunch(.example, screen: .settings, calculates: false)
            launch.usesNewDesign = true
            launch.hasPlus = hasPlus
            let model = launch.model()
            await model.start()
            try await ScreenCapture.keep(NavigationStack { page }.appEnvironment(model), named: name) { true }
        }
        try await keep(SettingsHomeScreen(), "new-settings")
        try await keep(CategoriesPage(), "new-categories")
        try await keep(CategoryEditorPage(category: LibrarySettings().category("groceries")), "new-category")
        try await keep(PlusPage(), "new-plus", hasPlus: false)
        #if os(macOS)
        try await keep(MenuBarPanel(), "new-menu-bar")
        #endif
    }

    /// What October changed, once its day is worked out.
    @Test func newDesignMonthClosed() async throws {
        try await keep("new-month-closed", .example, .monthClosed, newDesign: true, isReady: { model in
            model.plans.checkInAnswer?.isRunning == false
        })
    }

    /// The new design's Plan, and one group of its spending, with the time
    /// each group costs worked out.
    @Test(arguments: [ScreenLaunch.Screen.ahead, .spendingGroup])
    func newDesignPlan(_ screen: ScreenLaunch.Screen) async throws {
        let name = screen == .ahead ? "new-plan" : "new-group"
        try await keep(name, .example, screen, newDesign: true, isReady: { model in
            model.plans.results(of: "base")?.groupTimes != nil
        })
    }

    /// The new design's other pages of the plan. Some work out their futures
    /// once the plan is calculated.
    @Test(arguments: [ScreenLaunch.Screen.lifeAhead, .laterMonth, .plans, .howSure, .mix, .ideas, .somethingAhead,
                      .pickDay, .going])
    func newDesignPlanPages(_ screen: ScreenLaunch.Screen) async throws {
        let names: [ScreenLaunch.Screen: String] = [.lifeAhead: "life", .laterMonth: "later", .howSure: "sure",
                                                      .somethingAhead: "ahead", .pickDay: "pick"]
        let isQuick = [.lifeAhead, .laterMonth, .mix, .going].contains(screen)
        try await keep("new-" + (names[screen] ?? screen.rawValue), .example, screen, newDesign: true,
                       settle: isQuick ? .seconds(2) : .seconds(12))
    }

    /// Plan with amounts hidden: blocks of one size.
    @Test func newDesignPlanWithAmountsHidden() async throws {
        try await keep("new-plan-hidden", .example, .ahead, hidesAmounts: true, newDesign: true)
    }

    /// The bar of a change being tried, over Budget: spending 1,200 a year less.
    @Test func newDesignTrial() async throws {
        try await keep("new-trial", .example, .budget, newDesign: true, settle: .seconds(8), prepare: { model in
            model.trials.change("base") { $0.spending.add(-1_200) }
            #expect(model.trials.trial != nil)
        })
    }

    /// The new design's blocks and buttons (``BlockSamples``): light, dark,
    /// with amounts hidden, and at a large text size, as a list.
    @Test func blocks() async throws {
        let samples = BlockSamples().previewEnvironment()
        let size = CGSize(width: 460, height: 900)
        try await ScreenCapture.keep(samples, named: "blocks", size: size) { true }
        try await ScreenCapture.keep(samples.environment(\.colorScheme, .dark), named: "blocks-dark",
                                     size: size) { true }
        try await ScreenCapture.keep(samples.redacted(reason: .privacy), named: "blocks-hidden", size: size) { true }
        try await ScreenCapture.keep(samples.environment(\.dynamicTypeSize, .accessibility2), named: "blocks-large",
                                     size: size) { true }
    }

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

    private func keep(_ name: String, _ sample: ScreenLaunch.Sample, _ screen: ScreenLaunch.Screen,
                      calculates: Bool = true, hidesAmounts: Bool = false, newDesign: Bool = false,
                      settle: Duration = .seconds(2), prepare: (AppModel) -> Void = { _ in },
                      isReady: (AppModel) -> Bool = { _ in true }) async throws {
        var launch = ScreenLaunch(sample, screen: screen, calculates: calculates, hidesAmounts: hidesAmounts)
        launch.usesNewDesign = newDesign
        let main = try #require(launch.library.settings.mainPlan)
        let model = launch.model()
        prepare(model)
        try await ScreenCapture.keep(root(model), named: name, settle: settle) {
            !calculates || model.plans.results(of: main) != nil && isReady(model) || model.plans.errors[main] != nil
        }
        #expect(model.plans.errors[main] == nil, "The main plan didn't calculate.")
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
