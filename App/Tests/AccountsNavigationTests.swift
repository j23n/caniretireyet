import Foundation
import Model
import SwiftUI
import Testing
import Tracker
@testable import CanIRetireYet

/// The accounts in the sidebar layout (UI.md, "Navigation"), from the
/// example library (``PreviewLibrary``): a group's row lists that group's
/// accounts alone, and a selected group left without open accounts gives
/// way to *Accounts*.
@MainActor
struct AccountsNavigationTests {
    private func list(_ library: Library = PreviewLibrary.library, group: AccountGroup? = nil) -> AccountList {
        AccountList(library: library, valuator: Valuator(library: library), group: group,
                    today: PreviewLibrary.latestCheckIn, includesSparklines: false)
    }

    @Test func aGroupListsOnlyItsAccounts() throws {
        let all = list()
        try #require(all.sections.count >= 2)
        for section in all.sections {
            let group = list(group: section.group)
            #expect(group.sections == [section])
            #expect(group.closed == all.closed.filter { $0.account.group == section.group })
        }
    }

    @Test func aGroupWithoutOpenAccountsGivesWayToAccounts() throws {
        var library = PreviewLibrary.library
        let group = try #require(list(library).sections.first).group
        let navigation = AppNavigation()
        navigation.sidebarSelection = .accountGroup(group)

        navigation.libraryChanged(library, today: PreviewLibrary.latestCheckIn)
        #expect(navigation.sidebarSelection == .accountGroup(group))

        for (id, account) in library.accounts where account.group == group {
            library.accounts[id]?.closed = PreviewLibrary.latestCheckIn.adding(days: -1)
        }
        navigation.accountsPath.append(try #require(library.accounts.values.first { $0.group == group }).id)
        navigation.libraryChanged(library, today: PreviewLibrary.latestCheckIn)
        #expect(navigation.sidebarSelection == .accounts)
        // The detail pushed over the group stays, over every account.
        #expect(navigation.accountsPath.count == 1)
    }

    @Test func showingAnAccountPushesItOverTheAccounts() throws {
        let account = try #require(PreviewLibrary.library.accounts.keys.first)
        let navigation = AppNavigation()
        navigation.layout = .sidebar
        navigation.showAccount(account)
        #expect(navigation.sidebarSelection == .accounts)
        #expect(navigation.accountsPath.count == 1)

        navigation.sidebarSelection = .today
        #expect(navigation.accountsPath.isEmpty)
    }

    /// With tabs, the accounts keep their place while you're elsewhere.
    @Test func theAccountsTabKeepsItsPlace() throws {
        let account = try #require(PreviewLibrary.library.accounts.keys.first)
        let navigation = AppNavigation()
        navigation.layout = .tabs
        navigation.showAccount(account)
        #expect(navigation.tab == .accounts)
        #expect(navigation.accountsPath.count == 1)
        navigation.showSpending()
        #expect(navigation.tab == .spending)
        #expect(navigation.accountsPath.count == 1)
        navigation.showAccounts()
        #expect(navigation.tab == .accounts)
        #expect(navigation.accountsPath.isEmpty)
    }

    /// Files have a page of their own in the sidebar, and open over Today with tabs.
    @Test func filesOpenInTheSidebarOrOverToday() {
        let navigation = AppNavigation()
        navigation.layout = .sidebar
        navigation.showFiles()
        #expect(navigation.sidebarSelection == .files)
        navigation.layout = .tabs
        navigation.tab = .spending
        navigation.showFiles()
        #expect(navigation.tab == .today)
        #expect(navigation.todayPath.count == 1)
        navigation.showFiles()
        #expect(navigation.todayPath.count == 1)
    }

    @Test func pricesOpenOnAccounts() {
        let navigation = AppNavigation()
        navigation.layout = .tabs
        navigation.showPrices()
        #expect(navigation.tab == .accounts)
        #expect(navigation.accountsPath == NavigationPath([AccountsPage.prices]))
    }
}
