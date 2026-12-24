import Model
import SwiftUI

/// The content area for a sidebar place. Each place gets its own navigation
/// stack, an account's detail too.
struct SidebarDetail: View {
    @Bindable var navigation: AppNavigation
    let item: SidebarItem

    var body: some View {
        switch item {
        case .plan:
            NavigationStack(path: $navigation.planPath) {
                PlanHomeScreen()
                    .appDestinations()
            }
        case .budget:
            NavigationStack(path: $navigation.budgetPath) {
                BudgetScreen()
                    .appDestinations()
            }
        case .accounts:
            NavigationStack(path: $navigation.accountsPath) {
                AccountsHomeScreen()
                    .appDestinations()
            }
        case .checkIn:
            NavigationStack {
                MonthEndScreen()
            }
        case .life, .ideas:
            NavigationStack(path: $navigation.planPath) {
                Group {
                    if item == .life { LifeAheadScreen() } else { IdeasScreen() }
                }
                .keepsMainPlanUpToDate()
                .appDestinations()
            }
            .id(item)
        case .account(let id):
            NavigationStack(path: $navigation.accountsPath) {
                AccountPage(id: id)
                    .appDestinations()
            }
            .id(id)
        case .importData:
            NavigationStack {
                FilesScreen(file: navigation.pendingImport).clearsBars()
            }
        case .sync:
            NavigationStack {
                SyncPage().clearsBars()
            }
        case .files:
            NavigationStack {
                BackupsScreen().clearsBars()
            }
        }
    }
}

extension View {
    /// Registers the pages any screen can push: an account's (push an
    /// `AccountID`), a plan (push a `PlanID`), and those of ``PlanPage``,
    /// ``BudgetPage`` and ``AccountsPage``.
    /// The screen and each page scroll clear of the frame's bars.
    func appDestinations() -> some View {
        clearsBars()
            .navigationDestination(for: AccountID.self) { id in
                AccountPage(id: id).clearsBars()
            }
            .navigationDestination(for: PlanID.self) { id in
                PlanScreen(planID: id).clearsBars()
            }
            .navigationDestination(for: PlanPage.self) { page in
                Group {
                    switch page {
                    // Keeps its own plan up to date.
                    case .whole(let id): PlanScreen(planID: id)
                    case .group(let id, let month): SpendingGroupScreen(group: id, month: month)
                    case .life: LifeAheadScreen()
                    case .laterMonth: LaterMonthScreen()
                    case .plans: PlansScreen()
                    case .howSure: HowSureScreen()
                    case .mix: MixScreen()
                    case .ideas: IdeasScreen()
                    case .somethingAhead: SomethingAheadScreen()
                    case .pickDay: PickDayScreen()
                    case .going: GoingScreen()
                    }
                }
                .clearsBars()
                .keepsMainPlanUpToDate()
            }
            .navigationDestination(for: BudgetPage.self) { page in
                Group {
                    switch page {
                    case .change: ChangeBudgetScreen()
                    case .transaction(let key): TransactionScreen(key: key)
                    case .split(let key): SplitScreen(key: key)
                    case .sort(let month): SortScreen(month: month)
                    case .regular: RegularPaymentsScreen()
                    case .soFar: SoFarScreen()
                    }
                }
                .clearsBars()
            }
            .navigationDestination(for: AccountsPage.self) { page in
                Group {
                    switch page {
                    case .all: AccountsScreen()
                    case .months: MonthsScreen()
                    case .part(let part): AccountsPartScreen(part: part)
                    case .details(let id): AccountDetailScreen(accountID: id)
                    case .transactions(let id): AccountTransactionsScreen(id: id)
                    case .balance(let id): AccountBalanceScreen(id: id)
                    case .count(let id): CashCountScreen(id: id)
                    case .pay(let id): CashPaymentScreen(id: id)
                    case .holding(let account, let instrument): HoldingScreen(account: account, instrument: instrument)
                    case .trade(let account, let instrument): AddTradeScreen(account: account, instrument: instrument)
                    case .prices: InstrumentsScreen()
                    }
                }
                .clearsBars()
            }
    }
}

/// The eye button: hides or shows every amount (⌘⇧H). It's in the toolbar
/// of every place and of an account's page.
struct HideAmountsButton: View {
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        Button {
            preferences.toggleHidesAmounts()
        } label: {
            Label(preferences.hidesAmounts ? "Show Amounts" : "Hide Amounts",
                  systemImage: preferences.hidesAmounts ? AppSymbol.hideAmounts : AppSymbol.showAmounts)
        }
        .help(preferences.hidesAmounts ? "Show amounts" : "Hide amounts")
    }
}

/// The gear that opens Settings as a sheet (iPhone and iPad).
struct SettingsButton: View {
    @Environment(AppNavigation.self) private var navigation
    @Environment(EncryptedSyncStore.self) private var sync

    var body: some View {
        Button {
            navigation.showSettings()
        } label: {
            Label("Settings", systemImage: AppSymbol.settings)
        }
        // What Sync needs the person for.
        .badge(sync.badge)
    }
}
