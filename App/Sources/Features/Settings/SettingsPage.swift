import Glance
import Model
import SwiftUI

/// A page of Settings (UI.md, "Settings"). Each has a row, with what's set
/// there now under its name (``SettingsWords``).
enum SettingsPage: String, Hashable, Sendable, CaseIterable, Identifiable {
    /// The switches (``SettingsSwitches``). The iPhone has them above the
    /// other pages' rows, so it isn't a page there.
    case general
    case you, sync, categories, checkIns, notifications
    case plus, files, about

    var id: Self { self }

    /// The rows after ``general``, card by card: what you set up, then the
    /// app and its files.
    static let groups: [[SettingsPage]] = [
        [.you, .sync, .categories, .checkIns, .notifications],
        [.plus, .files, .about],
    ]

    var title: String {
        switch self {
        case .general: "General"
        case .you: "You"
        case .sync: "Sync"
        case .categories: "Categories"
        case .checkIns: "Check-ins & prices"
        case .notifications: "Notifications"
        case .plus: "Plus"
        case .files: "Files & backups"
        case .about: "About"
        }
    }

    var emoji: String {
        switch self {
        case .general: "⚙️"
        case .you: "🙂"
        case .sync: "📱"
        case .categories: "🏷️"
        case .checkIns: "📈"
        case .notifications: "🔔"
        case .plus: "⭐️"
        case .files: "🗂️"
        case .about: "🌅"
        }
    }

    var tint: CategoryTint {
        switch self {
        case .general, .about: .neutral
        case .you: CategoryTint(.orange)
        case .sync: CategoryTint(.teal)
        case .categories: CategoryTint(.yellow)
        case .checkIns: CategoryTint(.green)
        case .notifications: CategoryTint(.violet)
        case .plus: CategoryTint(.pink)
        case .files: CategoryTint(.blue)
        }
    }
}

/// What a page's row says under its name.
@MainActor
enum SettingsWords {
    #if os(macOS)
    static let general = "Hidden amounts, the lock and the menu bar"
    #else
    static let general = "Hidden amounts and the lock"
    #endif
    static let files = "Export, or go back to an earlier day"

    /// "Alex Example · Italy · EUR", or that the birth date is missing, which
    /// a plan can't do without.
    static func you(_ settings: LibrarySettings, locale: Locale = .current) -> String {
        guard settings.person?.birthDate != nil else { return "Your birth date is missing" }
        let parts = [settings.person?.name, settings.taxResidence.map { CountryChoices.name(of: $0, locale: locale) },
                     settings.baseCurrency.rawValue]
        return parts.compactMap(\.self).joined(separator: " · ")
    }

    /// How sync is doing (``SyncLine``), or where the library is without it.
    static func sync(_ line: SyncLine, isOn: Bool, isInICloudDrive: Bool) -> String {
        if isOn || line.needsYou { return line.words }
        return isInICloudDrive ? "Off. Your files in iCloud Drive aren’t encrypted" : "Off. Only on this device"
    }

    /// "Prices fetched, values old after 45 days".
    static func checkIns(fetchesPrices: Bool, staleAfter days: Int) -> String {
        let age = StalenessChoice.name(days)
        let after = age.prefix(1).lowercased() + age.dropFirst()
        return (fetchesPrices ? "Prices fetched" : "Prices typed in") + ", values old after \(after)"
    }

    /// What Plus adds, without it; else until when it's there.
    static func plus(_ access: PlusAccess, at now: Date = .now) -> String {
        access == .free ? "More plans, and changes to try" : PlusSection.status(access, at: now)
    }
}

/// Gives a row what its page's settings are now.
struct SettingsDetail<Row: View>: View {
    let page: SettingsPage
    @ViewBuilder let row: (AmountSentence) -> Row

    @Environment(LibraryStore.self) private var library
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(AppPreferences.self) private var preferences
    @Environment(PlusStore.self) private var plus
    @Environment(\.locale) private var locale

    var body: some View {
        row(AmountSentence(words))
    }

    private var words: String {
        switch page {
        case .general: SettingsWords.general
        case .you: SettingsWords.you(library.settings, locale: locale)
        case .sync: SettingsWords.sync(SyncLine(sync), isOn: sync.model.isOn,
                                       isInICloudDrive: library.location?.kind == .iCloud)
        case .categories: CategoryCards(library.settings).summary
        case .checkIns: SettingsWords.checkIns(fetchesPrices: preferences.fetchPricesOnCheckIn,
                                               staleAfter: preferences.stalenessThreshold)
        case .notifications: NotificationsScreen.summary(preferences.notes)
        case .plus: SettingsWords.plus(plus.access)
        case .files: SettingsWords.files
        case .about: "Version \(AppVersion.text)"
        }
    }
}
