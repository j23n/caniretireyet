import Foundation
import Model

/// Which notes you get (UI.md, "Notifications"). Kept on the device that
/// shows them, not in the library, so you aren't told twice.
public struct NoteSettings: Hashable, Sendable, Codable {
    /// *Your year*, on 3 January.
    public var yourYear: Bool
    /// On your birthday.
    public var birthday: Bool
    /// On the anniversary of your first record.
    public var recordsAnniversary: Bool
    /// A year after the main plan last changed.
    public var planCheckUp: Bool

    public init(yourYear: Bool = true, birthday: Bool = false, recordsAnniversary: Bool = false,
                planCheckUp: Bool = false) {
        self.yourYear = yourYear
        self.birthday = birthday
        self.recordsAnniversary = recordsAnniversary
        self.planCheckUp = planCheckUp
    }

    /// The notes turned on as the app suggests: *Your year*.
    public static let standard = NoteSettings()

    /// No notes at all.
    public static let off = NoteSettings(yourYear: false)

    /// Whether any note is on.
    public var isAnyOn: Bool {
        yourYear || birthday || recordsAnniversary || planCheckUp
    }

    /// Whether these settings turn on a note that `old` has off: only then
    /// is permission asked for.
    public func turnsOnNote(from old: NoteSettings) -> Bool {
        (yourYear && !old.yourYear) || (birthday && !old.birthday)
            || (recordsAnniversary && !old.recordsAnniversary) || (planCheckUp && !old.planCheckUp)
    }
}

/// A day and a time of day, in the device's time zone, when a note shows.
public struct NoteTime: Hashable, Sendable, Comparable {
    public var date: CalendarDate
    public var hour: Int
    public var minute: Int

    public init(date: CalendarDate, hour: Int, minute: Int) {
        self.date = date
        self.hour = hour
        self.minute = minute
    }

    public static func < (lhs: NoteTime, rhs: NoteTime) -> Bool {
        (lhs.date, lhs.hour, lhs.minute) < (rhs.date, rhs.hour, rhs.minute)
    }
}
