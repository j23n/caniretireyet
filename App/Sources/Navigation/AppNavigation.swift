import Foundation
import Model
import Observation
import SwiftUI
import Tracker

/// A place in the Mac and iPad sidebar (UI.md, "Navigation").
enum SidebarItem: Hashable, Sendable {
    case plan, budget, accounts
    /// Plan's pages with a row of their own: your life ahead, and what if.
    case life, ideas
    case account(AccountID)
    /// Finishing the month.
    case checkIn
    case importData
    /// Sync, and the library's files, their problems and their backups.
    case sync, files
}

/// A page that a banner opens over a sheet (``AppNavigation/libraryPage``).
enum LibraryPage: Hashable, Sendable {
    case sync, files
}

/// A sheet presented over the whole app.
enum AppSheet: Hashable, Sendable, Identifiable {
    /// Settings, on iPhone and iPad (the Mac has the Settings window).
    case settings
    /// The add-account flow (⌘N).
    case newAccount
    /// What the "+" adds.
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

/// Where in a plan to open (``AppNavigation/planRoute``): a sheet over the whole plan.
struct PlanRoute: Hashable, Sendable {
    /// A sheet the plan's page opens.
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

/// A page pushed on Plan.
enum PlanPage: Hashable, Sendable {
    /// Every part of a plan, to change. `nil` is the main plan.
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

/// What Budget shows: a month or a year.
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

/// A page pushed on Budget.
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
    /// So far: the savings rate and the year against the plan.
    case soFar
}

/// What Accounts shows.
enum AccountsPart: Hashable, Sendable {
    case now, overTime
}

/// A page pushed on Accounts.
enum AccountsPage: Hashable, Sendable {
    /// Every account, open and closed, with the chart and the allocation.
    case all
    /// *Money In and Out*: each check-in's months of the cash and savings
    /// accounts and tax pots.
    case months
    /// The accounts of one part of what you have.
    case part(HavePart)
    /// Everything about an account.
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
    /// The instruments and their prices.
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
    /// The place that shows with tabs.
    var tab: CalmPlace = .plan
    var sidebarSelection: SidebarItem? = .plan {
        didSet {
            // With tabs each place keeps its own pages.
            guard sidebarSelection != oldValue, layout == .sidebar else { return }
            accountsPath = NavigationPath()
            planPath = NavigationPath()
            budgetPath = NavigationPath()
        }
    }
    /// The pages pushed on Accounts (``AccountsPage``, or an account's
    /// `AccountID`). Selecting another sidebar place clears it.
    var accountsPath = NavigationPath()
    /// The pages pushed on Plan (``PlanPage``).
    var planPath = NavigationPath()
    /// The group beside Plan, where there's room for it; `nil` for the
    /// largest.
    var planGroup: CategoryID?
    /// The pages pushed on Budget (``PlanPage/group(_:month:)``,
    /// ``BudgetPage``).
    var budgetPath = NavigationPath()
    /// The month or the year Budget shows.
    var budgetPlace = BudgetPlace()
    /// Whether Accounts shows now or over time.
    var accountsPart = AccountsPart.now
    /// Where So far opens, once (``showSoFarOverBudget(year:)``); `nil` keeps the
    /// year it shows.
    var soFarOpening: SoFarOpening?
    var sheet: AppSheet?
    /// *Sync* or *Files & backups*, pushed on the sheet's stack: with tabs
    /// ``show(_:)`` opens it in Settings, as from its row, which is where it is
    /// on iPhone, or over an import, which stays as it was under it. Going back
    /// clears it.
    var libraryPage: LibraryPage?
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

