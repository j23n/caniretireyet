import Foundation
import Model
import Observation
import SwiftUI
import Tracker

/// The iPhone's tabs (UI.md, "Navigation").
enum AppTab: String, Hashable, Sendable, CaseIterable {
    case today
    /// A month's or a year's spending against its budget.
    case budget
    /// How you've been doing: the year, the savings rate, money in and out.
    case soFar
    /// The plan: your date, what if, your life ahead.
    case ahead
    /// What you have, by account.
    case accounts
}

/// A place in the Mac and iPad sidebar (UI.md, "Navigation").
enum SidebarItem: Hashable, Sendable {
    case today
    case budget
    case soFar
    /// The files added from banks and brokers, and the days they cover.
    case files
    /// Every account, with the net-worth chart and what's to do.
    case accounts
    /// One group's accounts, open and closed, under the sidebar's
    /// *Accounts*.
    case accountGroup(AccountGroup)
    case plan(PlanID)
    /// Ahead: the main plan, or the first; "create your first plan" when
    /// there are none. The sidebar replaces it with the plan's own row once
    /// one exists.
    case plans
    /// The plans next to each other.
    case comparePlans
    /// Sync, and the library's problems and backups: at the bottom of the
    /// sidebar.
    case sync, backups

    /// The plan of a ``plan(_:)`` row.
    var plan: PlanID? {
        if case .plan(let id) = self { id } else { nil }
    }
}

/// A page that a banner opens over a sheet (``AppNavigation/libraryPage``).
enum LibraryPage: Hashable, Sendable {
    case sync, backups
}

/// A page pushed on Today's stack (iPhone).
enum TodayPage: Hashable, Sendable {
    case files
}

/// A question or a page about added files, over the whole app.
enum FilesSheet: Hashable, Sendable {
    /// Which account a file is for.
    case filing(ImportID)
    /// What's in each column of a file the app can't read by itself.
    case columns(UUID)
    /// Days that no file covers, and the money that moved on them.
    case gap(GapKey)
    /// Two transactions that may be one payment.
    case payment(PaymentKey)
    /// An account's files.
    case account(AccountID)
    /// What an account whose values are typed is worth today.
    case value(AccountID)
    /// What an account really had on a day, or today, when its transactions
    /// don't lead to it.
    case balance(AccountID, CalendarDate?)
}

/// A sheet presented over the whole app.
enum AppSheet: Hashable, Sendable, Identifiable {
    /// Settings, on iPhone and iPad (the Mac has the Settings window).
    case settings
    /// The add-account flow (⌘N).
    case newAccount
    /// What was paid in cash, from the widget for it.
    case cash
    /// Something about added files.
    case files(FilesSheet)

    var id: String {
        switch self {
        case .settings: "settings"
        case .newAccount: "newAccount"
        case .cash: "cash"
        case .files(let sheet): "files \(sheet)"
        }
    }
}

/// Where in a plan to open (``AppNavigation/planRoute``): a sheet over Ahead.
struct PlanRoute: Hashable, Sendable {
    /// A sheet Ahead opens.
    enum Sheet: Hashable, Sendable {
        case targetMix
        /// A new event, with *With this change*.
        case newEvent
        /// One of the changes to try.
        case change(TryDoor)
        /// *A month in retirement*.
        case retirementMonth
    }

    /// The plan that takes it; `nil` is the main plan.
    var plan: PlanID?
    var sheet: Sheet?
    /// Whether it opens *Export Calculations…*.
    var exportsCalculations = false
}

/// A change to try on Ahead (UI.md, "Try a change"), in its order there.
enum TryDoor: String, CaseIterable, Hashable, Sendable, Identifiable {
    /// Stopping at an age you pick, and what it takes.
    case pickDay
    /// Pay until you stop and spending after.
    case levers
    /// Six ready-made ideas.
    case ideas
    /// Something you'll pay for or get, once or every month.
    case somethingAhead
    /// Stocks and cash until you stop and after.
    case mix
    /// The futures the day has to work in.
    case howSure

    var id: String { rawValue }
}

/// A page pushed over a plan on Ahead, for that plan.
enum PlanPage: Hashable, Sendable {
    /// Every plan with its day.
    case comparePlans
}

/// What Budget shows: a month or a year.
struct BudgetPlace: Hashable, Sendable {
    enum Part: Hashable, Sendable {
        case month, year
    }

    var part: Part = .month
    /// `nil` is the latest month with something to show.
    var month: YearMonth?
    /// `nil` is the latest year.
    var year: Int?
}

