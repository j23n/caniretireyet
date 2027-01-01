import Glance
import Model
import SwiftUI

/// Settings › Notifications (UI.md, "Notifications"): the yearly notes. This
/// device only.
/// Each control changes the settings from its own setter, so opening the
/// page changes nothing; turning a note on asks for permission first, and
/// when notifications aren't allowed, nothing turns on and the page says so.
struct NotificationsScreen: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(NoteStore.self) private var notes
    @State private var notAllowed = false

    var body: some View {
        Form {
            Section {
                yearly("Your year", detail: "Early January, your year in review", \.yourYear)
                yearly("Birthday", detail: "How far your last Monday is", \.birthday)
                yearly("Records anniversary", detail: "How far you've come since you started", \.recordsAnniversary)
                yearly("Plan check-up", detail: "A year after your plan last changed", \.planCheckUp)
            } footer: {
                VStack(alignment: .leading, spacing: Metrics.s) {
                    Text("Notes show ages, years and percentages, never amounts. On this device only, so you aren't told twice.")
                    if notAllowed {
                        Text("Notifications are off for this app. Turn them on in the system settings to get notes.")
                            .foregroundStyle(Palette.warning)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Notifications")
    }

    private func yearly(_ title: String, detail: String, _ keyPath: WritableKeyPath<NoteSettings, Bool>) -> some View {
        Toggle(isOn: binding(keyPath)) {
            Text(title)
            Text(detail)
        }
    }

    private func binding<Value: Equatable>(_ keyPath: WritableKeyPath<NoteSettings, Value>) -> Binding<Value> {
        Binding(
            get: { preferences.notes[keyPath: keyPath] },
            set: { value in
                var settings = preferences.notes
                settings[keyPath: keyPath] = value
                apply(settings)
            })
    }

    private func apply(_ settings: NoteSettings) {
        guard settings != preferences.notes else { return }
        Task {
            notAllowed = !(await notes.apply(settings))
        }
    }

    /// What Settings shows next to *Notifications*: "Once a year" or "Off".
    nonisolated static func summary(_ settings: NoteSettings) -> String {
        settings.isAnyOn ? "Once a year" : "Off"
    }
}
