import Foundation
import Glance
import Model
import Testing
@testable import CanIRetireYet

/// The new design's places (UI.md, "The new design"): what opens a page of
/// today's design opens the place it's in.
@MainActor
struct NewDesignNavigationTests {
    private func navigation(_ layout: NavigationLayout = .tabs) -> AppNavigation {
        let navigation = AppNavigation()
        navigation.layout = layout
        navigation.isNewDesign = true
        return navigation
    }

    @Test func todayIsPlan() {
        let navigation = navigation()
        #expect(navigation.tab == .ahead && navigation.sidebarSelection == .plans)
        navigation.showSoFar()
        #expect(navigation.tab == .soFar)
        navigation.showToday()
        #expect(navigation.tab == .ahead && navigation.sidebarSelection == .plans)
    }

    @Test func accountsHaveTheirOwnTab() {
        let navigation = navigation()
        navigation.showAccount("conto-fineco")
        #expect(navigation.tab == .accounts && navigation.accountsPath.count == 1)
        #expect(navigation.todayPath.isEmpty)
        navigation.showAccounts()
        #expect(navigation.tab == .accounts && navigation.accountsPath.isEmpty)
        navigation.showMonths()
        #expect(navigation.tab == .soFar && navigation.budgetPath.count == 1)
    }

    @Test func thePlaceThatsOpenGoesBackToItsFirstPage() {
        let navigation = navigation()
        navigation.showAccount("conto-fineco")
        navigation.select(.plan)
        navigation.showSoFar()
        navigation.showPlan(at: PlanRoute(sheet: .newEvent))
        navigation.select(.accounts)
        #expect(navigation.accountsPath.count == 1)
        navigation.select(.accounts)
        #expect(navigation.accountsPath.isEmpty)
        navigation.accountsPart = .overTime
        navigation.select(.accounts)
        #expect(navigation.accountsPart == .now)
    }

    /// A page that isn't a link opens over the place that shows.
    @Test(arguments: [NavigationLayout.tabs, .sidebar])
    func aPagePushedOpensOverThePlaceThatShows(_ layout: NavigationLayout) {
        let navigation = navigation(layout)
        navigation.showAccounts()
        navigation.push(AccountsPage.trade("directa", nil))
        #expect(navigation.accountsPath.count == 1 && navigation.planPath.isEmpty)
        navigation.showBudget()
        navigation.push(AccountsPage.holding("directa", "vwce"))
        #expect(navigation.budgetPath.count == 1)
        navigation.showPlan()
        navigation.push(AccountsPage.details("directa"))
        #expect(navigation.planPath.count == 1)
    }

    @Test(arguments: [NavigationLayout.tabs, .sidebar])
    func aPageOfThePlanOpensOverPlan(_ layout: NavigationLayout) {
        let navigation = navigation(layout)
        navigation.showAccounts()
        navigation.showPlanPage(.somethingAhead)
        #expect(navigation.tab == .ahead && navigation.sidebarSelection == .plans && navigation.planPath.count == 1)
        navigation.showPlanPage(.pickDay)
        #expect(navigation.planPath.count == 1)
    }

    @Test(arguments: [NavigationLayout.tabs, .sidebar])
    func anotherPlanOrASheetOpensOverPlan(_ layout: NavigationLayout) {
        let navigation = navigation(layout)
        navigation.showPlan()
        #expect(navigation.tab == .ahead && navigation.sidebarSelection == .plans && navigation.planPath.isEmpty)
        navigation.showPlan("part-time-from-50")
        #expect(navigation.sidebarSelection == .plans && navigation.planPath.count == 1)
        navigation.showPlan(at: PlanRoute(sheet: .newEvent))
        #expect(navigation.planPath.count == 1 && navigation.planRoute?.sheet == .newEvent)
        navigation.showPlan()
        #expect(navigation.planPath.isEmpty)
    }

    @Test func thePlansPagesCloseWhenItsPickedAgain() {
        let navigation = navigation()
        navigation.planPath.append(PlanPage.group("groceries"))
        navigation.select(.accounts)
        #expect(navigation.planPath.count == 1)
        navigation.select(.plan)
        #expect(navigation.planPath.count == 1)
        navigation.select(.plan)
        #expect(navigation.planPath.isEmpty)
    }

