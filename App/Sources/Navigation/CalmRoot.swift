import Model
import SwiftUI

/// The new design's frame (UI.md, "The new design"), in place of
/// ``TabRoot`` and ``SidebarRoot`` while *Try the new design* is on: three
/// places, Plan, Budget and Accounts, and a "+". On iPhone they're a
/// floating bar, on the Mac and iPad a sidebar. The bar of the change being
/// tried is over every screen.
///
/// Until a place has its new screen it shows the one of today's design that
/// comes closest: Ahead, So far and the accounts.
struct CalmRoot: View {
    @Environment(AppNavigation.self) private var navigation
    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials

    var body: some View {
        Group {
            #if os(iOS)
            if navigation.layout == .tabs {
                CalmTabs()
            } else {
                CalmSidebar()
            }
            #else
            CalmSidebar()
            #endif
        }
        .tint(Calm.link)
        // At once too: the library may have changed while today's design showed.
        .onChange(of: library.revision, initial: true) { trials.libraryChanged() }
    }
}

/// A place in the new design.
enum CalmPlace: CaseIterable, Identifiable {
    case plan, budget, accounts

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .plan: "Plan"
        case .budget: "Budget"
        case .accounts: "Accounts"
        }
    }

    var symbol: String {
        switch self {
        case .plan: AppSymbol.ahead
        case .budget: AppSymbol.budget
        case .accounts: AppSymbol.accounts
        }
    }

    /// Its tab in ``AppNavigation/tab``.
    var tab: AppTab {
        switch self {
        case .plan: .ahead
        case .budget: .soFar
        case .accounts: .accounts
        }
    }

    /// Its place in ``AppNavigation/sidebarSelection``.
    var sidebarItem: SidebarItem {
        switch self {
        case .plan: .plans
        case .budget: .soFar
        case .accounts: .accounts
        }
    }

    /// The place `item` belongs to; `nil` for one of its own.
    init?(_ item: SidebarItem) {
        switch item {
        case .today, .plan, .plans: self = .plan
        case .soFar, .months: self = .budget
        case .accounts, .accountGroup: self = .accounts
        case .checkIn, .importData, .instruments, .sync: return nil
        }
    }
}

// MARK: - iPhone

#if os(iOS)
/// iPhone, and iPad in compact width: a place fills the screen, under the
/// floating bar. A `TabView` without its own bar keeps each place where it was.
private struct CalmTabs: View {
    @Environment(AppNavigation.self) private var navigation
    /// The height the bars cover, which every page scrolls clear of.
    @State private var barHeight: CGFloat = 0

    var body: some View {
        @Bindable var navigation = navigation
        TabView(selection: $navigation.tab) {
            Tab("Plan", systemImage: AppSymbol.ahead, value: AppTab.ahead) {
                place {
                    NavigationStack {
                        PlanScreen(planID: navigation.selectedPlan)
                            .calmToolbar()
                            .appDestinations()
                    }
                }
            }
            Tab("Budget", systemImage: AppSymbol.budget, value: AppTab.soFar) {
                place {
                    NavigationStack(path: $navigation.budgetPath) {
                        SoFarScreen()
                            .calmToolbar()
                            .appDestinations()
                    }
                }
            }
            Tab("Accounts", systemImage: AppSymbol.accounts, value: AppTab.accounts) {
                place {
                    NavigationStack(path: $navigation.accountsPath) {
                        AccountsScreen()
                            .calmToolbar()
                            .appDestinations()
                    }
                }
            }
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: Metrics.s) {
                TrialBar()
                CalmBar()
            }
            .padding(.horizontal, Metrics.l)
            .padding(.top, Metrics.s)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { barHeight = $0 }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            // The keyboard covers the bar instead of lifting it.
            .ignoresSafeArea(.keyboard, edges: .bottom)
        }
    }

    private func place(@ViewBuilder content: () -> some View) -> some View {
        content()
            .safeAreaPadding(.bottom, barHeight)
            .toolbarVisibility(.hidden, for: .tabBar)
    }
}

/// The floating bar: the three places, and the "+" beside it.
private struct CalmBar: View {
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var selection

    var body: some View {
        GlassEffectContainer(spacing: Metrics.s) {
            HStack(spacing: Metrics.s) {
                HStack(spacing: 0) {
                    ForEach(CalmPlace.allCases) { place in
                        button(place)
                    }
                }
                .padding(5)
                .glassEffect(.regular, in: Capsule(style: .continuous))
                CalmAddMenu {
                    Image(systemName: "plus")
                        .font(.app(.title2).weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 60, height: 60)
                        .background(Calm.accent, in: Circle())
                        .contentShape(Circle())
                }
            }
        }
        // Three words and a "+" have to fit; a long press shows a word large.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .animation(reduceMotion ? nil : .snappy, value: navigation.tab)
        .sensoryFeedback(.selection, trigger: navigation.tab)
    }

