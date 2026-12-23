import Testing
@testable import CanIRetireYet

/// The licenses are in the app, not only named.
@MainActor
struct AcknowledgmentsTests {
    @Test func everyLicenseIsInTheApp() throws {
        for item in AcknowledgmentsScreen.items {
            let text = try #require(item.text, "\(item.name)")
            #expect(text.localizedCaseInsensitiveContains("copyright"), "\(item.name)")
        }
    }
}
