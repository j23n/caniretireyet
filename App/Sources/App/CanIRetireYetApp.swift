#if FEEDBACK
import FeedbackKit
#endif
import SwiftUI

/// The app, shared by iPhone, iPad and Mac.
///
/// One `AppModel` holds every store; each scene injects them with
/// `.appEnvironment(model)`, and the `AppSession` that holds the model,
/// which replaces it when a test profile is opened or left. The Mac also
/// gets the Settings window (⌘,) and the menu bar item, and every platform
/// gets the menu commands (UI.md, "Menu commands").
///
/// **The Mac window** opens at 1200 × 800 and can be made as small as
/// 900 × 600. A window can't be smaller than the minimum size of its
/// content, so the root's minimum is fixed (``FixedMinimumSize``) rather
/// than measured through the pages, whose minimums move as they lay out
/// for a narrower width; every page's content scrolls, or is pinned and short.
@main
struct CanIRetireYetApp: App {
    @State private var session = AppSession.atLaunch()
    /// Of all the app's windows together.
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @UIApplicationDelegateAdaptor private var pushes: PushListener
    @State private var switcherCovers = SwitcherCovers()
    #else
    @NSApplicationDelegateAdaptor private var pushes: PushListener
    #endif

    private var model: AppModel { session.model }

    var body: some Scene {
        WindowGroup(id: AppWindow.id) {
            #if os(macOS)
            FixedMinimumSize(minWidth: 900, minHeight: 600) {
                root
            }
            #else
            root
            #endif
        }
        #if os(macOS)
        .defaultSize(width: 1_200, height: 800)
        .windowResizability(.contentMinSize)
        #endif
        .onChange(of: scenePhase, initial: true) { _, phase in
            pushes.sync = { [session] in
                await session.model.start()
                await session.model.encryptedSync.syncAfterPush()
            }
            // Between the two, when another window or app is in front, it goes on.
            if phase == .active { model.encryptedSync.setActive(true) }
            if phase == .background { model.encryptedSync.setActive(false) }
            #if os(iOS)
            switcherCovers.start { [session] in session.model.lock }
            if phase == .background { model.lock.wentAway() }
            #endif
            if phase == .active { Task { await model.lock.becameActive() } }
        }
        .commands {
            AppCommands(preferences: model.preferences, navigation: model.navigation,
                        files: model.files)
            #if FEEDBACK
            FeedbackCommands(center: model.feedback)
            #endif
        }

        #if os(macOS)
        Settings {
            SettingsRoot()
                .appEnvironment(model)
                .environment(session)
                .frame(minWidth: 700, idealWidth: 760, minHeight: 480, idealHeight: 620)
        }
        .defaultSize(width: 760, height: 620)

        MenuBarItem(model: model)
        #endif
    }

    /// The window's content: the root view with every store, built again
    /// for each model the session opens.
    private var root: some View {
        RootView()
            .testProfileBanner()
            .appEnvironment(model)
            .environment(session)
            .task {
                await model.start()
                await session.leaveProfileIfUnavailable()
            }
            .id(session.generation)
    }
}
