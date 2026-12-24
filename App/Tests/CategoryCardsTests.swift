@testable import CanIRetireYet
import Importer
import Model
import Testing

/// What the new design's categories page lists.
struct CategoryCardsTests {
    @Test func aCardForEachGroup() throws {
        var settings = LibrarySettings()
        settings.addCategory(name: "Drinks", emoji: "🍷", color: nil, parent: "groceries")
        settings.addCategory(name: "Garden", emoji: nil, color: nil)
        let cards = CategoryCards(settings)
        #expect(cards.cards.count == 10)
        #expect(cards.cards.last?.group.name == "Garden")
        #expect(cards.cards.last?.categories.isEmpty == true)
        let groceries = try #require(cards.cards.first { $0.id == "groceries" })
        #expect(groceries.categories.last?.name == "Drinks")
        #expect(cards.hidden.isEmpty)
        #expect(cards.summary == "\(cards.cards.reduce(0) { $0 + $1.categories.count }) categories in 10 groups")
    }

    @Test func hiddenOnesAreListedApart() {
        var settings = LibrarySettings()
        for id: CategoryID in ["travel", "flights", "bakery"] {
            var category = settings.category(id)
            category.hidden = true
            settings.updateCategory(category)
        }
        let cards = CategoryCards(settings)
        #expect(!cards.cards.contains { $0.id == "travel" })
        // Flights is hidden with its group.
        #expect(cards.hidden.map(\.id) == ["bakery", "travel"])
    }

    @Test func aRuleInWords() throws {
        var library = Library()
        library.accounts["pot"] = Account(id: "pot", name: "Tax pot", kind: .savings, currency: .eur, opened: "2026-01-01")
        library.importProfiles["bank"] = ImportProfile(
            id: "bank", name: "Bank", layout: .statement, constants: ImportConstants(account: "bank"),
            rules: [StatementRule(match: "Bakery Linden", statementClass: .spending, category: "bakery"),
                    StatementRule(match: "Pot", statementClass: .transfer, account: "pot"),
                    StatementRule(match: "Salary", statementClass: .income)])
        let words = RuleWords(settings: library.settings, accounts: library.accounts)
        let rules = library.rememberedRules
        #expect(rules.map(words.what) == ["Bakery", "Moved, Tax pot", "Income"])
        #expect(rules.map { words.group($0)?.id } == ["groceries", nil, nil])
        #expect(rules.map(words.emoji) == ["🥖", "🔁", "💰"])
    }
}