    /// What opens So far opens Budget's year, and Budget again its latest month.
    @Test(arguments: [NavigationLayout.tabs, .sidebar])
    func soFarIsBudgetsYear(_ layout: NavigationLayout) {
        let navigation = navigation(layout)
        navigation.showSoFar(year: 2025)
        #expect(navigation.tab == .soFar && navigation.sidebarSelection == .soFar)
        #expect(navigation.budgetPlace == BudgetPlace(part: .year, year: 2025))
        #expect(navigation.soFarOpening == nil)
        navigation.showSoFarOverBudget(year: 2025)
        #expect(navigation.budgetPath.count == 1 && navigation.soFarOpening?.year == 2025)
        navigation.showBudget()
        #expect(navigation.budgetPlace == BudgetPlace() && navigation.budgetPath.isEmpty)
    }

    @Test func budgetPickedAgainGoesBackAStepAtATime() {
        let navigation = navigation()
        navigation.showBudget(BudgetPlace(month: "2026-03", showsCategories: true))
        navigation.budgetPath.append(PlanPage.group("groceries", month: "2026-03"))
        navigation.select(.budget)
        #expect(navigation.budgetPath.isEmpty && navigation.budgetPlace.month == "2026-03")
        navigation.select(.budget)
        #expect(navigation.budgetPlace == BudgetPlace(showsCategories: true))
        // The transactions' filter and search go too.
        navigation.showBudget(BudgetPlace(part: .transactions, filter: .notSorted, search: "bakery"))
        navigation.select(.budget)
        #expect(navigation.budgetPlace == BudgetPlace())
    }

    @Test func anotherPlaceInTheSidebarClosesBudgetsPages() {
        let navigation = navigation(.sidebar)
        navigation.showBudget()
        navigation.budgetPath.append(PlanPage.group("groceries"))
        navigation.sidebarSelection = .accounts
        #expect(navigation.budgetPath.isEmpty)
    }

    /// Life ahead, What if and each account have a row in the sidebar.
    @Test func aRowsPageOpensOverIt() {
        let navigation = navigation(.sidebar)
        navigation.sidebarSelection = .ideas
        navigation.push(PlanPage.somethingAhead)
        #expect(navigation.planPath.count == 1 && navigation.accountsPath.isEmpty)
        navigation.sidebarSelection = .account("directa")
        #expect(navigation.planPath.isEmpty)
        navigation.push(AccountsPage.holding("directa", "vwce"))
        #expect(navigation.accountsPath.count == 1)
    }

    @Test func aRowWhosePageIsGoneGivesWay() {
        let navigation = navigation(.sidebar)
        let library = PreviewLibrary.library
        navigation.sidebarSelection = .account("directa")
        navigation.libraryChanged(library, today: "2026-11-30")
        #expect(navigation.sidebarSelection == .account("directa"))
        var without = library
        without.accounts["directa"] = nil
        without.plans = [:]
        navigation.libraryChanged(without, today: "2026-11-30")
        #expect(navigation.sidebarSelection == .accounts)
        navigation.sidebarSelection = .life
        navigation.libraryChanged(library, today: "2026-11-30")
        #expect(navigation.sidebarSelection == .life)
        navigation.libraryChanged(without, today: "2026-11-30")
        #expect(navigation.sidebarSelection == .plans)
    }

    @Test func turningItOffLeavesNoRowBehind() {
        let navigation = navigation(.sidebar)
        navigation.sidebarSelection = .account("directa")
        navigation.isNewDesign = false
        #expect(navigation.sidebarSelection == .accounts)
        navigation.isNewDesign = true
        navigation.sidebarSelection = .ideas
        navigation.isNewDesign = false
        #expect(navigation.sidebarSelection == .plans)
    }

    @Test func turningItOffLeavesNoTabBehind() {
        let navigation = navigation()
        navigation.showAccounts()
        navigation.isNewDesign = false
        #expect(navigation.tab == .today)
    }

    @Test func theCheckInEndsOnPlanInTheSidebar() {
        let navigation = navigation(.sidebar)
        navigation.startCheckIn()
        #expect(navigation.sidebarSelection == .checkIn)
        navigation.finishCheckIn()
        #expect(navigation.sidebarSelection == .plans)
    }

    @Test func theSettingIsKeptOnTheDevice() throws {
        let suite = "new-design-tests"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defaults.removePersistentDomain(forName: suite)
        defer { defaults.removePersistentDomain(forName: suite) }
        let preferences = AppPreferences(defaults: defaults)
        #expect(preferences.usesNewDesign)
        preferences.usesNewDesign = false
        #expect(!AppPreferences(defaults: defaults).usesNewDesign)
    }

