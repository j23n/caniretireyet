import Importer
import Model
import Testing

/// What the lines you sorted before suggest for one that isn't sorted
/// (IMPORT.md, "Categories").
struct CategoryHistoryTests {
    private static func line(_ id: BankLineID, _ text: String, _ category: CategoryID?,
                             confirmed: Bool = true) -> BankLine {
        BankLine(account: "conto", date: "2026-11-05", id: id, amount: -12, text: text, statementClass: .spending,
                 category: category, confirmed: confirmed ? true : nil)
    }

    private static func suggestion(_ text: String, after lines: [BankLine],
                                   settings: LibrarySettings = LibrarySettings()) -> CategoryHistory.Suggestion? {
        var library = Library(settings: settings)
        lines.forEach { library.upsert($0) }
        return CategoryHistory(library).suggestion(for: Self.line("new", text, nil))
    }

    @Test func theSameShop() {
        let lines = [Self.line("a", "Drogerie Linden 12/10", "drugstore"),
                     Self.line("b", "DROGERIE LINDEN 19/10", "drugstore"),
                     Self.line("c", "Drogerie Linden 26/10", "gifts"), Self.line("d", "Drogerie Müller 1", "gifts")]
        #expect(Self.suggestion("Drogerie Linden 5/11", after: lines)
            == .init(category: "drugstore", name: "Drogerie Linden", sorted: 2, lines: 3))
    }

    /// A card reader's name in front says something once most of its lines
    /// went to one category.
    @Test func theSameFirstWord() {
        let coffee = [Self.line("a", "SUMUP *Rosa 1", "coffee"), Self.line("b", "SUMUP *Emil 2", "coffee")]
        #expect(Self.suggestion("SUMUP *Luca 0911", after: coffee) == nil)
        #expect(Self.suggestion("SUMUP *Luca 0911", after: coffee + [Self.line("c", "Sumup *Anna 3", "coffee")])
            == .init(category: "coffee", name: "SUMUP", sorted: 3, lines: 3))
        #expect(Self.suggestion("SUMUP*Luca", after: coffee + [Self.line("c", "Sumup*Anna", "coffee")])?.name == "SUMUP")
        let mixed = coffee + [Self.line("c", "SUMUP *Anna 3", "market"), Self.line("d", "SUMUP *Otto 4", "gifts")]
        #expect(Self.suggestion("SUMUP *Luca 0911", after: mixed) == nil)
    }

    /// Only what you checked counts, and not a split line or a hidden category.
    @Test func whatSaysNothing() {
        var split = Self.line("a", "Bauhof 1", nil)
        split.split(into: [LinePart(amount: -6, category: "furniture"), LinePart(amount: -6, category: "gifts")])
        #expect(Self.suggestion("Bauhof 2", after: [split]) == nil)
        #expect(Self.suggestion("Bauhof 2", after: [Self.line("a", "Bauhof 1", "furniture", confirmed: false)]) == nil)
        var settings = LibrarySettings()
        settings.categories = [SpendingCategory(id: "furniture", name: "Furniture", hidden: true, parent: "home")]
        #expect(Self.suggestion("Bauhof 2", after: [Self.line("a", "Bauhof 1", "furniture")], settings: settings) == nil)
    }

    /// Without any, the usual names; what you did comes before them.
    @Test func theUsualNames() {
        #expect(Self.suggestion("Lidl 5/11", after: []) == .init(category: "supermarket"))
        #expect(Self.suggestion("Lidl 5/11", after: [Self.line("a", "Lidl 1/11", "household")])?.category == "household")
    }
}
