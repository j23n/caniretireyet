import CloudSync
#if FEEDBACK
import FeedbackKit
#endif
import Model
import Prices
import Storage
import SwiftUI

/// Settings, or the lock while the app waits for Face ID: the Mac's window
/// of its own waits for it too.
struct SettingsRoot: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        if lock.isClosed {
            LockedView(lock: lock)
        } else {
            SettingsScreen()
        }
    }
}

/// Settings (UI.md, "Settings"): the library, you, prices, notifications,
/// privacy and Plus. The Mac shows it in the Settings window (⌘,);
/// iPhone and iPad in a sheet from Today's gear.
///
/// "You" is saved in the library (`library.json`); everything else belongs
/// to this device. Present it inside a `NavigationStack`.
struct SettingsScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(EncryptedSyncStore.self) private var encryptedSync
    @Environment(AppSession.self) private var session: AppSession?
    @State private var csvExport: LibraryCSVExport?

    init() {}

    var body: some View {
        Form {
            Section {
                LibraryLocationRows()
                NavigationLink("Sync") { SyncPage() }
                    .badge(encryptedSync.badge)
                NavigationLink("Files & backups") { BackupsScreen() }
                NavigationLink("About the library's files") { LibraryFilesHelp() }
                Button("Export as CSV…") {
                    csvExport = LibraryCSVExport(library: library.library, asOf: library.asOfDate)
                }
                .disabled(library.hasNoAccounts)
            } header: {
                Text("Library")
            } footer: {
                Text(syncSummary)
            }
            YouSection()
            PricesSection()
            CheckInSettingsSection()
            Section {
                NavigationLink("Categories") { CategoriesScreen() }
            } header: {
                Text("Spending")
            }
            NotesSection()
            #if os(macOS)
            MenuBarSection()
            #endif
            PrivacySection()
            PlusSection()
            #if FEEDBACK
            FeedbackSection()
            #endif
            TestProfilesSettings()
            AboutSection()
        }
        .formStyle(.grouped)
        .navigationTitle("Settings")
        .sheet(item: $csvExport) { LibraryCSVExportSheet(export: $0) }
        .task { await session?.profiles?.checkAvailability() }
    }

    private var syncSummary: String {
        if encryptedSync.model.isOn { return "Synced between your devices through iCloud, end-to-end encrypted." }
        return library.location?.kind == .iCloud
            ? "Your library is in iCloud Drive as files that aren't encrypted. Turn on sync to move it."
            : "Your library is only on this device. Turn on sync to have it on the others."
    }
}

