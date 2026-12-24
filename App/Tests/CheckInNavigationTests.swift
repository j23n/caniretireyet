import Foundation
import Testing
@testable import CanIRetireYet

/// The full-screen check-in on iPhone (UI.md, "The end of a month"): it can only be
/// saved or cancelled, so a link or a widget opens nothing while it's
/// unsaved; once it's saved, a link closes it, then opens its place.
@MainActor
struct CheckInNavigationTests {
    private func openCheckIn() -> AppNavigation {
        let navigation = AppNavigation()
        navigation.layout = .tabs
        navigation.startCheckIn()
        return navigation
    }

    @Test func anOpenCheckInKeepsLinksOut() {
        let navigation = openCheckIn()
        navigation.showBudget()
        #expect(navigation.tab == .plan)
        #expect(navigation.sidebarSelection == .plan)
        navigation.showAccount("conto-fineco")
        #expect(navigation.tab == .plan)
        #expect(navigation.accountsPath.isEmpty)
        navigation.showMonths()
        #expect(navigation.budgetPath.isEmpty)
        #expect(navigation.isCheckInPresented)
    }

    @Test func aSavedCheckInClosesForALink() async throws {
        let navigation = openCheckIn()
        navigation.isCheckInSaved = true
        navigation.showBudget()
        #expect(!navigation.isCheckInPresented)
        #expect(!navigation.isCheckInSaved)
        // finishCheckIn(then:) opens the place once the cover has closed.
        let deadline = Date().addingTimeInterval(5)
        while navigation.tab != .budget, Date() < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(navigation.tab == .budget)
    }
}
