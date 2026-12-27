import Glance
import Model
import SwiftUI
import SyncKitUI
import Tracker

/// Mac and iPad (regular width): a sidebar with a content area (UI.md,
/// "Navigation"):
///
///     Today                         •     ← while a check-in is due
///     Budget
///     So far
///     Check-in                            ← only while one is under way
///
///     Ahead                               ← the main plan, or "create a plan"
///       Base case                2040     ← the year of its last Monday
///       Compare plans                     ← with more than one plan
///
///     Accounts                 97.330     ← the total of the open accounts
///       ● Cash          ◷      12.990     ← a group's dot and subtotal; ◷ when
///       ● Investments          71.300       one of its values is stale
///
///     ✓ Up to date                  🗂    ← Sync, and Files & backups
///       Synced just now
///
/// - *Accounts* is the list with the net-worth chart and what's to do
///   (`SidebarItem.accounts`); a group's row is that group's accounts, open
///   and closed (`SidebarItem.accountGroup`). An account's detail, *Import*,
///   *Month by month* and *Prices* are pushed over either
///   (`navigation.accountsPath`).
/// - *Ahead* opens the main plan (`SidebarItem.plans`), which then selects
///   that plan's row under it.
/// - The sidebar follows the library: a group appears once it has an open
///   account, here or on the other device. A selected group left without
///   open accounts gives way to *Accounts*.
///
/// Settings is the Settings window on the Mac (⌘,) and a toolbar button on iPad.
struct SidebarRoot: View {
    @Environment(AppNavigation.self) private var navigation
    @Environment(LibraryStore.self) private var library
    @Environment(CheckInStore.self) private var checkIn
    @Environment(PlanStore.self) private var plans

