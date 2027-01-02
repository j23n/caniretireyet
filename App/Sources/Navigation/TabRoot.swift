#if os(iOS)
import SwiftUI

/// iPhone (and iPad in compact width): five tabs (UI.md, "Navigation").
/// The files are a page over Today. Settings opens from the gear in Today's
/// toolbar.
struct TabRoot: View {
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        @Bindable var navigation = navigation
        return TabView(selection: $navigation.tab) {
            Tab("Today", systemImage: AppSymbol.today, value: AppTab.today) {
                NavigationStack(path: $navigation.todayPath) {
                    TodayScreen()
                        .todayToolbar()
                        .appDestinations()
                }
            }
            Tab("Spending", systemImage: AppSymbol.spending, value: AppTab.spending) {
                NavigationStack {
                    SpendingScreen()
                        .appDestinations()
                }
            }
            Tab("So far", systemImage: AppSymbol.soFar, value: AppTab.soFar) {
                NavigationStack {
                    SoFarScreen()
                        .appDestinations()
                }
            }
            Tab("Ahead", systemImage: AppSymbol.ahead, value: AppTab.ahead) {
                NavigationStack(path: $navigation.planPath) {
                    PlanScreen(planID: navigation.selectedPlan)
                        .appDestinations()
                }
            }
            Tab("Accounts", systemImage: AppSymbol.accounts, value: AppTab.accounts) {
                NavigationStack(path: $navigation.accountsPath) {
                    AccountsScreen()
                        .appDestinations()
                }
            }
        }
    }
}

#Preview("Tabs") {
    TabRoot()
        .previewEnvironment()
}
#endif