/// A sheet over Budget (``AppNavigation/budgetSheet``).
enum BudgetSheet: Hashable, Sendable, Identifiable {
    /// A group of spending, or everything else (`nil`), in the month or the
    /// year Budget shows.
    case category(CategoryID?)
    /// Changing the plan's budgets, on iPhone; on the Mac and iPad it's
    /// beside Budget.
    case change
    /// Sorting the spending of some months that has no category.
    case sort([YearMonth])
    /// What's paid every month and once a year.
    case regular
    /// The categories, to add, change or hide.
    case categories
    /// What giving pay a job is, to turn it on or off.
    case payJobs
    /// Giving the latest pay its jobs, on iPhone; on the Mac and iPad it's
    /// beside Budget.
    case giveJobs
    /// Moving money from one job to another.
    case move(MoneyMove)

    var id: Self { self }
}

/// Moving money between jobs (``BudgetSheet/move(_:)``).
enum MoneyMove: Hashable, Sendable {
    /// For a job that's over: where the money comes from.
    case cover(JobTarget)
    /// From a job that has some: where it goes.
    case take(JobTarget)
}

/// A page pushed over the accounts, or over one's own.
enum AccountsPage: Hashable, Sendable {
    /// *Prices*: everything held as a quantity, with its latest price.
    case prices
    /// All of an account's transactions, to search; `nil` for every account's.
    case transactions(AccountID?)
    /// Every value of an account, every trade, and its income and gains by year.
    case values(AccountID), trades(AccountID), income(AccountID)
    /// What you own by kind of asset, or by another way to group it.
    case allocation
    /// One thing an account holds.
    case holding(AccountID, InstrumentID)
    /// Counting what's left in a wallet, and typing what was paid from it.
    case count(AccountID), pay(AccountID)
}

/// Which navigation the root view shows.
enum NavigationLayout: Hashable, Sendable {
    /// A tab bar: iPhone, and iPad in compact width.
    case tabs
    /// A sidebar with a content area: Mac, and iPad in regular width.
    case sidebar
}

/// Where the user is in the app, shared by the root view, menu commands and
/// screens that link elsewhere. Screens call the methods (``showFiles()``,
/// ``showAccount(_:)``, …), which work in either layout.
@Observable @MainActor
final class AppNavigation {
    /// Set by the root view.
    var layout: NavigationLayout = .sidebar
    var tab: AppTab = .today
    var sidebarSelection: SidebarItem? = .today {
        didSet {
            // With tabs every tab keeps its own place.
            guard sidebarSelection != oldValue, layout == .sidebar else { return }
            accountsPath = NavigationPath()
            // "The main plan" becoming its own row keeps the page over it.
            if oldValue != .plans || sidebarSelection?.plan == nil { planPath = NavigationPath() }
        }
    }
    /// The pages pushed over the accounts, or in the sidebar layout over a
    /// group's: an account's detail (an `AccountID`) or an ``AccountsPage``.
    /// Selecting another sidebar place clears it.
    var accountsPath = NavigationPath()
    /// The pages pushed over a plan on Ahead (``PlanPage``).
    var planPath = NavigationPath()
    /// The month or the year Budget shows.
    var budgetPlace = BudgetPlace()
    /// The sheet over Budget.
    var budgetSheet: BudgetSheet?
    /// The pages pushed on Today's stack (iPhone): a ``TodayPage``, or an
    /// account.
    var todayPath = NavigationPath()
    /// Where So far opens, once (``showSoFar(year:)``); `nil` keeps the
    /// year it shows.
    var soFarOpening: SoFarOpening?
    /// The plan Ahead shows; `nil` for the main (or first) plan.
    var selectedPlan: PlanID?
    var sheet: AppSheet?
    /// *Sync* or *Backups*, pushed on Settings' stack, where they are on
    /// iPhone (``show(_:)``). Going back clears it.
    var libraryPage: LibraryPage?
    /// A place in a plan to open once (``showPlan(_:at:)``): the plan's
    /// screen takes it when it appears, or at once when it's already open,
    /// and clears it.
    var planRoute: PlanRoute?
    /// Whether first launch goes on once its library is open, with the
    /// answer: *Continue* sets it, and the root view shows
    /// `OnboardingScreen` until *Open Last Monday* clears it.
    var finishesOnboarding = false
    /// The step of first launch `OnboardingScreen` opens on (``ScreenLaunch``);
    /// it clears it once taken.
    var requestedOnboardingStep: OnboardingStep?

    func showToday() {
        tab = .today
        todayPath = NavigationPath()
        sidebarSelection = .today
    }