    var body: some View {
        NavigationSplitView {
            List(selection: selection) {
                Section {
                    todayRow
                        .tag(SidebarItem.today)
                    Label("Budget", systemImage: AppSymbol.budget)
                        .tag(SidebarItem.budget)
                    Label("So far", systemImage: AppSymbol.soFar)
                        .tag(SidebarItem.soFar)
                    if checkIn.status.isOpen || navigation.sidebarSelection == .checkIn {
                        Label("Check-in", systemImage: AppSymbol.checkIn)
                            .tag(SidebarItem.checkIn)
                    }
                }
                Section {
                    Label("Ahead", systemImage: AppSymbol.ahead)
                        .tag(SidebarItem.plans)
                    ForEach(library.sortedPlans) { plan in
                        SidebarPlanRow(name: plan.name, year: plans.latestAnswer(of: plan.id).flatMap {
                            LastMonday($0.answer)?.date.year
                        })
                        .tag(SidebarItem.plan(plan.id))
                    }
                    if library.sortedPlans.count > 1 {
                        SidebarChild { Text("Compare plans") }
                            .tag(SidebarItem.comparePlans)
                    }
                }
                SidebarAccountsSection()
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { SidebarFooter() }
            .navigationTitle("Last Monday")
            .navigationSplitViewColumnWidth(min: 220, ideal: Self.width)
        } detail: {
            // Text without a style of its own takes the app's body size
            // (UI.md, "Type"); the sidebar keeps the system's.
            SidebarDetail(navigation: navigation, item: navigation.sidebarSelection ?? .today)
                .font(.app(.body))
        }
        .onChange(of: navigation.sidebarSelection, initial: true) { selectPlanRow() }
        .onChange(of: library.sortedPlans.map(\.id)) { selectPlanRow() }
        .onChange(of: library.revision, initial: true) {
            navigation.libraryChanged(library.library, today: .today())
        }
    }

    /// Wide enough for a group's name beside its amount on one line: iPad's
    /// rows are larger than the Mac's.
    private static var width: CGFloat {
        #if os(macOS)
        270
        #else
        295
        #endif
    }

    /// The list's selection, `navigation.sidebarSelection`, which the list
    /// never clears.
    private var selection: Binding<SidebarItem?> {
        Binding(get: { navigation.sidebarSelection },
                set: { item in
                    if let item { navigation.sidebarSelection = item }
                })
    }

    /// "The main plan" becomes that plan's row, so the sidebar highlights it.
    private func selectPlanRow() {
        guard navigation.sidebarSelection == .plans,
              let plan = library.mainPlan ?? library.sortedPlans.first else { return }
        navigation.sidebarSelection = .plan(plan.id)
    }

    /// Today, with a dot while a check-in is due.
    private var todayRow: some View {
        HStack {
            Label("Today", systemImage: AppSymbol.today)
            Spacer()
            if checkIn.status.needsYou {
                Circle()
                    .fill(Palette.accent)
                    .frame(width: 8, height: 8)
                    .accessibilityLabel("Check-in due")
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A row under *Ahead* or *Accounts*, which lines up with their words. A
/// group's color dot stands under their icons.
private struct SidebarChild<Content: View>: View {
    var dot: Color?
    @ViewBuilder var content: Content

    var body: some View {
        Label {
            content
        } icon: {
            Circle()
                .fill(dot ?? .clear)
                .frame(width: 8, height: 8)
                // Beside a long name's first line.
                .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                .accessibilityHidden(true)
        }
    }
}

/// The sidebar's *Accounts*, with the total of the open accounts, then a
/// row per group that has open accounts, with its color dot and its
/// subtotal. The values and staleness are the Accounts list's
/// (`AccountList`, without sparklines); amounts are left out while they're
/// hidden.
private struct SidebarAccountsSection: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        let accounts = AccountList(library: library.library, valuator: library.valuator, today: .today(),
                                   stalenessThreshold: preferences.stalenessThreshold, includesSparklines: false)
        Section {
            HStack(spacing: Metrics.s) {
                Label("Accounts", systemImage: AppSymbol.accounts)
                Spacer(minLength: Metrics.xs)
                if !accounts.sections.isEmpty {
                    SidebarAmount(amount: accounts.openTotal)
                }
            }
            .accessibilityElement(children: .combine)
            .tag(SidebarItem.accounts)
            ForEach(accounts.sections) { section in
                SidebarGroupRow(section: section)
                    .tag(SidebarItem.accountGroup(section.group))
            }
        }
    }
}

/// An amount at the end of a row, in gray, on one line.
private struct SidebarAmount: View {
    let amount: Decimal

    var body: some View {
        AmountText(amount)
            .monospacedDigit()
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .fixedSize()
            .layoutPriority(1)
    }
}

/// A plan's row: its name and, on the right, the year of its last Monday
/// (left out without one).
private struct SidebarPlanRow: View {
    let name: String
    let year: Int?

    var body: some View {
        SidebarChild {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                Text(name)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
                Spacer(minLength: Metrics.xs)
                if let year {
                    Text(verbatim: String(year))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .fixedSize()
                        .privacySensitiveInFeedback()
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// A group's row: its color dot, its name, a clock when one of its
/// accounts is stale, and its subtotal on the right; a long name wraps
/// rather than being cut short.
private struct SidebarGroupRow: View {
    let section: AccountListSection

    var body: some View {
        SidebarChild(dot: section.group.color) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                Text(section.group.description)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Metrics.xs)
                if section.isStale {
                    Image(systemName: "clock")
                        .font(.caption)
                        .foregroundStyle(Palette.warning)
                        .help("Stale: an account's latest value is too old")
                        .accessibilityLabel("Stale")
                }
                SidebarAmount(amount: section.subtotal)
            }
        }
        .accessibilityElement(children: .combine)
        .sidebarAccountFont()
    }
}

/// Under the list: how sync is doing, which opens *Sync*, and *Files &
/// backups*.
private struct SidebarFooter: View {
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        VStack(spacing: 0) {
            Divider()
            HStack(spacing: Metrics.s) {
                Button {
                    navigation.show(.sync)
                } label: {
                    SyncStatusRow(model: sync.model)
                        .imageScale(.large)
                        .labelStyle(ColumnLabelStyle(iconWidth: Self.iconWidth, spacing: Self.iconSpacing))
                }
                .help("Sync")
                Button {
                    navigation.show(.files)
                } label: {
                    Label("Files & Backups", systemImage: "folder")
                        .labelStyle(.iconOnly)
                        .frame(minWidth: 28, minHeight: 28)
                        .contentShape(Rectangle())
                }
                .foregroundStyle(.secondary)
                .help("Files & backups")
            }
            .buttonStyle(.plain)
            .font(.callout)
            .padding(.leading, Self.leading)
            .padding(.trailing, Metrics.l)
            .padding(.vertical, Metrics.s)
        }
        .background(.bar)
    }

    // Where the system's sidebar puts the icons and names of the rows above.
    #if os(macOS)
    private static let leading: CGFloat = 16, iconWidth: CGFloat = 26, iconSpacing: CGFloat = 4
    #else
    private static let leading: CGFloat = 32, iconWidth: CGFloat = 24, iconSpacing: CGFloat = 10
    #endif
}

/// The content area for a sidebar place. Each place gets its own navigation
/// stack, an account's detail too.
struct SidebarDetail: View {
    @Bindable var navigation: AppNavigation
    let item: SidebarItem

    var body: some View {
        switch item {
        case .today:
            NavigationStack {
                TodayScreen()
                    .todayToolbar()
                    .appDestinations()
            }
        case .budget:
            NavigationStack {
                BudgetScreen()
                    .appDestinations()
            }
        case .soFar:
            NavigationStack {
                SoFarScreen()
                    .appDestinations()
            }
        case .accounts:
            NavigationStack(path: $navigation.accountsPath) {
                AccountsScreen()
                    .appDestinations()
            }
        case .checkIn:
            NavigationStack {
                CheckInScreen()
            }
        case .accountGroup(let group):
            NavigationStack(path: $navigation.accountsPath) {
                AccountsScreen(group: group)
                    .appDestinations()
            }
            // A fresh stack and screen state for each group.
            .id(group)
        case .plan, .plans:
            // One branch for both: when "the main plan" becomes its row, its
            // screen stays, with the part or the sheet it opened on.
            NavigationStack(path: $navigation.planPath) {
                PlanScreen(planID: item.plan)
                    .appDestinations()
            }
        case .comparePlans:
            NavigationStack {
                ComparePlansScreen()
                    .appDestinations()
            }
        case .sync:
            NavigationStack {
                SyncPage()
            }
        case .files:
            NavigationStack {
                BackupsScreen()
            }
        }
    }
}

extension View {
    /// Registers the pages any screen can push: account details (push an
    /// `AccountID`), the pages over them (``AccountsPage``) and a line of the
    /// bank's (a `BankLineKey`), plans (push a `PlanID`) and theirs
    /// (``PlanPage``).
    func appDestinations() -> some View {
        navigationDestination(for: AccountID.self) { id in
            AccountDetailScreen(accountID: id)
        }
        .navigationDestination(for: BankLineKey.self) { key in
            BankLineScreen(key: key)
        }
        .navigationDestination(for: PlanID.self) { id in
            PlanScreen(planID: id)
        }
        .navigationDestination(for: PlanPage.self) { page in
            switch page {
            case .comparePlans: ComparePlansScreen()
            }
        }
        .navigationDestination(for: AccountsPage.self) { page in
            switch page {
            case .statements: MonthsScreen()
            case .prices: InstrumentsScreen()
            case .importData: ImportPage()
            case .transactions(let id): AccountTransactionsScreen(id: id)
            case .values(let id): AccountValuesScreen(id: id)
            case .trades(let id): AccountTradesScreen(id: id)
            case .income(let id): AccountIncomeScreen(id: id)
            case .allocation: AllocationScreen()
            case .holding(let account, let instrument): HoldingScreen(account: account, instrument: instrument)
            case .count(let id): CashCountScreen(id: id)
            case .pay(let id): CashPaymentScreen(id: id)
            }
        }
    }

    /// Today's toolbar: the eye button (hide amounts) and, on iPhone and
    /// iPad, the gear that opens Settings.
    func todayToolbar() -> some View {
        toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                HideAmountsButton()
                #if os(iOS)
                SettingsButton()
                #endif
            }
        }
    }
}

/// The eye button: hides or shows every amount (⌘⇧H). It's in the toolbar
/// of every primary view: Today, So far, Ahead, the accounts and an
/// account's page.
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

/// The import as a page over the accounts, with the file that's waiting
/// for it.
private struct ImportPage: View {
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        ImportScreen(file: navigation.pendingImport)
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

#Preview("Sidebar") {
    SidebarRoot()
        .previewEnvironment()
}

private extension View {
    /// The accounts' rows on iPad a size smaller than the places above
    /// them, so a group's name has room beside its amount
    /// in the sidebar's width. The Mac's sidebar type is small already.
    @ViewBuilder
    func sidebarAccountFont() -> some View {
        #if os(macOS)
        self
        #else
        font(.subheadline)
        #endif
    }
}
