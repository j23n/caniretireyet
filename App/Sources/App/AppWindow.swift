#if os(macOS)
import AppKit
#endif

/// The app's main windows: the `WindowGroup`'s ID, and on the Mac bringing
/// one forward from what isn't one, Settings and the menu bar item.
@MainActor
enum AppWindow {
    /// The `WindowGroup`'s, for `openWindow`.
    nonisolated static let id = "main"

    #if os(macOS)
    /// Brings the main window used last to the front, out of the Dock too.
    /// Returns whether there's one besides `other`, the window it's asked from.
    @discardableResult
    static func bringForward(from other: NSWindow? = nil) -> Bool {
        // A panel, such as the menu bar item's, can't be main. SwiftUI names
        // Settings' window so.
        let isMain: (NSWindow) -> Bool = { window in
            window !== other && window.canBecomeMain && window.identifier?.rawValue.contains("Settings") != true
        }
        // Front to back; a minimized one isn't in it.
        guard let window = NSApp.orderedWindows.first(where: { isMain($0) })
                ?? NSApp.windows.first(where: { $0.isMiniaturized && isMain($0) }) else { return false }
        window.deminiaturize(nil)
        window.makeKeyAndOrderFront(nil)
        NSApp.activate()
        return true
    }
    #endif
}
