import Glance
import Importer
import Model
import SwiftUI

/// Settings: today's, or the new design's once it's on. The `NavigationStack`
/// it's in takes `.designTint()`.
struct SettingsRoot: View {
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppLock.self) private var lock

    var body: some View {
        Group {
            // The Mac's window of its own waits for the lock too.
            if lock.isClosed {
                LockedView(lock: lock)
            } else if preferences.usesNewDesign {
                SettingsHomeScreen()
            } else {
                SettingsScreen()
            }
        }
    }
}

extension View {
    /// The tint of the design that shows, for what's outside `CalmRoot`: a
    /// sheet, or the Mac's Settings window. Set it on the `NavigationStack`,
    /// because the pages it pushes take their tint from there and not from
    /// its first page.
    func designTint() -> some View { modifier(DesignTint()) }
}

private struct DesignTint: ViewModifier {
    @Environment(AppPreferences.self) private var preferences

    func body(content: Content) -> some View {
        content.tint(preferences.usesNewDesign ? Calm.link : Palette.accent)
    }
}

/// The new design's Settings (UI.md, "The Settings page"): what's switched
/// most, then a row for each thing with what it's set to. The rows open
/// pages of their own; the ones that belong to Budget or Plan go there.
/// Present it inside a `NavigationStack`.
struct SettingsHomeScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(EncryptedSyncStore.self) private var encryptedSync
    @Environment(PlusStore.self) private var plus
    @Environment(AppPreferences.self) private var preferences
    @Environment(NoteStore.self) private var notes
    @Environment(AppLock.self) private var lock
    @Environment(AppNavigation.self) private var navigation
    @Environment(AppSession.self) private var session: AppSession?
    @Environment(\.locale) private var locale
    @State private var csvExport: LibraryCSVExport?
    /// Whether the note couldn't be turned on, because the system doesn't allow it.
    @State private var notAllowed = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                switches.calmCard()
                VStack(spacing: Metrics.xs) { yours }.calmCard()
                VStack(spacing: Metrics.xs) { rest }.calmCard()
                VStack(spacing: Metrics.xs) { app }.calmCard()
            }
            .padding(Metrics.l)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Settings")
        .sheet(item: $csvExport) { LibraryCSVExportSheet(export: $0) }
        .task { await session?.profiles?.checkAvailability() }
    }

    // MARK: Switches

    private var switches: some View {
        @Bindable var preferences = preferences
        @Bindable var lock = lock
        return VStack(alignment: .leading, spacing: Metrics.m) {
            SettingsSwitch(title: "Hide amounts", detail: "The day you can stop stays visible",
                           isOn: $preferences.hidesAmounts)
            SettingsSwitch(title: LockMethod.device.title, detail: LockMethod.detail, isOn: $lock.asks)
            if lock.needsPasscode {
                Text(LockMethod.needsPasscode)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            SettingsSwitch(title: "Remind me when a month ends", detail: SettingsWords.reminder(preferences.notes),
                           isOn: remindsMonthly)
            #if os(macOS)
            SettingsSwitch(title: "Show the day in the menu bar", detail: "With your month, and ways into the app",
                           isOn: $preferences.showsMenuBarItem)
            #endif
            if notAllowed {
                Text("Notifications are off for this app. Turn them on in the system settings to get notes.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var remindsMonthly: Binding<Bool> {
        Binding { preferences.notes.monthly } set: { isOn in
            var settings = preferences.notes
            settings.monthly = isOn
            Task { notAllowed = !(await notes.apply(settings)) }
        }
    }

    // MARK: Rows

    /// What belongs to you: sync, categories, payments, currency, Plus.
    @ViewBuilder
    private var yours: some View {
        row("Sync", "📱", .blue, devices, needsYou: encryptedSync.badge > 0) { SyncPage() }
        row("Categories and rules", "🏷️", .yellow,
            SettingsWords.categories(library.settings, rules: library.library.rememberedRules.count)) {
            CategoriesPage()
        }
        CalmRow("Paid every month", emoji: "🔁", tint: BlockTint(.violet),
                detail: AmountSentence(SettingsWords.regular(budgets.regularPayments.monthly.count))) {
            navigation.closeSettings {
                $0.showBudget()
                $0.budgetPath.append(BudgetPage.regular)
            }
        }
        row("You and your currency", "🌍", .green, SettingsWords.you(library.settings, locale: locale),
            isPersonal: true) {
            SettingsForm("You") { YouSection() }
        }
        row("Plus", "⭐️", .orange, plus.hasPlus ? PlusSection.status(plus.access) : PlusWords.teaser,
            isPersonal: plus.hasPlus) { PlusPage() }
    }

    /// How the app works, and getting your data out.
    @ViewBuilder
    private var rest: some View {
        row("Notes", "🔔", .pink, NotificationsScreen.summary(preferences.notes)) { NotificationsScreen() }
        row("Prices", "📈", .teal, preferences.fetchPricesOnCheckIn ? "Fetched when a month ends" : "Only when you ask") {
            SettingsForm("Prices") {
                PricesSection()
                CheckInSettingsSection()
            }
        }
        row("Privacy", "🙈", nil, preferences.hideAmountsOnLaunch ? "Amounts are hidden when the app opens"
            : "What shows when the app opens") {
            SettingsForm("Privacy") { PrivacySection() }
        }
        if !library.hasNoAccounts {
            CalmRow("Export as spreadsheets", emoji: "📊", detail: AmountSentence("Everything, in files you can read")) {
                csvExport = LibraryCSVExport(library: library.library, asOf: library.asOfDate)
            }
        }
        if library.mainPlan != nil {
            CalmRow("Show the working", emoji: "🧮", detail: AmountSentence("Every number behind your date")) {
                navigation.closeSettings { $0.showPlan(at: PlanRoute(exportsCalculations: true)) }
            }
        }
        row("Go back to an earlier day", "🕰️", nil, "Copies of your library") { EarlierDaysPage() }
        row("Files & backups", "🗂️", nil, "Where your library is, and files with problems") { BackupsScreen() }
    }

    @ViewBuilder
    private var app: some View {
        row("The new design", "🎨", nil, "On. The old one is still here") {
            SettingsForm("New design") { NewDesignSection() }
        }
        row("About", "ℹ️", nil, "The version, licenses and your files") {
            SettingsForm("About") {
                Section { NavigationLink("About the library's files") { LibraryFilesHelp() } }
                #if FEEDBACK
                FeedbackSection()
                #endif
                TestProfilesSettings()
                AboutSection()
            }
        }
    }

    private var devices: String {
        if encryptedSync.badge > 0 { return "Something needs you" }
        if encryptedSync.model.isOn { return "On. Only your devices can read it" }
        return library.location?.kind == .iCloud ? "Off. Your library is in iCloud Drive" : "Off. Your library is only on this device"
    }

    /// A row that pushes `page`. `isPersonal` when its detail is the
    /// person's own, `needsYou` when something on it waits for an answer.
    private func row(_ title: String, _ emoji: String, _ color: CategoryColor?, _ detail: String,
                     isPersonal: Bool = false, needsYou: Bool = false, @ViewBuilder page: @escaping () -> some View) -> some View {
        NavigationLink {
            page().toggleStyle(.calmFormSwitch)
        } label: {
            CalmRowLabel(title: title, emoji: emoji, tint: color.map { BlockTint($0) } ?? .neutral,
                         detail: AmountSentence(detail))
                .overlay(alignment: .topLeading) {
                    if needsYou {
                        Circle()
                            .fill(Calm.over)
                            .frame(width: 10, height: 10)
                            .accessibilityHidden(true)
                    }
                }
        }
        .buttonStyle(.plain)
        .privacySensitiveInFeedback(isPersonal)
    }
}

/// A switch with what it does under it.
private struct SettingsSwitch: View {
    let title: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: detail)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .toggleStyle(.calmSwitch)
    }
}

/// A page with some of today's settings.
private struct SettingsForm<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .navigationTitle(title)
    }
}

#Preview("Settings, in the new design") {
    NavigationStack { SettingsHomeScreen() }.previewEnvironment()
}
