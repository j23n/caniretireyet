import Foundation
@testable import Importer
import Model
import Testing
import TestSupport

/// A statement's spending lines get a category (IMPORT.md, "Categories"):
/// the library's line's once it's confirmed, else the profile's rule's,
/// else the one the usual names of shops suggest. The made-up January of
/// ``StatementLinesTests``: rent, a payment at Esselunga listed twice, and pay.
struct StatementCategoryTests {
    static func categories(_ preview: ImportPreview) -> [CategoryID?] {
        preview.lines.map(\.category)
    }

    @Test func theUsualNamesOfShopsSuggestACategory() throws {
        let preview = try StatementLinesTests.preview(against: StatementLinesTests.library())
        #expect(Self.categories(preview) == ["rent", "supermarket", "supermarket", nil])
        #expect(preview.lines.map(\.isConfirmed) == [false, false, false, true])
    }

    @Test func aRulesCategoryComesBeforeTheUsualNames() throws {
        var session = try ImportSession(data: Data(StatementLinesTests.statement.utf8))
        session.proposeMapping(layout: .statement)
        session.profile.constants.account = "conto"
        session.profile.rules = [StatementRule(match: "Esselunga", statementClass: .spending, category: "eating-out")]
        let preview = session.preview(against: StatementLinesTests.library(), today: StatementLinesTests.today)
        #expect(Self.categories(preview).prefix(3) == ["rent", "eating-out", "eating-out"])
    }

    @Test func aConfirmedLineKeepsItsCategoryWhenTheFileIsImportedAgain() throws {
        var library = try StatementLinesTests.preview(against: StatementLinesTests.library())
            .apply(to: StatementLinesTests.library()).library
        var twice = try #require(library.line(StatementLinesTests.twice))
        twice.category = "shopping"
        twice.confirmed = true
        library.upsert(twice)
        let again = try StatementLinesTests.preview(against: library)
        #expect(again.lines.first { $0.key == StatementLinesTests.twice }?.category == "shopping")
        #expect(again.apply(to: library).linesWritten == 0)
    }

    @Test func aSplitLineStaysSplitWhenTheFileIsImportedAgain() throws {
        var library = try StatementLinesTests.preview(against: StatementLinesTests.library())
            .apply(to: StatementLinesTests.library()).library
        var line = try #require(library.line(StatementLinesTests.twice))
        line.split(into: [LinePart(amount: line.amount / 4, category: "health"),
                          LinePart(amount: line.amount * 3 / 4, category: "shopping")])
        line.confirmed = true
        library.upsert(line)
        let again = try StatementLinesTests.preview(against: library).apply(to: library)
        #expect(again.linesWritten == 0)
        #expect(again.library.line(line.key)?.countedParts.count == 2)
    }

    @Test func aHiddenCategoryIsntSuggested() throws {
        var library = StatementLinesTests.library()
        library.settings.categories = [SpendingCategory(id: "home", name: "Home", hidden: true)]
        let preview = try StatementLinesTests.preview(against: library)
        #expect(Self.categories(preview) == [nil, "supermarket", "supermarket", nil])
    }

    /// Hiding a category stops a rule that was remembered with it too.
    @Test func aRulesHiddenCategoryIsntSuggested() throws {
        var library = StatementLinesTests.library()
        library.settings.categories = [SpendingCategory(id: "travel", name: "Travel", hidden: true)]
        var session = try ImportSession(data: Data(StatementLinesTests.statement.utf8))
        session.proposeMapping(layout: .statement)
        session.profile.constants.account = "conto"
        session.profile.rules = [StatementRule(match: "Esselunga", statementClass: .spending, category: "travel")]
        #expect(Self.categories(session.preview(against: library)) == ["rent", "supermarket", "supermarket", nil])
    }

    /// A longer phrase wins over a word in it, then the first in the text.
    @Test func theMostTellingWordsWin() {
        let settings = LibrarySettings()
        #expect(CategoryWords.suggestion(for: "CANONE LOCAZIONE GENNAIO", settings: settings) == "rent")
        #expect(CategoryWords.suggestion(for: "ESSO STAZIONE BAR", settings: settings) == "fuel")
    }

    /// A hidden category gives way to its group, a hidden group to nothing.
    @Test func aHiddenCategorysGroupIsSuggested() {
        var settings = LibrarySettings(categories: [
            SpendingCategory(id: "fuel", name: "Fuel", hidden: true, parent: "transport"),
        ])
        #expect(CategoryWords.suggestion(for: "ESSO STAZIONE", settings: settings) == "transport")
        settings.updateCategory(SpendingCategory(id: "transport", name: "Transport", hidden: true))
        #expect(CategoryWords.suggestion(for: "ESSO STAZIONE", settings: settings) == nil)
    }

    /// Every category with words is one of the app's, in the group they name.
    @Test func everyWordBelongsToTheAppsCategories() {
        let groups = LibrarySettings().categoryGroups
        for entry in CategoryWords.words {
            #expect(groups[entry.category] == entry.group, "\(entry.category)")
        }
    }

    @Test func onlySpendingHasACategory() {
        let words = TextTools.words("Rimborso Esselunga")
        #expect(CategoryWords.suggestion(for: words, available: ["groceries"]) == "groceries")
        #expect(CategoryWords.suggestion(for: words, available: []) == nil)
        let line = StatementLine(row: 1, date: "2026-01-05", amount: 50, text: "Esselunga", sender: "Esselunga",
                                 statementClass: .income, source: .chosen, category: "groceries")
        #expect(line.bankLine(account: "conto").category == nil)
    }

    @Test func rememberingASpendingLineKeepsItsCategory() throws {
        var library = StatementLinesTests.library()
        let profile = ImportProfile(id: "bank", name: "Bank", layout: .statement,
                                    constants: ImportConstants(account: "conto"))
        library.importProfiles[profile.id] = profile
        let spending = library.rememberStatementRule(.spending, category: "groceries", for: "Esselunga",
                                                     account: "conto")
        let moved = library.rememberStatementRule(.transfer, other: "risparmio", category: "groceries",
                                                  for: "Giroconto", account: "conto")
        #expect(spending && moved)
        let rules = try #require(library.importProfiles["bank"]?.rules)
        #expect(rules.map(\.category) == ["groceries", nil])
    }
}
