import Foundation
@testable import Model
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

    @Test func theAppHasNineGroupsWithTwoToFiveCategoriesEach() {
        let settings = LibrarySettings()
        #expect(settings.allGroups.map(\.id) == [
            "home", "groceries", "eating-out", "transport", "travel", "shopping", "bills", "health", "children",
        ])
        for group in settings.allGroups {
            let categories = settings.categories(in: group.id)
            #expect((2...5).contains(categories.count), "\(group.id)")
            #expect(categories.allSatisfy { $0.color == group.color && settings.group(of: $0.id) == group.id })
        }
        #expect(Set(SpendingCategory.builtIn.map(\.id)).count == SpendingCategory.builtIn.count)
        #expect(settings.group(of: "bakery") == "groceries")
        #expect(settings.group(of: "groceries") == "groceries")
        #expect(settings.group(of: "pet-food") == "pet-food")
    }

    /// There's one level: a parent that isn't a group doesn't count.
    @Test func aBrokenParentMakesACategoryAGroup() {
        let settings = LibrarySettings(categories: [
            SpendingCategory(id: "dog", name: "Dog"),
            SpendingCategory(id: "vet", name: "Vet", parent: "dog"),
            SpendingCategory(id: "deep", name: "Deep", parent: "vet"),
            SpendingCategory(id: "self", name: "Self", parent: "self"),
            SpendingCategory(id: "lost", name: "Lost", parent: "nowhere"),
            SpendingCategory(id: "a", name: "A", parent: "b"),
            SpendingCategory(id: "b", name: "B", parent: "a"),
        ])
        #expect(settings.group(of: "vet") == "dog")
        for id: CategoryID in ["deep", "self", "lost", "a", "b"] {
            #expect(settings.group(of: id) == id)
        }
        #expect(settings.categories(in: "dog").map(\.id) == ["vet"])
    }

    /// A category of your own from before the app had one with its ID stays
    /// a group of yours.
    @Test func yourOwnCategoryWithAnAppsIDStaysAGroup() {
        let settings = LibrarySettings(categories: [SpendingCategory(id: "childcare", name: "Kita")])
        #expect(settings.group(of: "childcare") == "childcare")
        #expect(settings.allGroups.contains { $0.name == "Kita" })
        #expect(!settings.categories(in: "children").contains { $0.id == "childcare" })
    }

    @Test func hidingAGroupHidesItsCategories() {
        let settings = LibrarySettings(categories: [SpendingCategory(id: "groceries", name: "Groceries", hidden: true)])
        #expect(settings.isHidden("bakery"))
        #expect(!settings.visibleCategories.contains { $0.id == "bakery" })
        #expect(!settings.visibleGroups.contains { $0.id == "groceries" })
        #expect(!settings.isHidden("rent"))
        #expect(!settings.isHidden("pet-food"))
    }

    @Test func theParentIsKeptInTheFile() throws {
        let vet = SpendingCategory(id: "vet", name: "Vet", parent: "dog")
        #expect(try JSONDecoder().decode(SpendingCategory.self, from: JSONEncoder().encode(vet)) == vet)
        #expect(SpendingCategory.knownKeys.contains("parent"))
    }

    /// The colors picked before the app had magenta.
    @Test func aNewColorDoesntChangeThePickedOnes() {
        #expect(CategoryColor.pickedFromID.count == 8)
        #expect(!CategoryColor.pickedFromID.contains(.magenta))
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
        let drinks = settings.addCategory(name: "Drinks", emoji: "🍷", color: nil, parent: "groceries")
        #expect(settings.group(of: drinks) == "groceries")
        #expect(settings.categories(in: "groceries").last?.name == "Drinks")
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
