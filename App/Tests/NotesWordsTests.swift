import Foundation
import Glance
import Model
import Testing
@testable import CanIRetireYet

/// The words of Settings › Notes (UI.md, "Notifications").
struct NotesWordsTests {
    @Test func settingsSaysWhichNotesAreOn() {
        #expect(NotificationsScreen.summary(.standard) == "Monthly and yearly")
        #expect(NotificationsScreen.summary(.off) == "Off")
        #expect(NotificationsScreen.summary(NoteSettings(monthly: true, yourYear: false)) == "Monthly")
        #expect(NotificationsScreen.summary(NoteSettings(monthly: false, birthday: true)) == "Yearly")
    }
}
