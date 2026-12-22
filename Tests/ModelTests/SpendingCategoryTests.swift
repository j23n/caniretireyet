import Foundation
import Model
import Testing

@Suite struct SpendingCategoryTests {
    @Test func theAppsOwnComeFirstThenTheLibrarys() {
        let settings = LibrarySettings(categories: [
            SpendingCategory(id: "dog", name: "Dog", emoji: "🐶"),
            SpendingCategory(id: "travel", name: "Trips", emoji: "🧳", hidden: true),
        ])
        let ids = settings.allCategories.map(\.id)
        #expect(ids == SpendingCategory.builtIn.map(\.id) + ["dog"])
        #expect(settings.category("travel").name == "Trips")
        #expect(settings.category("travel").isHidden)
        #expect(!settings.visibleCategories.contains { $0.id == "travel" })
        #expect(settings.visibleCategories.last?.id == "dog")
    }

    @Test func aCategoryTheLibraryDoesntListIsNamedAfterItsID() {
        let settings = LibrarySettings()
        let category = settings.category("pet-food")
        #expect(category.name == "Pet food")
        #expect(category.effectiveEmoji == "🏷️")
        #expect(category.effectiveColor == .grey)
    }

    @Test func addingOneMakesAnIDFromItsName() {
        var settings = LibrarySettings()
        let first = settings.addCategory(name: " Kids ", emoji: "👧", color: nil)
        let second = settings.addCategory(name: "Kids", emoji: "", color: .pink)
        #expect(first == "kids")
        #expect(second == "kids-2")
        #expect(settings.categories?.map(\.name) == ["Kids", "Kids"])
        #expect(settings.categories?.last?.emoji == nil)
        // A category's own name can't take one of the app's IDs.
        #expect(settings.addCategory(name: "Home", emoji: nil, color: nil) == "home-2")
    }

    @Test func changingOneOfTheAppsKeepsItInTheLibrary() {
        var settings = LibrarySettings()
        var groceries = settings.category("groceries")
        groceries.name = "Food"
        settings.updateCategory(groceries)
        #expect(settings.categories == [groceries])
        #expect(settings.allCategories.map(\.id) == SpendingCategory.builtIn.map(\.id))
        #expect(settings.category("groceries").name == "Food")
    }

    @Test func aColorIsPickedFromTheIDWhenThereIsNone() {
        let one = SpendingCategory(id: "garden", name: "Garden")
        let again = SpendingCategory(id: "garden", name: "Plants")
        #expect(one.effectiveColor == again.effectiveColor)
        #expect(one.effectiveColor != .grey)
        let unknown = SpendingCategory(id: "garden", name: "Garden", color: "mauve")
        #expect(unknown.effectiveColor == one.effectiveColor)
    }

    @Test func emptyCategoriesAreLeftOutOfTheFile() throws {
        let settings = LibrarySettings(categories: [])
        let json = try #require(String(data: JSONEncoder().encode(settings), encoding: .utf8))
        #expect(!json.contains("categories"))
    }

    @Test func aLineCountsItsCategoryOnlyAsSpending() {
        var line = BankLine(account: "conto", date: "2026-03-05", id: "a", amount: -50, statementClass: .spending,
                            category: "groceries")
        #expect(line.spendingCategory == "groceries")
        line.statementClass = .transfer
        #expect(line.spendingCategory == nil)
        line.statementClass = .spending
        line.removed = true
        #expect(line.spendingCategory == nil)
    }
}