/// The version, the library's format and the licenses. In Debug and
/// TestFlight builds, tapping the version seven times shows the Test
/// profiles section (``TestProfilesSettings``).
struct AboutSection: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppSession.self) private var session: AppSession?
    /// Taps on the version so far, toward showing the Test profiles section.
    @State private var versionTaps = 0

    var body: some View {
        Section {
            LabeledContent("Version", value: Self.version)
                .contentShape(Rectangle())
                .onTapGesture(perform: countVersionTap)
            LabeledContent("Library format", value: "\(library.settings.schemaVersion)")
            NavigationLink("Acknowledgments") { AcknowledgmentsScreen() }
        } header: {
            Text("About")
        } footer: {
            Text(AboutText.about)
        }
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

    private static var version: String {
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

/// Name, birth date, base currency, country and inflation index, saved
/// in `library.json`.
///
/// Each control writes its own field from its binding's setter, only when
/// you change it (`YouSettings`): opening Settings writes nothing, and a
/// birth date or country that isn't set stays "Not set".
struct YouSection: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    /// The name as typed; `nil` until the field is edited.
    @State private var typedName: String?
    /// Whether the birth date picker is shown before a date is picked.
    @State private var addsBirthDate = false
    @State private var error: String?

    var body: some View {
        let settings = library.settings
        let birthDate = settings.person?.birthDate
        Section {
            FormTextField(title: "Name", text: nameBinding)
                .onSubmit(saveName)
            Toggle("Birth date", isOn: hasBirthDateBinding)
            if birthDate != nil || addsBirthDate {
                DatePicker("Born", selection: birthDateBinding, in: ...Date(), displayedComponents: .date)
                    .personalControl()
                if birthDate == nil {
                    Text("Not set yet: pick the date to save it.")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            Picker("Base currency", selection: currencyBinding) {
                ForEach(CurrencyChoices.common.including(settings.baseCurrency), id: \.self) { code in
                    Text(CurrencyChoices.name(of: code, locale: locale)).tag(code)
                }
            }
            Picker("Country", selection: residenceBinding) {
                Text("Not set").tag(CountryCode?.none)
                ForEach(CountryChoices.common.including(settings.taxResidence), id: \.self) { code in
                    Text(CountryChoices.name(of: code, locale: locale)).tag(Optional(code))
                }
            }
            Picker("Inflation", selection: inflationBinding) {
                Text(InflationIndexText.automaticChoice(YouSettings.automaticInflationIndex(in: library.library),
                                                        locale: locale))
                    .tag(IndexID?.none)
                ForEach(YouSettings.inflationChoices(in: settings, locale: locale), id: \.self) { index in
                    Text(InflationIndexText.choice(index, locale: locale)).tag(Optional(index))
                }
            }
            if let error {
                Text(error).font(.app(.footnote)).foregroundStyle(Palette.critical)
                    .privacySensitiveInFeedback()
            }
        } header: {
            Text("You")
        } footer: {
            Text("Plans use your birth date for ages. The country you live in is the default for new accounts. "
                + YouSettings.inflationExplanation)
        }
        .disabled(!library.canEdit)
        .onDisappear(perform: saveName)
    }

    // MARK: Bindings that write what you change

    private var nameBinding: Binding<String> {
        Binding(get: { typedName ?? library.settings.person?.name ?? "" }, set: { typedName = $0 })
    }

    private var hasBirthDateBinding: Binding<Bool> {
        Binding(
            get: { library.settings.person?.birthDate != nil || addsBirthDate },
            set: { isOn in
                addsBirthDate = isOn
                if !isOn, library.settings.person?.birthDate != nil {
                    write { YouSettings.setting(birthDate: nil, in: $0) }
                }
            })
    }

    private var birthDateBinding: Binding<Date> {
        Binding(
            get: { (library.settings.person?.birthDate ?? YouSettings.suggestedBirthDate()).dateValue },
            set: { date in
                let birth = CalendarDate(date, in: .current)
                guard birth != library.settings.person?.birthDate else { return }
                write { YouSettings.setting(birthDate: birth, in: $0) }
            })
    }

    private var currencyBinding: Binding<CurrencyCode> {
        Binding(
            get: { library.settings.baseCurrency },
            set: { code in
                guard code != library.settings.baseCurrency else { return }
                write { settings in
                    var settings = settings
                    settings.baseCurrency = code
                    return settings
                }
            })
    }

    private var residenceBinding: Binding<CountryCode?> {
        Binding(
            get: { library.settings.taxResidence },
            set: { code in
                guard code != library.settings.taxResidence else { return }
                write { settings in
                    var settings = settings
                    settings.taxResidence = code
                    return settings
                }
            })
    }

    private var inflationBinding: Binding<IndexID?> {
        Binding(
            get: { library.settings.inflationIndex },
            set: { index in
                guard index != library.settings.inflationIndex else { return }
                write { YouSettings.setting(inflationIndex: index, in: $0) }
            })
    }

    /// Writes the typed name, if it was edited and differs from the saved one.
    private func saveName() {
        guard let typedName, library.canEdit, YouSettings.isNameChanged(typedName, in: library.settings) else { return }
        write { YouSettings.setting(name: typedName, in: $0) }
    }

    private func write(_ change: (LibrarySettings) -> LibrarySettings) {
        guard library.canEdit else { return }
        do {
            try library.updateSettings { $0 = change($0) }
            error = nil
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

/// Where prices come from, and fetching at check-in.
struct PricesSection: View {
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences
        Section {
            Toggle("Fetch prices when a check-in opens", isOn: $preferences.fetchPricesOnCheckIn)
            LabeledContent("ETFs, stocks and crypto", value: InstrumentForm.name(of: PriceProvider.yahoo))
            LabeledContent("Gold and silver", value: InstrumentForm.name(of: PriceProvider.goldAPI))
            LabeledContent("Exchange rates", value: "ECB, via Frankfurter")
            LabeledContent("Inflation", value: "Eurostat HICP, BLS (US), ONS (UK)")
        } header: {
            Text("Prices")
        } footer: {
            Text("Each instrument names its own price source; crypto is priced from Yahoo Finance's pairs, "
                + "such as BTC-EUR. Only symbols, dates and what you search for to find a symbol leave this "
                + "device; any price can be typed in by hand. Yahoo Finance has no official interface for apps, "
                + "so its prices may stop working without notice.")
        }
    }
}

/// When a value is old (UI.md, "Settings"): the days after which an
/// account's latest value is listed under *Needs attention*, this device
/// only (`AppPreferences.stalenessThreshold`). A longer one suits typing
/// your balances every few months.
struct CheckInSettingsSection: View {
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences
        Section {
            Picker("A value is old after", selection: $preferences.stalenessThreshold) {
                ForEach(StalenessChoice.options(including: preferences.stalenessThreshold), id: \.self) { days in
                    Text(StalenessChoice.name(days)).tag(days)
                }
            }
        } header: {
            Text("Check-in")
        } footer: {
            Text("An account whose latest value is older is listed under Needs attention. If you type your "
                + "balances every few months, choose a longer time: your answer stands on the latest values.")
        }
    }
}

/// The times after which a value is old, offered in Settings.
enum StalenessChoice {
    /// 45 days (the default), 3 months, 6 months and a year, in days.
    static let days = [45, 92, 183, 366]

    /// The choices, with `current` among them when it's another number.
    static func options(including current: Int) -> [Int] {
        days.contains(current) ? days : (days + [current]).sorted()
    }

    /// "45 days", "3 months", "6 months", "A year".
    static func name(_ days: Int) -> String {
        switch days {
        case 92: "3 months"
        case 183: "6 months"
        case 366: "A year"
        default: days == 1 ? "1 day" : "\(days) days"
        }
    }
}

/// The notes this device shows (UI.md, "Notifications"), on a page of their own.
private struct NotesSection: View {
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        Section {
            NavigationLink {
                NotificationsScreen()
            } label: {
                LabeledContent("Notifications", value: NotificationsScreen.summary(preferences.notes))
            }
        } footer: {
            Text("Only on this device, so you aren't told twice.")
        }
    }
}

#if os(macOS)
/// The Mac's menu bar item (``MenuBarItem``), which is off until it's
/// turned on here.
private struct MenuBarSection: View {
    @Environment(AppPreferences.self) private var preferences

    var body: some View {
        @Bindable var preferences = preferences
        Section {
            Toggle("Show your last Monday in the menu bar", isOn: $preferences.showsMenuBarItem)
        } header: {
            Text("Menu bar")
        } footer: {
            Text("A click on it shows your date and this month’s budget.")
        }
    }
}
#endif

/// Hiding amounts, and the lock.
struct PrivacySection: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLock.self) private var lock

    var body: some View {
        @Bindable var preferences = preferences
        @Bindable var lock = lock
        Section {
            Toggle("Hide amounts", isOn: $preferences.hidesAmounts)
            Toggle("Hide amounts when the app opens", isOn: $preferences.hideAmountsOnLaunch)
            #if os(iOS)
            // The lock covers the app there too.
            Toggle("Cover the app in the app switcher",
                   isOn: lock.asks ? .constant(true) : $preferences.hideInAppSwitcher)
                .disabled(lock.asks)
            #endif
            Toggle(LockMethod.device.title, isOn: $lock.asks)
            if lock.needsPasscode {
                Text(LockMethod.needsPasscode).foregroundStyle(Palette.warning)
            }
        } header: {
            Text("Privacy")
        } footer: {
            Text(Self.footer)
        }
    }

    /// What each toggle does; covering the app is only offered on iPhone and iPad.
    private static var footer: String {
        #if os(iOS)
        return "Hidden amounts show as gray bars; charts keep their shape. Covering the app hides the whole screen "
            + "while the app isn't active, as in the app switcher."
        #else
        return "Hidden amounts show as gray bars; charts keep their shape."
        #endif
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

/// What the library folder is and how its files are organised: the README
/// the app writes into it.
struct LibraryFilesHelp: View {
    var body: some View {
        ScrollView {
            Text(LibraryFolder.readme)
                .font(.app(.callout).monospaced())
                .textSelection(.enabled)
                .padding()
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .navigationTitle("The library's files")
    }
}

#Preview("Settings") {
    NavigationStack {
        SettingsScreen()
    }
    .previewEnvironment()
}
