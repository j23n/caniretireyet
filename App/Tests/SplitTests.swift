import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Splitting a transaction over two categories (UI.md, "Splitting a
/// transaction"): the draft, the slider, and what's saved. A made-up
/// November.
struct SplitTests {
    private static func line(_ id: BankLineID, _ amount: Decimal, _ text: String, _ category: CategoryID?,
                             confirmed: Bool? = nil) -> BankLine {
        BankLine(account: "conto", date: "2026-11-12", id: id, amount: amount, text: text, statementClass: .spending,
                 category: category, confirmed: confirmed)
    }

    private static let library: Library = {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
        ])
        library.save([line("drugstore", -23, "Drogerie Linden 1", "shopping"),
                      line("again", -9, "Drogerie Linden 2", nil), line("doctor", -80, "Dr Rossi", "doctors"),
                      line("what", -15, "Unknown", nil)])
        return library
    }()

    private static func draft(_ id: BankLineID, in library: Library = library) throws -> SplitDraft {
        let line = try #require(library.lines(for: "conto").first { $0.id == id })
        return SplitDraft(line, month: Valuator(library: library).budgetMonth("2026-11", in: library),
                          settings: library.settings)
    }

    @Test func itStartsAsHalves() throws {
        let draft = try Self.draft("drugstore")
        #expect(draft.first == "shopping" && draft.second == "health")
        #expect(draft.amount == 12 && draft.rest == 11)
        #expect(draft.parts?.map(\.amount) == [-12, -11])
        // One that isn't sorted starts with what the month spent the most on.
        let unknown = try Self.draft("what")
        #expect(unknown.first == "health" && unknown.second == "shopping")
    }

    @Test func whatKeepsItWhole() throws {
        var draft = try Self.draft("drugstore")
        draft.second = "shopping"
        #expect(draft.parts == nil && draft.problem != nil)
        draft.second = "health"
        draft.amount = 23
        #expect(draft.parts == nil && draft.problem != nil)
        draft.amount = nil
        #expect(draft.parts == nil && draft.problem == nil && draft.share == 0.5)
        draft.amount = 1
        #expect(draft.parts != nil && draft.problem == nil && draft.share == 0.3)
    }

    /// Money back is split into parts above zero.
    @Test func moneyBack() {
        let back = Self.line("back", 40, "Drogerie Linden", "shopping")
        var library = Self.library
        library.upsert(back)
        let draft = SplitDraft(back, month: Valuator(library: library).budgetMonth("2026-11", in: library),
                               settings: library.settings)
        #expect(draft.parts?.map(\.amount) == [20, 20])
    }

    @Test func theSliderGoesToRoundAmounts() {
        let small = SplitDial(total: Decimal(string: "-7.35")!), usual = SplitDial(total: -23)
        #expect(small.amount(at: 3.52) == Decimal(string: "3.5"))
        #expect(usual.amount(at: 14.8) == 15 && usual.range == 0...23)
        #expect(SplitDial(total: -2_500).amount(at: 1_234) == 1_230)
        #expect(usual.position(of: 40) == 23 && usual.position(of: nil) == 0)
    }

    @Test func splittingItAndPuttingItBack() throws {
        var library = Self.library
        let line = try #require(library.lines(for: "conto").first { $0.id == "drugstore" })
        var edit = MonthLineEdit(line)
        edit.parts = [LinePart(amount: -8, category: "drugstore"), LinePart(amount: -15, category: "shopping")]
        // What was split says nothing about the shop's others.
        edit.isForAll = true
        edit.apply(to: line, after: "2026-10-31", through: "2026-11-30", library: &library)
        let split = try #require(library.line(line.key))
        #expect(split.category == "shopping" && split.countedParts.count == 2 && split.isConfirmed)
        #expect(library.lines(for: "conto").first { $0.id == "again" }?.category == nil)

        let month = Valuator(library: library).budgetMonth("2026-11", in: library)
        #expect(month.spending.amount(of: "health") == 88)
        let words = TransactionWords(settings: library.settings, accounts: library.accounts)
        let listed = try #require(month.lines(.all).first { $0.line.id == "drugstore" })
        #expect(words.detail(listed) == "Shopping and Drugstore")
        let part = try #require(month.lines(.category("health")).first { $0.line.id == "drugstore" })
        #expect(words.detail(part) == "Drugstore, part of it" && part.amount == -8)
        #expect(words.found("health", in: month.lines(.all)).map(\.line.id).contains("drugstore"))

        // Opened again, it has both parts; choosing one category puts all of it there.
        var again = MonthLineEdit(split)
        #expect(again.parts.count == 2)
        again.category = "health"
        #expect(again.parts.isEmpty)
        again.apply(to: split, after: "2026-10-31", through: "2026-11-30", library: &library)
        #expect(library.line(line.key)?.parts == nil && library.line(line.key)?.category == "health")
    }
}
