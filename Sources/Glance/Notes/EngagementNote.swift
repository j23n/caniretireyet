import Foundation
import Model

/// A note the app schedules (UI.md, "Notifications"): when it shows, its
/// words and where tapping it goes. Notes show ages, years and
/// percentages, never amounts.
public struct EngagementNote: Hashable, Sendable, Identifiable {
    /// Which note it is.
    public enum Kind: String, Hashable, Sendable, CaseIterable {
        /// The year in review, on 3 January.
        case yourYear
        case birthday
        /// The anniversary of the first record.
        case recordsAnniversary
        /// A year after the main plan last changed.
        case planCheckUp
    }

    public var kind: Kind
    public var time: NoteTime
    public var title: String
    public var body: String
    /// Where tapping it goes.
    public var link: GlanceLink

    public init(kind: Kind, time: NoteTime, title: String, body: String, link: GlanceLink) {
        self.kind = kind
        self.time = time
        self.title = title
        self.body = body
        self.link = link
    }

    /// The same for the same kind on the same day: "birthday-2026-10-20".
    public var id: String { "\(kind.rawValue)-\(time.date)" }
}
