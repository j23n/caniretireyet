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
    /// Every part of the main plan: your last Monday with the plan's chart,
    /// the tiles, and your life ahead with when you stop on it.
    @Test func wholePlan() async throws {
        try await keep("whole-plan", .example, .wholePlan)
    }

    /// Before it's calculated: the chapters without their money.
    @Test func wholePlanBeforeCalculating() async throws {
        try await keep("whole-plan-uncalculated", .example, .wholePlan, calculates: false)
    }

    /// The whole plan with the age lever two years sooner: on iPhone its
    /// sheet, with *With these levers*; on the Mac the levers beside your date.
    @Test func levers() async throws {
        try await keep("levers", .example, .whatIf)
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

    /// *All Accounts*, with the net worth chart and the allocation, and
    /// *Money In and Out*.
    @Test(arguments: [ScreenLaunch.Screen.allAccounts, .months])
    func accountPages(_ screen: ScreenLaunch.Screen) async throws {
        try await keep(screen == .months ? "months" : "all-accounts", .example, screen)
    }

    /// An account whose name and institution are longer than fit beside
    /// its value: the institution goes under the name and both wrap, and
    /// its value stays on one line in the column of the others'.
    @Test func accountsWithALongName() async throws {
        try await keep("all-accounts-long-name", .longAccountName, .allAccounts)
    }

    /// A US person's app, in dollars (``PreviewLibrary/us``), for the
    /// website and the App Store: Plan with what each group costs in time,
    /// Budget, the accounts, what if, and the life ahead.
    @Test(arguments: [ScreenLaunch.Screen.plan, .budget, .accounts, .ideas, .lifeAhead])
    func usScreens(_ screen: ScreenLaunch.Screen) async throws {
        let names: [ScreenLaunch.Screen: String] = [.ideas: "what-if", .lifeAhead: "life"]
        try await keep("us-" + (names[screen] ?? screen.rawValue), .us, screen,
                       settle: screen == .ideas ? .seconds(12) : .seconds(2), isReady: { model in
            screen != .plan || model.plans.results(of: "base")?.groupTimes != nil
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

    /// Plan on the tour's day: the rough amounts to replace, and the yearly
    /// notes offered.
    @Test func planOnDayOne() async throws {
        try await keep("plan-day-one", .dayOne, .plan)
    }

    /// Budget (a month, every category, the year, the transactions, one of
    /// them, splitting it, sorting and a sorted month), what a month still
    /// needs at its end, what the "+" adds, a bank's file, and Accounts, now
    /// and over time, with one account, typing a balance, adding one, an
    /// account with trades, a holding and a trade.
    @Test(arguments: [ScreenLaunch.Screen.budget, .budgetCategories, .budgetYear, .budgetLines, .budgetLine,
                      .budgetSplit, .budgetSort, .monthSorted, .checkIn, .add, .paidInCash, .countCash, .files, .accounts,
                      .accountsOverTime, .cashAccount, .typedBalance, .addAccount, .tradesAccount, .holding, .addTrade])
    func budgetAndAccounts(_ screen: ScreenLaunch.Screen) async throws {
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
        try await keep(names[screen] ?? screen.rawValue, .example, screen)
    }

    /// Changing the budget: groceries 30 a month less.
    @Test func budgetChange() async throws {
        try await keep("budget-change", .example, .budgetChange, settle: .seconds(8), prepare: { model in
            model.trials.change("base") { plan in
                let saved = plan.spending
                plan.spending.setBudget(saved.amount(of: "groceries", .working) - 360, of: "groceries", from: saved)
            }
            #expect(model.trials.trial != nil)
        })
    }

    /// Budget with amounts hidden: blocks of one size, bars without a length.
    @Test func budgetWithAmountsHidden() async throws {
        try await keep("budget-hidden", .example, .budget, hidesAmounts: true)
    }

    /// What a US person pays every month: the other example has one month of
    /// transactions.
    @Test func regularPayments() async throws {
        try await keep("budget-regular", .us, .budgetRegular)
    }

    /// The settings, the categories and Plus. Settings is in a sheet or a
    /// window of its own, so the pages are drawn by themselves.
    @Test func settings() async throws {
        func keep(_ page: some View, _ name: String, hasPlus: Bool = true) async throws {
            var launch = ScreenLaunch(.example, screen: .settings, calculates: false)
            launch.hasPlus = hasPlus
            let model = launch.model()
            await model.start()
            try await ScreenCapture.keep(NavigationStack { page }.appEnvironment(model), named: name) { true }
        }
        try await keep(SettingsHomeScreen(), "settings")
        try await keep(CategoriesPage(), "categories")
        try await keep(CategoryEditorPage(category: LibrarySettings().category("groceries")), "category")
        try await keep(PlusPage(), "plus", hasPlus: false)
        #if os(macOS)
        try await keep(MenuBarPanel(), "menu-bar")
        #endif
    }

    /// What October changed, once its day is worked out.
    @Test func monthClosed() async throws {
        try await keep("month-closed", .example, .monthClosed, isReady: { model in
            model.plans.checkInAnswer?.isRunning == false
        })
    }

    /// Plan, and one group of its spending, with the time each group costs
    /// worked out.
    @Test(arguments: [ScreenLaunch.Screen.plan, .spendingGroup])
    func plan(_ screen: ScreenLaunch.Screen) async throws {
        let name = screen == .plan ? "plan" : "group"
        try await keep(name, .example, screen, isReady: { model in
            model.plans.results(of: "base")?.groupTimes != nil
        })
    }

    /// The other pages of the plan. Some work out their futures once the
    /// plan is calculated.
    @Test(arguments: [ScreenLaunch.Screen.lifeAhead, .laterMonth, .plans, .howSure, .mix, .ideas, .somethingAhead,
                      .pickDay, .going])
    func planPages(_ screen: ScreenLaunch.Screen) async throws {
        let names: [ScreenLaunch.Screen: String] = [.lifeAhead: "life", .laterMonth: "later", .howSure: "sure",
                                                      .somethingAhead: "something-ahead", .pickDay: "pick"]
        let isQuick = [.lifeAhead, .laterMonth, .mix, .going].contains(screen)
        try await keep(names[screen] ?? screen.rawValue, .example, screen,
                       settle: isQuick ? .seconds(2) : .seconds(12))
    }

    /// Plan with amounts hidden: blocks of one size.
    @Test func planWithAmountsHidden() async throws {
        try await keep("plan-hidden", .example, .plan, hidesAmounts: true)
    }

    /// The bar of a change being tried, over Budget: spending 1,200 a year less.
    @Test func trial() async throws {
        try await keep("trial", .example, .budget, settle: .seconds(8), prepare: { model in
            model.trials.change("base") { $0.spending.add(-1_200) }
            #expect(model.trials.trial != nil)
        })
    }

    /// The blocks and buttons (``BlockSamples``): light, dark, with
    /// amounts hidden, and at a large text size, as a list.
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

    @Test func wholePlanWithAmountsHidden() async throws {
        try await keep("whole-plan-hidden", .example, .wholePlan, hidesAmounts: true)
    }

    @Test func soFarWithAmountsHidden() async throws {
        try await keep("so-far-hidden", .example, .soFar, hidesAmounts: true)
    }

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
