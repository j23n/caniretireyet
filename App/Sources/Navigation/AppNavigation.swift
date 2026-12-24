import Foundation
import Model
import Observation
import SwiftUI
import Tracker
#if os(macOS)
import AppKit
#endif

/// The iPhone's tabs (UI.md, "Navigation").
enum AppTab: String, Hashable, Sendable, CaseIterable {
    case today
    /// How you've been doing: the year, the savings rate, money in and out.
    case soFar
    /// The plan: your date, what if, your life ahead.
    case ahead
    /// The accounts, a tab of their own in the new design only.
    case accounts
}

/// A place in the Mac and iPad sidebar (UI.md, "Navigation").
enum SidebarItem: Hashable, Sendable {
    case today
    case soFar
    case checkIn
    /// Every account, with the net-worth chart and the allocation.
    case accounts
    /// One group's accounts, open and closed, under the sidebar's *All
    /// Accounts*.
    case accountGroup(AccountGroup)
    case plan(PlanID)
    /// Ahead: the main plan, or the first; "create your first plan" when
    /// there are none. The sidebar replaces it with the plan's own row once
    /// one exists.
    case plans
    /// *Money In and Out*: each check-in's months of the cash and savings
    /// accounts and tax pots.
    case months
    case importData
    /// The new design's pages with a row of their own: your life ahead,
    /// what if, and an account.
    case life, ideas
    case account(AccountID)
    case instruments
    case sync

    /// The plan of a ``plan(_:)`` row.
    var plan: PlanID? {
        if case .plan(let id) = self { id } else { nil }
    }
}

/// A sheet presented over the whole app.
enum AppSheet: Hashable, Sendable, Identifiable {
    /// Settings, on iPhone and iPad (the Mac has the Settings window).
    case settings
    /// The add-account flow (⌘N).
    case newAccount
    /// What the "+" of the new design adds.
    case add
    /// What was paid in cash, from the widget for it.
    case cash
    /// An import, optionally of a file dropped on the window (⌘⇧I). On the
    /// Mac and iPad the import is a sidebar page instead.
    case importFile(URL?)

    var id: String {
        switch self {
        case .settings: "settings"
        case .newAccount: "newAccount"
        case .add: "add"
        case .cash: "cash"
        case .importFile(let url): "import \(url?.absoluteString ?? "")"
        }
    }
}

/// A page pushed on Today's stack on iPhone, where the accounts live
/// now that they have no tab: the list, from the net worth row.
enum TodayPage: Hashable, Sendable {
    case accounts
    /// *Money In and Out*.
    case months
}

/// Where in a plan to open (``AppNavigation/planRoute``): a sheet over Ahead.
struct PlanRoute: Hashable, Sendable {
    /// A sheet Ahead opens.
    enum Sheet: Hashable, Sendable {
        case targetMix
        /// What if, on iPhone; on the Mac and iPad it's on the page.
        case whatIf
        /// A new event, with *With this change*.
        case newEvent
    }

    /// The plan that takes it; `nil` is the main plan.
    var plan: PlanID?
    var sheet: Sheet?
    /// Whether it opens *Export Calculations…*.
    var exportsCalculations = false
}

/// A page pushed on the new design's Plan.
enum PlanPage: Hashable, Sendable {
    /// Today's Ahead: every part of a plan. `nil` is the main plan.
    case whole(PlanID?)
    /// One group of spending, in `month` or the latest one.
    case group(CategoryID, month: YearMonth? = nil)
    /// Who pays for your life, part by part, and what happens in each.
    case life
    /// A month at an age once you've stopped.
    case laterMonth
    /// Every plan with its day.
    case plans
    /// The futures the day works in.
    case howSure
    /// Shares and bonds until you stop and after.
    case mix
    /// What if: ideas to try.
    case ideas
    /// Something to pay for, once or every month.
    case somethingAhead
    /// What stopping at an age you pick would take.
    case pickDay
    /// How the day moved, and the milestones.
    case going
}

/// What the new design's Budget shows: a month or a year.
struct BudgetPlace: Hashable, Sendable {
    enum Part: Hashable, Sendable {
        case month, year, transactions
    }

    var part: Part = .month
    /// `nil` is the latest month with something to show.
    var month: YearMonth?
    /// `nil` is the latest year.
    var year: Int?
    /// Whether a month shows every category, not only the groups.
    var showsCategories = false
    /// Which of a month's transactions show, and what's searched for.
    var filter: BudgetLineFilter = .all
    var search = ""
    /// The transaction beside the list, where there's room for it.
    var line: BankLineKey?
}