    @Test(arguments: [NavigationLayout.tabs, .sidebar])
    func addingClosesTheSheetAndOpensThePage(_ layout: NavigationLayout) {
        let navigation = navigation(layout)
        navigation.sheet = .add
        navigation.add(.balance, to: "casa")
        #expect(navigation.sheet == nil && navigation.accountsPath.count == 2)
        #expect(layout == .tabs ? navigation.tab == .accounts : navigation.sidebarSelection == .accounts)
        navigation.sheet = .add
        navigation.add(.somethingAhead)
        #expect(navigation.sheet == nil && navigation.planPath.count == 1)
        navigation.sheet = .add
        navigation.add(.account)
        #expect(navigation.sheet == .newAccount)
        navigation.sheet = .add
        navigation.add(.files)
        #expect(navigation.sheet == (layout == .tabs ? .importFile(nil) : nil))
        #expect(layout == .tabs || navigation.sidebarSelection == .importData)
    }

    @Test func finishingTheMonthClosesTheSheet() {
        let navigation = navigation(.sidebar)
        navigation.sheet = .add
        navigation.finishMonth()
        #expect(navigation.sheet == nil && navigation.sidebarSelection == .checkIn)
    }

    @Test func addingNamesTheMonth() {
        var status = CheckInStatus(lastCheckIn: "2026-10-31", nextCheckIn: "2026-11-30", daysUntilDue: -1, isDue: true)
        let english = Locale(identifier: "en_US")
        #expect(CalmWords.checkIn(status, locale: english) == "Finish November")
        status.openDate = "2026-11-30"
        #expect(CalmWords.checkIn(status, locale: english) == "Continue November")
        status = CheckInStatus(lastCheckIn: "2026-11-30", nextCheckIn: "2026-12-31", daysUntilDue: 20, isDue: false)
        #expect(CalmWords.checkIn(status, locale: english) == "Check In Now" && !CalmWords.finishesMonth(status))
        status = CheckInStatus(lastCheckIn: nil, nextCheckIn: "2026-11-30", daysUntilDue: 0, isDue: true)
        #expect(CalmWords.checkIn(status, locale: english) == "Check In Now" && !CalmWords.finishesMonth(status))
    }

    /// On the Mac Settings is a window, so there's no sheet to wait for.
    @Test func settingsGoesOnToAPlaceOfTheApp() {
        let navigation = AppNavigation()
        navigation.isNewDesign = true
        navigation.closeSettings { $0.showPlan(at: PlanRoute(exportsCalculations: true)) }
        #expect(navigation.sheet == nil && navigation.planPath.count == 1)
        #expect(navigation.planRoute?.exportsCalculations == true)
    }

    /// The widget for it opens it over whatever shows, but not over an open
    /// month that isn't saved yet.
    @Test func paidInCashOpensOverTheApp() {
        let navigation = navigation()
        navigation.payInCash()
        #expect(navigation.sheet == .cash)
        navigation.sheet = nil
        navigation.startCheckIn()
        navigation.payInCash()
        #expect(navigation.sheet == nil && navigation.isCheckInPresented)
    }

    /// The widgets show the month Budget opens on, against its budget, in
    /// the design the app shows.
    @Test func theWidgetsFollowTheBudgetAndTheDesign() throws {
        let suite = "new-design-widgets-tests"
        UserDefaults(suiteName: suite)?.removePersistentDomain(forName: suite)
        let model = AppModel.preview(defaults: suite)
        #expect(model.navigation.isNewDesign)
        #expect(try #require(model.widgets.snapshot()).usesNewDesign == true)
        let inputs = model.widgets.inputs
        model.preferences.usesNewDesign.toggle()
        defer { model.preferences.usesNewDesign.toggle() }
        #expect(model.widgets.inputs != inputs)
        let snapshot = try #require(model.widgets.snapshot())
        #expect(snapshot.usesNewDesign == false)
        let budget = try #require(snapshot.budget)
        let month = model.budgets.month(model.budgets.latestMonth)
        // The Mac's menu bar says the day as the widgets do.
        let locale = Locale(identifier: "en_US")
        let stop = try #require(model.widgets.stop(locale: locale))
        #expect(stop == model.widgets.snapshot()?.stop(on: .today(), locale: locale))
        #expect(budget.month == month.month && budget.kept == month.kept && budget.spent == month.spent)
    }
}