    /// Closes the full-screen check-in, or leaves the Check-in page for Plan.
    func finishCheckIn() {
        isCheckInPresented = false
        isCheckInSaved = false
        if sidebarSelection == .checkIn { sidebarSelection = .plan }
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

    /// Whether a place waits for the full-screen check-in (tab layout),
    /// which can only be saved or cancelled: a link or a widget opens
    /// nothing while it's unsaved. Once it's saved, the link closes it
    /// first, then `next` opens the place.
    private func waitsForCheckIn(then next: @escaping @MainActor @Sendable (AppNavigation) -> Void) -> Bool {
        guard isCheckInPresented else { return false }
        if isCheckInSaved { finishCheckIn(then: next) }
        return true
    }

    /// Shows Budget's year: `year`, or the latest.
    func showYear(_ year: Int? = nil) {
        showBudget(BudgetPlace(part: .year, year: year))
    }

    /// Shows Budget at `place`. This and the places below wait for the
    /// full-screen check-in (``waitsForCheckIn(then:)``).
    func showBudget(_ place: BudgetPlace = BudgetPlace()) {
        if waitsForCheckIn(then: { $0.showBudget(place) }) { return }
        budgetPlace = place
        budgetPath = NavigationPath()
        tab = .budget
        sidebarSelection = .budget
    }

    /// Pushes So far, at `year`, over Budget.
    func showSoFarOverBudget(year: Int) {
        soFarOpening = SoFarOpening(year: year)
        budgetPath.append(BudgetPage.soFar)
    }

    /// Shows an account's page, pushed over Accounts.
    func showAccount(_ id: AccountID) {
        if waitsForCheckIn(then: { $0.showAccount(id) }) { return }
        showAccounts()
        accountsPath.append(id)
    }

    /// Shows *Money In and Out*, pushed over Budget.
    func showMonths() {
        if waitsForCheckIn(then: { $0.showMonths() }) { return }
        showBudget()
        budgetPath.append(AccountsPage.months)
    }

    /// Shows an account's month over *Money In and Out*, closing a sheet
    /// that's in the way.
    func showMonth(_ route: MonthRoute) {
        if waitsForCheckIn(then: { $0.showMonth(route) }) { return }
        sheet = nil
        showMonths()
        monthRoute = route
    }

    /// Shows Accounts.
    func showAccounts() {
        if waitsForCheckIn(then: { $0.showAccounts() }) { return }
        tab = .accounts
        sidebarSelection = .accounts
        accountsPath = NavigationPath()
    }

    /// Keeps the sidebar on a place that exists: a deleted account, here or
    /// on another device, gives way to the accounts, and the plan's pages to
    /// Plan when there's no plan left. The sidebar calls it whenever the
    /// library changes.
    func libraryChanged(_ library: Library) {
        switch sidebarSelection {
        case .account(let id) where library.accounts[id] == nil: sidebarSelection = .accounts
        case .life where library.plans.isEmpty, .ideas where library.plans.isEmpty: sidebarSelection = .plan
        default: break
        }
    }

    /// Shows Plan. Another plan than the main one, or a sheet (`route`), is
    /// on the whole plan's page over it.
    func showPlan(_ id: PlanID? = nil, at route: PlanRoute? = nil) {
        if waitsForCheckIn(then: { $0.showPlan(id, at: route) }) { return }
        planRoute = route.map { route in
            var route = route
            route.plan = id
            return route
        }
        tab = .plan
        sidebarSelection = .plan
        planPath = NavigationPath()
        if id != nil || route != nil { planPath.append(PlanPage.whole(id)) }
    }

    /// Shows a page over Plan.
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
        libraryPage = nil
        sheet = .settings
    }

    /// Closes Settings, then goes on with `next`, a place of the app. On the
    /// Mac Settings is a window of its own, which goes behind the app's.
    func closeSettings(then next: @escaping @MainActor @Sendable (AppNavigation) -> Void) {
        guard sheet == .settings else {
            next(self)
            #if os(macOS)
            AppWindow.bringForward(from: NSApp.keyWindow)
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

    /// Goes on with what was chosen in the "+", whose sheet
    /// closes: `account` for a balance or a trade.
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

    /// Opens the check-in from the "+". On iPhone it's a full-screen
    /// cover, which waits for the sheet to close.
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
            libraryPage = nil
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

    /// Opens a page over the place that shows, for what can't be a link,
    /// such as a block.
    func push(_ page: some Hashable) {
        let place = layout == .tabs ? tab : sidebarSelection.flatMap { CalmPlace($0) } ?? .accounts
        switch place {
        case .plan: planPath.append(page)
        case .budget: budgetPath.append(page)
        case .accounts: accountsPath.append(page)
        }
    }

    /// Opens a place from the bar. The one that's open
    /// goes back to its first page.
    func select(_ place: CalmPlace) {
        guard tab == place else {
            tab = place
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

    /// Shows a sidebar place, or the nearest tab. *Sync* and *Files & backups*
    /// have no tab: with tabs they open in Settings, where they are on iPhone,
    /// or over the import that shows them.
    func show(_ item: SidebarItem) {
        sidebarSelection = item
        switch item {
        case .budget: tab = .budget
        case .sync, .files:
            if layout == .tabs { showInSheet(item == .sync ? .sync : .files) }
        case .checkIn: startCheckIn()
        case .accounts: showAccounts()
        case .plan: showPlan()
        case .importData: startImport()
        case .life: if layout == .tabs { showPlanPage(.life) }
        case .ideas: if layout == .tabs { showPlanPage(.ideas) }
        case .account(let id): if layout == .tabs { showAccount(id) }
        }
    }

    /// Opens `page` (tab layout): pushed over an import, whose
    /// file, mapping and preview live only in its sheet, so it's as it was
    /// when you go back; else in Settings. The full-screen check-in closes
    /// first, as the sidebar leaves the Check-in page; it stays open.
    private func showInSheet(_ page: LibraryPage) {
        guard !isCheckInPresented else {
            finishCheckIn { $0.showInSheet(page) }
            return
        }
        if !isImporting { showSettings() }
        libraryPage = page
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
