import Foundation
import Glance
import Model
import Planner
import Testing
@testable import CanIRetireYet

/// The words of Settings › Notifications (UI.md, "Notifications").
struct JourneyWordsTests {
    @Test func settingsSaysWhichNotesAreOn() {
        #expect(NotificationsScreen.summary(.standard) == "Once a year")
        #expect(NotificationsScreen.summary(.off) == "Off")
    }
}