/// A page pushed on the new design's Budget.
enum BudgetPage: Hashable, Sendable {
    /// Changing the plan's budgets.
    case change
    /// One transaction.
    case transaction(BankLineKey)
    /// Splitting one over two categories.
    case split(BankLineKey)
    /// Sorting a month's spending that has no category.
    case sort(YearMonth)
    /// What's paid every month and once a year.
    case regular
    /// Today's So far: the savings rate and the year against the plan.
    case soFar
}

/// What the new design's Accounts shows.
enum AccountsPart: Hashable, Sendable {
    case now, overTime
}

/// A page pushed on the new design's Accounts.
enum AccountsPage: Hashable, Sendable {
    /// The accounts of one part of what you have.
    case part(HavePart)
    /// Everything about an account: today's page for it.
    case details(AccountID)
    /// All of an account's transactions.
    case transactions(AccountID)
    /// Typing what an account is worth.
    case balance(AccountID)
    /// Counting what's left in a wallet, and typing what was paid from it.
    case count(AccountID), pay(AccountID)
    /// One thing an account holds.
    case holding(AccountID, InstrumentID)
    /// Typing a trade, of an instrument when it's given.
    case trade(AccountID, InstrumentID?)
    /// Today's instruments and their prices.
    case prices
}

/// Which navigation the root view shows.
enum NavigationLayout: Hashable, Sendable {
    /// A tab bar: iPhone, and iPad in compact width.
    case tabs
    /// A sidebar with a content area: Mac, and iPad in regular width.
    case sidebar
}

/// Where the user is in the app, shared by the root view, menu commands and
/// screens that link elsewhere. Screens call the methods (``startCheckIn()``,
/// ``showAccount(_:)``, …), which work in either layout.
@Observable @MainActor
final class AppNavigation {
    /// Set by the root view.
    var layout: NavigationLayout = .sidebar
    /// Whether the new design's frame shows (``CalmRoot``): Ahead's tab is
    /// Plan, So far's is Budget, and the accounts have their own. It has no
    /// Today; what opened it opens Plan. Set from the device's setting.
    var isNewDesign = false {
        didSet {
            guard isNewDesign != oldValue else { return }
            if isNewDesign {
                if tab == .today { tab = .ahead }
                if sidebarSelection == .today { sidebarSelection = .plans }
                return
            }
            if tab == .accounts { tab = .today }
            switch sidebarSelection {
            case .life, .ideas: sidebarSelection = .plans
            case .account: sidebarSelection = .accounts
            default: break
            }
        }
    }
    var tab: AppTab = .today
    var sidebarSelection: SidebarItem? = .today {
        didSet {
            // The new design's Accounts tab keeps its own place.
            guard sidebarSelection != oldValue, !(isNewDesign && layout == .tabs) else { return }
            accountsPath = NavigationPath()
            planPath = NavigationPath()
            budgetPath = NavigationPath()
        }
    }
    /// The pages pushed over the accounts in the sidebar layout, *All
    /// Accounts* or a group, and on the new design's Accounts: an account's
    /// detail (an `AccountID`). Selecting another sidebar place clears it.
    var accountsPath = NavigationPath()
    /// The pages pushed on the new design's Plan (``PlanPage``).
    var planPath = NavigationPath()
    /// The group beside the new design's Plan, where there's room for it;
    /// `nil` for the largest.
    var planGroup: CategoryID?
    /// The pages pushed on the new design's Budget (``PlanPage/group(_:month:)``,
    /// ``BudgetPage``).
    var budgetPath = NavigationPath()
    /// The month or the year the new design's Budget shows.
    var budgetPlace = BudgetPlace()
    /// Whether the new design's Accounts shows now or over time.
    var accountsPart = AccountsPart.now
    /// The pages pushed on Today's stack (iPhone): the accounts (a
    /// ``TodayPage``) and an account's detail (an `AccountID`).
    var todayPath = NavigationPath()
    /// Where So far opens, once (``showSoFar(year:)``); `nil` keeps the
    /// year it shows.
    var soFarOpening: SoFarOpening?
    /// The plan Ahead shows; `nil` for the main (or first) plan.
    var selectedPlan: PlanID?
    var sheet: AppSheet?
    /// Whether the sheet shows *Sync & backups*, pushed on its stack: with
    /// tabs ``show(_:)`` opens it in Settings, as from its row, which is
    /// where it is on iPhone, or over an import, which stays as it was under
    /// it. Going back clears it.
    var showsSyncInSheet = false
    /// The check-in as a full-screen sheet (tab layout); in the sidebar
    /// layout it's the Check-in page.
    var isCheckInPresented = false
    /// Whether the open check-in is saved: its saved page shows, and a
    /// link closes it (``waitsForCheckIn(then:)``).
    var isCheckInSaved = false
    /// A place in a plan to open once (``showPlan(_:at:)``): the plan's
    /// screen takes it when it appears, or at once when it's already open,
    /// and clears it.
    var planRoute: PlanRoute?
    /// A month whose lines *Money In and Out* opens, once
    /// (``showMonth(_:)``): the screen takes it and clears it.
    var monthRoute: MonthRoute?
    /// Whether first launch goes on once its library is open, with the
    /// answer, files and notes: *See My Answer* sets it, and the root view
    /// shows `OnboardingScreen` until its *Start* clears it.
    var finishesOnboarding = false
    /// The step of first launch `OnboardingScreen` opens on (``ScreenLaunch``);
    /// it clears it once taken.
    var requestedOnboardingStep: OnboardingStep?

