import Foundation
import Model
import Testing
@testable import CanIRetireYet

/// Settings' rows: every page has one, and what they say (UI.md, "Settings").
@MainActor
struct SettingsPageTests {
    @Test func everyPageButGeneralHasOneRow() {
        let rows = SettingsPage.groups.flatMap(\.self)
        #expect(Set(rows).count == rows.count)
        #expect(Set(rows) == Set(SettingsPage.allCases).subtracting([.general]))
    }

    @Test func youAreNamedOnceTheBirthDateIsThere() {
        var settings = LibrarySettings()
        settings.baseCurrency = .eur
        settings.person = Person(name: "Alex Example")
        let locale = Locale(identifier: "en_US")
        #expect(SettingsWords.you(settings, locale: locale) == "Your birth date is missing")
        settings.person?.birthDate = "1988-04-12"
        #expect(SettingsWords.you(settings, locale: locale) == "Alex Example · EUR")
        settings.taxResidence = "IT"
        #expect(SettingsWords.you(settings, locale: locale) == "Alex Example · Italy · EUR")
    }

    @Test func checkInsSayPricesAndWhenAValueIsOld() {
        #expect(SettingsWords.checkIns(fetchesPrices: true, staleAfter: 45) == "Prices fetched, old after 45 days")
        #expect(SettingsWords.checkIns(fetchesPrices: false, staleAfter: 366) == "Prices typed in, old after a year")
    }

    @Test func plusSaysWhatItAddsOrUntilWhen() {
        #expect(SettingsWords.plus(.free) == "More plans, and changes to try")
        #expect(SettingsWords.plus(.lifetime) == "Lifetime")
    }
}