    /// Shows the files: a page on Today's stack with tabs, a page of its own
    /// with a sidebar.
    func showFiles() {
        tab = .today
        todayPath = NavigationPath([TodayPage.files])
        sidebarSelection = .files
    }

    /// Asks or shows something about the files, over whatever is on screen.
    func show(_ files: FilesSheet) {
        sheet = .files(files)
    }

    /// Shows So far at `year`, or at the latest year.
    func showSoFar(year: Int? = nil) {
        soFarOpening = SoFarOpening(year: year)
        tab = .soFar
        sidebarSelection = .soFar
    }

    /// Shows Budget at `place`, with `sheet` over it when one is given.
    func showBudget(_ place: BudgetPlace = BudgetPlace(), sheet budgetSheet: BudgetSheet? = nil) {
        budgetPlace = place
        tab = .budget
        sidebarSelection = .budget
        self.budgetSheet = budgetSheet
    }

    /// Shows an account's detail, pushed over the accounts.
    func showAccount(_ id: AccountID) {
        showAccounts(under: id)
    }

    /// Shows an account's transactions, pushed over the accounts.
    func showTransactions(of account: AccountID) {
        showAccounts(under: AccountsPage.transactions(account))
    }

    /// Shows *Prices*, pushed over the accounts.
    func showPrices() {
        showAccounts(under: AccountsPage.prices)
    }

    /// Shows the accounts, with `account`'s detail over them when there's one.
    func showAccounts(selecting account: AccountID? = nil) {
        if let account {
            showAccounts(under: account)
        } else {
            showAccounts(path: NavigationPath())
        }
    }

    /// Shows the accounts with one `page` over them.
    private func showAccounts(under page: some Hashable) {
        var path = NavigationPath()
        path.append(page)
        showAccounts(path: path)
    }

    private func showAccounts(path: NavigationPath) {
        tab = .accounts
        // Selecting it clears the path, so that comes after.
        sidebarSelection = .accounts
        accountsPath = path
    }

    /// Keeps the sidebar on a place that exists: when the selected group
    /// has no open accounts left on `today` (closed or deleted, here or on
    /// another device), shows every account, as the sidebar no longer lists
    /// the group. An account's detail pushed over the group stays, over
    /// *Accounts*: closing a group's last account from its detail
    /// leaves it on screen. The sidebar calls it whenever the library
    /// changes.
    func libraryChanged(_ library: Library, today: CalendarDate) {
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
        selectedPlan = id
        planRoute = route.map { route in
            var route = route
            route.plan = id
            return route
        }
        tab = .ahead
        planPath = NavigationPath()
        sidebarSelection = id.map(SidebarItem.plan) ?? .plans
    }

    /// Shows a page over the plan with `id` on Ahead (`nil`: the main plan).
    func showPlanPage(_ page: PlanPage, of id: PlanID? = nil) {
        if page == .comparePlans, layout == .sidebar {
            sidebarSelection = .comparePlans
            return
        }
        showPlan(id)
        planPath.append(page)
    }

    /// Opens what was paid in cash, to type.
    func payInCash() {
        sheet = .cash
    }

    /// Closes the sheet that's open, then goes on with `next`, which can
    /// open another: one that takes another's place at once may not show.
    func leaveSheet(then next: @escaping @MainActor @Sendable (AppNavigation) -> Void) {
        sheet = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(350))
            next(self)
        }
    }

    func showSettings() {
        libraryPage = nil
        sheet = .settings
    }

    func newAccount() {
        sheet = .newAccount
    }

    /// Shows a sidebar place, or the nearest tab. *Sync* and *Backups* have
    /// no tab: with tabs they open in Settings, where they are on iPhone.
    func show(_ item: SidebarItem) {
        sidebarSelection = item
        switch item {
        case .today: tab = .today
        case .budget: tab = .budget
        case .soFar: tab = .soFar
        case .files: showFiles()
        case .sync, .backups:
            tab = .today
            if layout == .tabs {
                showSettings()
                libraryPage = item == .sync ? .sync : .backups
            }
        case .accounts: showAccounts()
        case .accountGroup:
            // Every account with tabs, where groups aren't pages.
            if layout == .tabs { showAccounts() }
        case .plan(let id): showPlan(id)
        case .plans: showPlan()
        case .comparePlans: if layout == .tabs { showPlanPage(.comparePlans) }
        }
    }
}

/// A request for So far to open at a year, `nil` for the latest; each
/// request is new, so asking for the same year twice opens it twice.
struct SoFarOpening: Equatable {
    var year: Int?
    let id = UUID()
}
