#if FEEDBACK
import FeedbackKit
#endif
import SwiftUI

/// Settings › About: the version, the library's format, the licenses and
/// what the results are. In Debug and TestFlight builds, tapping the version
/// seven times shows the Test profiles section (``TestProfilesSettings``)
/// under it; Debug builds have Feedback's there too.
struct AboutPage: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppSession.self) private var session: AppSession?
    /// Taps on the version so far, toward showing the Test profiles section.
    @State private var versionTaps = 0

    var body: some View {
        Form {
            Section {
                LabeledContent("Version", value: AppVersion.text)
                    .contentShape(Rectangle())
                    .onTapGesture(perform: countVersionTap)
                LabeledContent("Library format", value: "\(library.settings.schemaVersion)")
                NavigationLink("Acknowledgments") { AcknowledgmentsScreen() }
            } footer: {
                Text(AboutText.about)
            }
            TestProfilesSettings()
            #if FEEDBACK
            FeedbackSection()
            #endif
        }
        .formStyle(.grouped)
        .navigationTitle("About")
        .task { await session?.profiles?.checkAvailability() }
    }

    /// The seventh tap on the version shows the Test profiles section, where
    /// this build has it.
    private func countVersionTap() {
        guard let profiles = session?.profiles, profiles.isAvailable, !profiles.isRevealed else { return }
        versionTaps += 1
        if versionTaps >= 7 {
            versionTaps = 0
            profiles.isRevealed = true
        }
    }
}

/// The app's version and build: "1.0 (1234)".
enum AppVersion {
    static var text: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}

/// Test profiles, while they show: until they're hidden, and while one is
/// open. Previews have no session.
struct TestProfilesSettings: View {
    @Environment(AppSession.self) private var session: AppSession?

    var body: some View {
        if let session, let profiles = session.profiles, profiles.isAvailable,
           profiles.isRevealed || profiles.active != nil {
            TestProfilesSection(session: session, profiles: profiles)
        }
    }
}

#if FEEDBACK
/// Sending feedback from the app, in Debug builds (`Feedback.swift`): on or off, the gestures,
/// the token and what's waiting to be sent. Previews have no feedback center.
struct FeedbackSection: View {
    @Environment(FeedbackCenter.self) private var feedback: FeedbackCenter?

    var body: some View {
        if let feedback {
            FeedbackSettingsSection(center: feedback)
        }
    }
}
#endif

#Preview("About") {
    NavigationStack { AboutPage() }.previewEnvironment()
}