    /// Opens the check-in: full screen with tabs, the Check-in page with a sidebar.
    func startCheckIn() {
        if !isCheckInPresented { isCheckInSaved = false }
        switch layout {
        case .tabs: isCheckInPresented = true
        case .sidebar: sidebarSelection = .checkIn
        }
    }

    /// Closes the full-screen check-in, or leaves the Check-in page for Today.
    func finishCheckIn() {
        isCheckInPresented = false
        isCheckInSaved = false
        if sidebarSelection == .checkIn { sidebarSelection = isNewDesign ? .plans : .today }
    }

    /// Closes the check-in, then goes on with `next`, e.g. to open the plan.
    /// On iPhone the check-in is a full-screen cover: it closes first.
    func finishCheckIn(then next: @escaping @MainActor @Sendable (AppNavigation) -> Void) {
        finishCheckIn()
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            next(self)
        }
    }

    func showToday() {
        if waitsForCheckIn(then: { $0.showToday() }) { return }
        guard !isNewDesign else {
            showPlan()
            return
        }
        tab = .today
        todayPath = NavigationPath()
        sidebarSelection = .today
    }

    /// Whether a place waits for the full-screen check-in (tab layout),
    /// which can only be saved or cancelled: a link or a widget opens
    /// nothing while it's unsaved. Once it's saved, the link closes it
    /// first, then `next` opens the place.
    private func waitsForCheckIn(then next: @escaping @MainActor @Sendable (AppNavigation) -> Void) -> Bool {
        guard isCheckInPresented else { return false }
        if isCheckInSaved { finishCheckIn(then: next) }
        return true
    }

    /// Shows So far at `year`, or at the latest year. This and the places
    /// below wait for the full-screen check-in (``waitsForCheckIn(then:)``).
    /// In the new design it's Budget's year.
    func showSoFar(year: Int? = nil) {
        if waitsForCheckIn(then: { $0.showSoFar(year: year) }) { return }
        guard !isNewDesign else {
            showBudget(BudgetPlace(part: .year, year: year))
            return
        }
        soFarOpening = SoFarOpening(year: year)
        budgetPath = NavigationPath()
        tab = .soFar
        sidebarSelection = .soFar
    }

    /// Shows the new design's Budget at `place`.
    func showBudget(_ place: BudgetPlace = BudgetPlace()) {
        if waitsForCheckIn(then: { $0.showBudget(place) }) { return }
        budgetPlace = place
        budgetPath = NavigationPath()
        tab = .soFar
        sidebarSelection = .soFar
    }

    /// Pushes today's So far, at `year`, over the new design's Budget.
    func showSoFarOverBudget(year: Int) {
        soFarOpening = SoFarOpening(year: year)
        budgetPath.append(BudgetPage.soFar)
    }

    /// Shows an account's detail, pushed over the accounts: on iPhone on
    /// Today's stack, in the sidebar over *All Accounts*.
    func showAccount(_ id: AccountID) {
        if waitsForCheckIn(then: { $0.showAccount(id) }) { return }
        switch layout {
        case .tabs where isNewDesign:
            tab = .accounts
            var path = NavigationPath()
            path.append(id)
            accountsPath = path
        case .tabs:
            tab = .today
            var path = NavigationPath()
            path.append(TodayPage.accounts)
            path.append(id)
            todayPath = path
        case .sidebar:
            sidebarSelection = .accounts
            var path = NavigationPath()
            path.append(id)
            accountsPath = path
        }
    }

    /// Shows *Money In and Out*: on iPhone pushed on Today's stack, in the
    /// sidebar its own page.
    func showMonths() {
        if waitsForCheckIn(then: { $0.showMonths() }) { return }
        switch layout {
        case .tabs where isNewDesign:
            tab = .soFar
            var path = NavigationPath()
            path.append(TodayPage.months)
            budgetPath = path
        case .tabs:
            tab = .today
            var path = NavigationPath()
            path.append(TodayPage.months)
            todayPath = path
        case .sidebar:
            sidebarSelection = .months
        }
    }

    /// Shows an account's month over *Money In and Out*, closing a sheet
    /// that's in the way.
    func showMonth(_ route: MonthRoute) {
        if waitsForCheckIn(then: { $0.showMonth(route) }) { return }
        sheet = nil
        showMonths()
        monthRoute = route
    }

    /// Shows the accounts: on iPhone the list, pushed on Today's stack; in
    /// the sidebar *All Accounts*, with `account`'s detail over it when
    /// there's one.
    func showAccounts(selecting account: AccountID? = nil) {
        if waitsForCheckIn(then: { $0.showAccounts(selecting: account) }) { return }
        switch layout {
        case .tabs where isNewDesign:
            tab = .accounts
            accountsPath = NavigationPath()
        case .tabs:
            tab = .today
            var path = NavigationPath()
            path.append(TodayPage.accounts)
            todayPath = path
        case .sidebar:
            if let account {
                showAccount(account)
            } else {
                sidebarSelection = .accounts
            }
        }
    }

    /// Keeps the sidebar on a place that exists: when the selected group
    /// has no open accounts left on `today` (closed or deleted, here or on
    /// another device), shows every account, as the sidebar no longer lists
    /// the group. An account's detail pushed over the group stays, over
    /// *All Accounts*: closing a group's last account from its detail
    /// leaves it on screen. The sidebar calls it whenever the library
    /// changes. A deleted account gives way to the accounts too, and the
    /// plan's pages to Plan when there's no plan left.
    func libraryChanged(_ library: Library, today: CalendarDate) {
        switch sidebarSelection {
        case .account(let id) where library.accounts[id] == nil: sidebarSelection = .accounts
        case .life where library.plans.isEmpty, .ideas where library.plans.isEmpty: sidebarSelection = .plans
        default: break
        }
        guard case .accountGroup(let group)? = sidebarSelection else { return }
        let hasOpenAccounts = library.accounts.values.contains { account in
            account.group == group && !AccountList.listsAsClosed(account, today: today)
        }
        guard !hasOpenAccounts else { return }
        let path = accountsPath
        sidebarSelection = .accounts
        accountsPath = path
    }

    /// Shows a plan on Ahead (`nil`: the main plan), with `route`'s sheet
    /// over it when one is given.
    func showPlan(_ id: PlanID? = nil, at route: PlanRoute? = nil) {
        if waitsForCheckIn(then: { $0.showPlan(id, at: route) }) { return }
        selectedPlan = id
        planRoute = route.map { route in
            var route = route
            route.plan = id
            return route
        }
        tab = .ahead
        guard !isNewDesign else {
            // Plan is the main plan's; another one, or a sheet, is on today's page over it.
            sidebarSelection = .plans
            planPath = NavigationPath()
            if id != nil || route != nil { planPath.append(PlanPage.whole(id)) }
            return
        }
        sidebarSelection = id.map(SidebarItem.plan) ?? .plans
    }

    /// Shows one of the new design's pages over Plan.
    func showPlanPage(_ page: PlanPage) {
        if waitsForCheckIn(then: { $0.showPlanPage(page) }) { return }
        showPlan()
        planPath.append(page)
    }

    /// Opens what was paid in cash, to type.
    func payInCash() {
        if waitsForCheckIn(then: { $0.payInCash() }) { return }
        sheet = .cash
    }

    func showSettings() {
        showsSyncInSheet = false
        sheet = .settings
    }

    /// Closes Settings, then goes on with `next`, a place of the app. On the
    /// Mac Settings is a window of its own, which goes behind the app's.
    func closeSettings(then next: @escaping @MainActor @Sendable (AppNavigation) -> Void) {
        guard sheet == .settings else {
            next(self)
            #if os(macOS)
            // Front to back, so the window used last; a minimized one isn't in it.
            let isAnother: (NSWindow) -> Bool = { $0 !== NSApp.keyWindow && $0.canBecomeMain }
            let window = NSApp.orderedWindows.first(where: isAnother)
                ?? NSApp.windows.first { $0.isMiniaturized && isAnother($0) }
            window?.deminiaturize(nil)
            window?.makeKeyAndOrderFront(nil)
            #endif
            return
        }
        sheet = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            next(self)
        }
    }

    func newAccount() {
        sheet = .newAccount
    }

    /// Goes on with what was chosen in the "+" of the new design, whose
    /// sheet closes: `account` for a balance or a trade.
    func add(_ choice: AddChoice, to account: AccountID? = nil) {
        sheet = nil
        switch choice {
        case .files: startImport()
        case .account: newAccount()
        case .somethingAhead: showPlanPage(.somethingAhead)
        // Paying in cash has its page in the sheet.
        case .cash: break
        case .balance, .trade:
            guard let account else { return }
            showAccount(account)
            accountsPath.append(choice == .balance ? AccountsPage.balance(account) : .trade(account, nil))
        }
    }

    /// Opens the check-in from the "+" of the new design. On iPhone it's a
    /// full-screen cover, which waits for the sheet to close.
    func finishMonth() {
        sheet = nil
        guard layout == .tabs else { return startCheckIn() }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            startCheckIn()
        }
    }

    /// Starts an import, of `file` if one was dropped or opened.
    func startImport(_ file: URL? = nil) {
        switch layout {
        case .tabs:
            showsSyncInSheet = false
            sheet = .importFile(file)
        case .sidebar:
            pendingImport = file
            sidebarSelection = .importData
        }
    }

    /// A file waiting for the Import page (sidebar layout). The Import
    /// screen clears it with ``clearPendingImport(_:)`` once it has read it.
    private(set) var pendingImport: URL?

    /// Forgets the waiting file once the Import screen has read `file`,
    /// unless another file is waiting by then.
    func clearPendingImport(_ file: URL) {
        if pendingImport == file { pendingImport = nil }
    }

    /// Opens a page over the place of the new design that shows, for what
    /// can't be a link, such as a block.
    func push(_ page: some Hashable) {
        let place = layout == .tabs ? tab : sidebarSelection.flatMap { CalmPlace($0) }?.tab ?? .accounts
        switch place {
        case .ahead: planPath.append(page)
        case .soFar: budgetPath.append(page)
        case .accounts, .today: accountsPath.append(page)
        }
    }

    /// Opens a place of the new design from its bar. The one that's open
    /// goes back to its first page.
    func select(_ place: CalmPlace) {
        guard tab == place.tab else {
            tab = place.tab
            return
        }
        switch place {
        case .plan: planPath = NavigationPath()
        case .budget:
            // From its first page, back to the latest month.
            if budgetPath.isEmpty { budgetPlace = BudgetPlace(showsCategories: budgetPlace.showsCategories) }
            budgetPath = NavigationPath()
        case .accounts:
            // From its first page, back to now.
            if accountsPath.isEmpty { accountsPart = .now }
            accountsPath = NavigationPath()
        }
    }

    /// Shows a sidebar place, or the nearest tab. *Sync & backups* has no
    /// tab: with tabs it opens in Settings, where it is on iPhone, or over
    /// the import that shows it.
    func show(_ item: SidebarItem) {
        sidebarSelection = item
        switch item {
        case .today, .instruments: tab = isNewDesign ? .ahead : .today
        case .soFar: tab = .soFar
        case .sync:
            tab = isNewDesign ? .ahead : .today
            if layout == .tabs { showSyncInSheet() }
        case .checkIn: startCheckIn()
        case .accounts: showAccounts()
        case .accountGroup:
            // The accounts with tabs, where groups aren't pages.
            if layout == .tabs { showAccounts() }
        case .plan(let id): showPlan(id)
        case .plans: showPlan()
        case .importData: startImport()
        case .months: showMonths()
        case .life: if layout == .tabs { showPlanPage(.life) }
        case .ideas: if layout == .tabs { showPlanPage(.ideas) }
        case .account(let id): if layout == .tabs { showAccount(id) }
        }
    }

    /// Opens *Sync & backups* (tab layout): pushed over an import, whose
    /// file, mapping and preview live only in its sheet, so it's as it was
    /// when you go back; else in Settings. The full-screen check-in closes
    /// first, as the sidebar leaves the Check-in page; it stays open.
    private func showSyncInSheet() {
        guard !isCheckInPresented else {
            finishCheckIn { $0.showSyncInSheet() }
            return
        }
        if !isImporting { showSettings() }
        showsSyncInSheet = true
    }

    /// Whether the sheet is an import (tab layout).
    private var isImporting: Bool {
        if case .importFile? = sheet { true } else { false }
    }
}

/// A request for So far to open at a year, `nil` for the latest; each
/// request is new, so asking for the same year twice opens it twice.
struct SoFarOpening: Equatable {
    var year: Int?
    /// Whether the page scrolls down to *Where your money went*.
    var showsSpending = false
    let id = UUID()
}