    private func button(_ place: CalmPlace) -> some View {
        let isSelected = navigation.tab == place.tab
        return Button {
            navigation.select(place)
        } label: {
            Text(place.title)
                .font(.app(.callout).weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .foregroundStyle(isSelected ? Calm.quietInk : Palette.secondaryInk)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background {
                    if isSelected {
                        Capsule(style: .continuous)
                            .fill(Calm.quiet)
                            .matchedGeometryEffect(id: "selection", in: selection)
                    }
                }
                .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
        .accessibilityShowsLargeContentViewer {
            Label(place.title, systemImage: place.symbol)
        }
    }
}
#endif

/// The "+": files to bring in, something ahead, an account, and the month
/// to finish. A dot shows while a month waits.
private struct CalmAddMenu<Content: View>: View {
    @ViewBuilder var label: Content

    @Environment(AppNavigation.self) private var navigation
    @Environment(LibraryStore.self) private var library
    @Environment(CheckInStore.self) private var checkIn
    @Environment(\.locale) private var locale

    var body: some View {
        let status = checkIn.status
        Menu {
            Button("Bring In Files…", systemImage: AppSymbol.importData) { navigation.startImport() }
                .disabled(!library.canEdit)
            Button("Something Ahead…", systemImage: "calendar.badge.plus") {
                navigation.showPlan(at: PlanRoute(sheet: .newEvent))
            }
            .disabled(!library.canEdit || library.sortedPlans.isEmpty)
            Button("New Account…", systemImage: "plus.rectangle.on.rectangle") { navigation.newAccount() }
                .disabled(!library.canEdit)
            Divider()
            Button(CalmWords.checkIn(status, locale: locale), systemImage: AppSymbol.checkIn) {
                navigation.startCheckIn()
            }
        } label: {
            label
                .overlay(alignment: .topTrailing) {
                    if status.isActive {
                        Circle()
                            .fill(Calm.over)
                            .stroke(Palette.page, lineWidth: 2)
                            .frame(width: 14, height: 14)
                            .accessibilityHidden(true)
                    }
                }
        }
        .menuStyle(.button)
        .menuIndicator(.hidden)
        .buttonStyle(.plain)
        .accessibilityLabel("Add")
        .accessibilityValue(status.isActive ? Text(verbatim: status.summary(locale: locale)) : Text(verbatim: ""))
    }
}

/// The frame's words.
enum CalmWords {
    /// What the "+" says of the check-in: "Finish November" once it's due,
    /// "Continue November" while it's under way, else "Check In Now".
    static func checkIn(_ status: CheckInStatus, locale: Locale = .current) -> String {
        if let openDate = status.openDate { return "Continue \(AmountFormat.monthName(openDate, locale: locale))" }
        guard status.isDue, status.lastCheckIn != nil else { return "Check In Now" }
        return "Finish \(AmountFormat.monthName(status.nextCheckIn, locale: locale))"
    }
}

// MARK: - Mac and iPad

/// The Mac, and iPad in regular width: the places in a sidebar, what's
/// left of today's pages under them, and the "+" at its foot.
private struct CalmSidebar: View {
    @Environment(AppNavigation.self) private var navigation
    @Environment(LibraryStore.self) private var library

    var body: some View {
        NavigationSplitView {
            List(selection: selection) {
                ForEach(CalmPlace.allCases) { place in
                    Label(place.title, systemImage: place.symbol)
                        .tag(place.sidebarItem)
                }
                Section("Library") {
                    Text("Money In and Out").tag(SidebarItem.months)
                    Text("Bring In Files").tag(SidebarItem.importData)
                    Text("Instruments").tag(SidebarItem.instruments)
                    Text("Sync & backups").tag(SidebarItem.sync)
                }
            }
            .navigationTitle("Last Monday")
            .navigationSplitViewColumnWidth(min: 220, ideal: 270)
            .calmToolbar()
            .safeAreaInset(edge: .bottom) {
                CalmAddMenu {
                    Label("Add", systemImage: "plus")
                        .font(.app(.callout).weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: Calm.touchTarget)
                        .background(Calm.accent, in: Capsule(style: .continuous))
                        .contentShape(Capsule(style: .continuous))
                }
                .padding(Metrics.m)
            }
        } detail: {
            SidebarDetail(navigation: navigation, item: navigation.sidebarSelection ?? .plans)
                .font(.app(.body))
                .safeAreaInset(edge: .bottom) {
                    TrialBar().padding(.horizontal, Metrics.l).padding(.bottom, Metrics.m)
                }
        }
        .onChange(of: library.revision, initial: true) {
            navigation.libraryChanged(library.library, today: .today())
        }
    }

    /// The list's selection, which it never clears. A plan's or a group's
    /// page keeps its place's row selected.
    private var selection: Binding<SidebarItem?> {
        Binding(get: {
            guard let item = navigation.sidebarSelection else { return nil }
            return item == .months ? item : CalmPlace(item)?.sidebarItem ?? item
        }, set: { item in
            if let item { navigation.sidebarSelection = item }
        })
    }
}

private extension View {
    /// The gear beside what the screen's own toolbar has. On the Mac,
    /// Settings is a window (⌘,).
    @ViewBuilder
    func calmToolbar() -> some View {
        #if os(iOS)
        toolbar {
            ToolbarItem(placement: .primaryAction) { SettingsButton() }
        }
        #else
        self
        #endif
    }
}

#if DEBUG
#Preview("The new frame") {
    let model = AppModel.preview(defaults: "preview-new-design")
    model.preferences.usesNewDesign = true
    model.navigation.isNewDesign = true
    return RootView().appEnvironment(model)
}
#endif
