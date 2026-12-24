@testable import CanIRetireYet
import Foundation
import Glance
import Model
import Storage
import Testing

/// What the new design's settings and its Plus page say.
struct SettingsWordsTests {
    @Test func whenTheReminderComes() {
        func words(_ day: Int) -> String { SettingsWords.reminder(NoteSettings(monthly: true, day: day)) }
        #expect(words(NoteSettings.lastDay) == "On its last day")
        #expect(words(-1) == "1 day before it ends")
        #expect(words(-3) == "3 days before it ends")
        #expect(words(5) == "On day 5 of the next one")
    }

    @Test func categoriesAndPayments() {
        let settings = LibrarySettings()
        #expect(SettingsWords.categories(settings, rules: 0) == CategoryCards(settings).summary)
        #expect(SettingsWords.categories(settings, rules: 1).hasSuffix(" in 9 groups, 1 rule"))
        #expect(SettingsWords.regular(0) == "None found yet")
        #expect(SettingsWords.regular(8) == "8 regular payments")
    }

    @Test func youAndYourCurrency() {
        let english = Locale(identifier: "en_US")
        var settings = LibrarySettings()
        settings.baseCurrency = .eur
        #expect(SettingsWords.you(settings, locale: english) == "Euro")
        settings.taxResidence = "IT"
        #expect(SettingsWords.you(settings, locale: english) == "Euro, living in Italy")
    }

    @Test func whatACopyWasFor() {
        #expect(SettingsWords.copy("import") == "Before files were brought in")
        #expect(SettingsWords.copy("v3") == "Before the files were brought up to date")
        #expect(SettingsWords.copy("something-new") == "Before a change (something new)")
        let labels = [Backup.importLabel, Backup.undoImportLabel, Backup.fillHistoryLabel, Backup.restoreLabel,
                      LibraryStore.typedValueBackupLabel, LibraryStore.deleteAccountBackupLabel,
                      LibraryStore.startingEstimatesBackupLabel, LibraryStore.replaceEstimatesBackupLabel,
                      LibraryStore.adoptEstimatesBackupLabel, LibraryStore.deleteBaselineBackupLabel,
                      "instruments", "prices", "settings", "conflict", "unreadable", "before-sync",
                      "from-icloud-drive", "before-original"]
        #expect(labels.allSatisfy { !SettingsWords.copy($0).hasPrefix("Before a change") })
        #expect(Set(labels.map(SettingsWords.copy)).count == labels.count)
    }

    @Test func whatIsFreeFollowsTheOneListOfIt() {
        #expect(PlusWords.withPlus([])
            == "What-ifs, plans side by side, picking your own date and every number behind your date.")
        #expect(PlusWords.free([]) == "The day you can stop, your budget, every account, bank files, cash and widgets.")
        #expect(PlusWords.free([.pickDay]).hasSuffix("widgets and picking your own date."))
        #expect(!PlusWords.withPlus([.pickDay]).contains("your own date"))
    }
}
