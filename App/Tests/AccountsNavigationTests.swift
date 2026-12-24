import Foundation
import Model
import Testing
@testable import CanIRetireYet

/// An account opened from elsewhere in the app, in the sidebar layout.
@MainActor
struct AccountsNavigationTests {
    @Test func showingAnAccountPushesItOverAccounts() throws {
        let account = try #require(PreviewLibrary.library.accounts.keys.first)
        let navigation = AppNavigation()
        navigation.layout = .sidebar
        navigation.showAccount(account)
        #expect(navigation.sidebarSelection == .accounts)
        #expect(navigation.accountsPath.count == 1)

        navigation.sidebarSelection = .plan
        #expect(navigation.accountsPath.isEmpty)
    }
}
