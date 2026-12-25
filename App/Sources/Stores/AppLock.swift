import LocalAuthentication
import Observation
import SwiftUI

/// *Ask for Face ID when the app opens* (UI.md, "The app's lock"): whether the app waits for
/// Face ID, Touch ID or the device's passcode before it shows anything.
/// It's a setting of this device, off by default.
///
/// The app is locked when it launches, and on iPhone and iPad again each
/// time it goes to the background. It only covers the screens: the library
/// opens, syncs and updates the widgets behind it.
@MainActor
@Observable
final class AppLock {
    enum Answer: Sendable {
        case passed
        /// Not the owner, or they canceled.
        case refused
        /// The device has no passcode, so there's nothing to ask for.
        case unavailable
    }

    private(set) var isLocked: Bool
    /// Whether nothing was shown since launch. Then the screens wait for the
    /// lock; later they stay as they are, with what was typed, under a cover.
    private(set) var isClosed: Bool
    /// Whether it couldn't be turned on, because the device has no passcode.
    private(set) var needsPasscode = false

    /// Whether the app asks. Turning it on asks once, so nobody turns on a
    /// lock they can't open.
    var asks: Bool {
        get { preferences.asksToOpen }
        set { Task { await turn(on: newValue) } }
    }

    /// Whether the app is covered while it isn't active: the app switcher
    /// shows no more than a locked app does.
    var coversInAppSwitcher: Bool {
        #if os(iOS)
        preferences.hideInAppSwitcher || preferences.asksToOpen
        #else
        preferences.hideInAppSwitcher
        #endif
    }

    @ObservationIgnored private let preferences: AppPreferences
    @ObservationIgnored private let ask: @MainActor (_ reason: String) async -> Answer
    @ObservationIgnored private var isAsking = false
    @ObservationIgnored private var isActive = false
    /// Whether becoming active asks on its own: once each time it locks, as
    /// the system's own question makes the app inactive and active again.
    @ObservationIgnored private var asksAtOnce = true
    #if os(iOS)
    @ObservationIgnored private let covers = LockCovers()
    #endif

    init(preferences: AppPreferences,
         ask: @escaping @MainActor (_ reason: String) async -> Answer = AppLock.askDevice) {
        self.preferences = preferences
        self.ask = ask
        isLocked = preferences.asksToOpen
        isClosed = preferences.asksToOpen
    }

    func turn(on isOn: Bool) async {
        needsPasscode = false
        guard isOn else {
            preferences.asksToOpen = false
            return
        }
        switch await ask("Ask each time you open the app") {
        case .passed: preferences.asksToOpen = true
        case .refused: break
        case .unavailable: needsPasscode = true
        }
    }

    /// The app went to the background, on iPhone or iPad.
    func wentAway() {
        isActive = false
        guard preferences.asksToOpen else { return }
        isLocked = true
        asksAtOnce = true
        cover()
    }

    func becameActive() async {
        isActive = true
        cover()
        guard isLocked, asksAtOnce, !isAsking else { return }
        asksAtOnce = false
        await open()
    }

    /// Asks, and shows the app once the answer is right. A device whose
    /// passcode was removed since opens without asking: it has nothing left
    /// to ask for, and the library must not be lost to its owner.
    func open() async {
        guard isLocked, !isAsking else { return }
        isAsking = true
        defer { isAsking = false }
        var answer = await ask("Open your library")
        // Leaving the app cancels the question, and that answer may come
        // only once the app is back: that's a new time to ask.
        while answer == .refused, isActive, asksAtOnce {
            asksAtOnce = false
            answer = await ask("Open your library")
        }
        guard answer != .refused else { return }
        isLocked = false
        isClosed = false
        #if os(iOS)
        covers.hide()
        #endif
    }

    /// Covers each window that isn't yet, while the app is locked: also one
    /// that opens on iPad after a "no".
    func cover() {
        #if os(iOS)
        if isLocked && !isClosed { covers.show(for: self) }
        #endif
    }

    /// Asks with Face ID or Touch ID, or the device's passcode instead.
    static func askDevice(_ reason: String) async -> Answer {
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            return error?.code == LAError.Code.passcodeNotSet.rawValue ? .unavailable : .refused
        }
        let passed = try? await context.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)
        return passed == true ? .passed : .refused
    }
}

/// What the device asks for first.
enum LockMethod: CaseIterable {
    case face, finger, code

    /// Asked each time: it changes when a face or a finger is added.
    static var device: LockMethod {
        let context = LAContext()
        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: nil) else { return .code }
        return switch context.biometryType {
        case .faceID: .face
        case .touchID: .finger
        default: .code
        }
    }

    /// The setting's name.
    var title: String {
        switch self {
        case .face: "Ask for Face ID when the app opens"
        case .finger: "Ask for Touch ID when the app opens"
        #if os(macOS)
        case .code: "Ask for your password when the app opens"
        #else
        case .code: "Ask for your passcode when the app opens"
        #endif
        }
    }

    #if os(macOS)
    static let needsPasscode = "This Mac has no password to ask for. Set one in the system settings first."
    #else
    static let needsPasscode = "This device has no passcode to ask for. Set one in the system settings first."
    #endif
}

#if os(iOS)
/// A window over each of the app's, so the lock covers sheets and
/// full-screen covers too, and leaves them as they were.
@MainActor
private final class LockCovers {
    private var windows: [String: UIWindow] = [:]

    func show(for lock: AppLock) {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        windows = windows.filter { id, _ in scenes.contains { $0.session.persistentIdentifier == id } }
        for scene in scenes where windows[scene.session.persistentIdentifier] == nil {
            for window in scene.windows { window.endEditing(true) }
            let host = UIHostingController(rootView: LockedView(lock: lock))
            host.view.accessibilityViewIsModal = true
            let window = UIWindow(windowScene: scene)
            window.windowLevel = .alert + 1
            window.rootViewController = host
            window.makeKeyAndVisible()
            windows[scene.session.persistentIdentifier] = window
        }
    }

    func hide() {
        for window in windows.values {
            window.isHidden = true
            window.windowScene?.windows.first { $0.windowLevel == .normal && !$0.isHidden }?.makeKey()
        }
        windows = [:]
    }
}
#endif
