import SwiftUI

/// Settings › General, on the Mac and iPad: ``SettingsSwitches`` on a page
/// of their own.
struct GeneralSettings: View {
    var body: some View {
        Form {
            Section { SettingsSwitches() }
        }
        .formStyle(.grouped)
        .navigationTitle("General")
    }
}

/// What this device does on its own, a switch each: hiding amounts from the
/// start, the lock, and covering the app in the app switcher (iPhone and
/// iPad) or the menu bar item (the Mac). Hiding amounts right now is the
/// eye's, on every page. A row each, for a card or a form's section.
struct SettingsSwitches: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLock.self) private var lock

    var body: some View {
        @Bindable var preferences = preferences
        @Bindable var lock = lock
        row("Start with amounts hidden", detail: "The eye shows them", isOn: $preferences.hideAmountsOnLaunch)
        row(LockMethod.device.title, detail: lock.needsPasscode ? LockMethod.needsPasscode : Self.whenItAsks,
            isWarning: lock.needsPasscode, isOn: $lock.asks)
        #if os(macOS)
        row("Show your last Monday in the menu bar", detail: "A click shows this month’s budget too",
            isOn: $preferences.showsMenuBarItem)
        #else
        // The lock covers the app there too.
        if !lock.asks {
            row("Cover the app in the app switcher", detail: "The whole screen, not only amounts",
                isOn: $preferences.hideInAppSwitcher)
        }
        #endif
    }

    #if os(macOS)
    private static let whenItAsks = "When the app opens"
    #else
    private static let whenItAsks = "Each time you open the app"
    #endif

    private func row(_ title: String, detail: String, isWarning: Bool = false, isOn: Binding<Bool>) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.app(.body))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: detail)
                    .font(.app(.footnote))
                    .foregroundStyle(isWarning ? Palette.warning : Palette.secondaryInk)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.rowSwitch)
        .padding(.vertical, Metrics.s)
    }
}

#Preview("General") {
    NavigationStack { GeneralSettings() }.previewEnvironment()
}
