import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Where the monthly check-in stands (UI.md, "The design"), as VoiceOver
/// reads it on the "+".
struct CheckInScheduleTests {
    private let english = Locale(identifier: "en_US")

    /// It names the month of the check-in it opens.
    @Test func aCheckInAfterMissedMonthsIsForToday() {
        let status = CheckInSchedule.status(today: "2026-12-23", lastCheckIn: "2026-09-30")
        #expect(status.nextCheckIn == CheckInDates.suggested(today: "2026-12-23", lastCheckIn: "2026-09-30"))
        #expect(status.isDue)
        #expect(status.summary(locale: english) == "December check-in · ready to start")
        let early = CheckInSchedule.status(today: "2026-11-02", lastCheckIn: "2026-09-30")
        #expect(early.summary(locale: english) == "October check-in · ready to start")
    }
}
