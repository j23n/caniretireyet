import Foundation
import Glance
import Model
import Planner
import Testing
@testable import CanIRetireYet

/// The words of the check-in's end and Settings › Notifications (UI.md,
/// "After saving", "Notifications").
struct JourneyWordsTests {
    private let english = Locale(identifier: "en_US")

    @Test func settingsSaysWhichNotesAreOn() {
        #expect(NotificationsScreen.summary(.standard) == "Monthly and yearly")
        #expect(NotificationsScreen.summary(.off) == "Off")
        #expect(NotificationsScreen.summary(NoteSettings(monthly: true, yourYear: false)) == "Monthly")
        #expect(NotificationsScreen.summary(NoteSettings(monthly: false, birthday: true)) == "Yearly")
    }
}
