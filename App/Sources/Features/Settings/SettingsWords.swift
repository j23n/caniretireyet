import Foundation
import Glance
import Model
import Storage

/// What the new design's settings say under each row
/// (``SettingsHomeScreen``).
enum SettingsWords {
    /// When the monthly note comes: "On its last day", "3 days before it
    /// ends", "On day 5 of the next one".
    static func reminder(_ notes: NoteSettings) -> String {
        let day = notes.effectiveDay
        if day == NoteSettings.lastDay { return "On its last day" }
        return day < 0 ? "\(Wording.count(-day, "day")) before it ends" : "On day \(day) of the next one"
    }

    /// "34 categories in 9 groups, 3 rules".
    static func categories(_ settings: LibrarySettings, rules: Int) -> String {
        let summary = CategoryCards(settings).summary
        return rules == 0 ? summary : "\(summary), \(Wording.count(rules, "rule"))"
    }

    /// "8 regular payments".
    static func regular(_ count: Int) -> String {
        count == 0 ? "None found yet" : Wording.count(count, "regular payment")
    }

    /// What a copy was made for, from a backup's `label`: "Before files were
    /// brought in".
    static func copy(_ label: String) -> String {
        switch label {
        case Backup.importLabel: "Before files were brought in"
        case Backup.undoImportLabel: "Before files were taken out again"
        case Backup.fillHistoryLabel: "Before past values were filled in"
        case Backup.restoreLabel: "Before going back to another copy"
        case LibraryStore.typedValueBackupLabel: "Before a value was typed"
        case LibraryStore.deleteAccountBackupLabel: "Before an account was deleted"
        case LibraryStore.startingEstimatesBackupLabel: "Before the first estimates were added"
        case LibraryStore.replaceEstimatesBackupLabel: "Before accounts replaced the first estimates"
        case LibraryStore.adoptEstimatesBackupLabel: "Before the first estimates became accounts"
        case LibraryStore.deleteBaselineBackupLabel: "Before a kept plan was deleted"
        // The `retire` command's.
        case "instruments": "Before funds and shares were changed"
        case "prices": "Before prices were changed"
        case "settings": "Before settings were changed"
        case "conflict": "Before two devices’ changes were put together"
        case "unreadable": "Before files that couldn’t be read were replaced"
        case "before-sync": "Before sync replaced this device’s library"
        case "from-icloud-drive": "The library as it was in iCloud Drive"
        case "before-original": "Before going back to the files in iCloud Drive"
        case _ where label.wholeMatch(of: #/v\d+/#) != nil: "Before the files were brought up to date"
        default: "Before a change (\(label.replacing("-", with: " ")))"
        }
    }

    /// "Euro, living in Italy".
    static func you(_ settings: LibrarySettings, locale: Locale = .current) -> String {
        let code = settings.baseCurrency.rawValue
        let currency = locale.localizedString(forCurrencyCode: code) ?? code
        guard let country = settings.taxResidence else { return currency }
        return "\(currency), living in \(locale.localizedString(forRegionCode: country.rawValue) ?? country.rawValue)"
    }
}
