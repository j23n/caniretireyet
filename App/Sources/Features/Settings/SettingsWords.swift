import Foundation
import Glance
import Model

/// What the new design's settings say under each row
/// (``SettingsHomeScreen``). Free of SwiftUI so it can be tested on Linux.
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
        case "import": "Before files were brought in"
        case "undo-import": "Before files were taken out again"
        case "fill-history": "Before past values were filled in"
        case "typed-value": "Before a value was typed"
        case "delete-account": "Before an account was deleted"
        case "restore": "Before going back to another copy"
        case "conflict": "Before two devices’ changes were put together"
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
