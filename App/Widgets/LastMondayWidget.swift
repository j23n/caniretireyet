import SwiftUI
import WidgetKit

/// The day you could stop (UI.md, "Widgets"), on teal and on the lock
/// screen. It opens Plan. It keeps the kind of the countdown it replaces, so
/// placed widgets become this one.
struct LastMondayWidget: Widget {
    static let kind = "RetireIn"

    var body: some WidgetConfiguration {
        glance(kind: Self.kind, name: "Last Monday",
               description: "The day you can stop working, as your main plan works it out.",
               families: [.small, .medium, .inline, .rectangular], link: .today) { entry, family in
            switch family {
            case .inline: StopInline(entry: entry)
            case .rectangular: StopRectangular(entry: entry)
            default: StopCard(entry: entry, isWide: family == .medium)
            }
        }
    }
}
