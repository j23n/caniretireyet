import SwiftUI

/// Covers the app while it isn't active, if the user asked for it (UI.md,
/// "Privacy": cover the app in the app switcher) or for the app's lock.
struct PrivacyCover: View {
    var body: some View {
        ZStack {
            Palette.page.ignoresSafeArea()
            Image(systemName: "lock.fill")
                .font(.app(.largeTitle))
                .foregroundStyle(Palette.mutedInk)
                .accessibilityLabel("Hidden")
        }
    }
}

#if os(iOS)
/// A window with a ``PrivacyCover`` over each of the app's that isn't active.
/// The root view's own cover is under the sheets that are open; this one is
/// over them. It's there before the system takes the app switcher's picture.
@MainActor
final class SwitcherCovers: NSObject {
    private var lock: (@MainActor () -> AppLock)?
    private var windows: [String: UIWindow] = [:]

    /// Covers from now on, when the lock of the moment says so: another test
    /// profile brings another one.
    func start(lock: @escaping @MainActor () -> AppLock) {
        guard self.lock == nil else { return }
        self.lock = lock
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(cover), name: UIScene.willDeactivateNotification, object: nil)
        center.addObserver(self, selector: #selector(uncover), name: UIScene.didActivateNotification, object: nil)
        center.addObserver(self, selector: #selector(uncover), name: UIScene.didDisconnectNotification, object: nil)
    }

    /// A locked app is covered already, by the lock, which stays in sight
    /// behind the system's question.
    @objc private func cover(_ note: Notification) {
        guard let scene = note.object as? UIWindowScene, let lock = lock?(),
              lock.coversInAppSwitcher, !lock.isLocked,
              windows[scene.session.persistentIdentifier] == nil else { return }
        let window = UIWindow(windowScene: scene)
        // Over everything but the lock (AppLock's windows).
        window.windowLevel = .alert
        window.rootViewController = UIHostingController(rootView: PrivacyCover())
        // Not the key window, so a field keeps its keyboard.
        window.isHidden = false
        windows[scene.session.persistentIdentifier] = window
    }

    @objc private func uncover(_ note: Notification) {
        guard let scene = note.object as? UIScene else { return }
        windows.removeValue(forKey: scene.session.persistentIdentifier)?.isHidden = true
    }
}
#endif
