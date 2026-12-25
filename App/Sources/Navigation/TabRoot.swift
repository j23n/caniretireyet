#if os(iOS)
import SwiftUI

/// iPhone (and iPad in compact width): five tabs (UI.md, "Navigation").
/// While a check-in is due or under way, Today's tab has a badge and its
/// first card opens it. Settings opens from the gear in Today's toolbar.
struct TabRoot: View {
    @Environment(AppNavigation.self) private var navigation
    @Environment(CheckInStore.self) private var checkIn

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
            .badge(checkIn.status.needsYou ? 1 : 0)
            Tab("Budget", systemImage: AppSymbol.budget, value: AppTab.budget) {
                NavigationStack {
                    BudgetScreen()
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
