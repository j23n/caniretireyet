import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Splitting a transaction over several categories (UI.md, "Splitting a
/// transaction"): the draft, and what's saved. A made-up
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

    private static func draft(_ id: BankLineID, for category: CategoryID? = nil, in library: Library = library) throws
        -> SplitDraft {
        let line = try #require(library.lines(for: "conto").first { $0.id == id })
        return SplitDraft(line, category: category,
                          month: Valuator(library: library).spendingMonth("2026-11", in: library),
                          settings: library.settings)
    }

    @Test func itStartsWithAnEmptyPart() throws {
        let draft = try Self.draft("drugstore")
        #expect(draft.typed.map(\.category) == ["shopping"] && draft.restCategory == "health")
        #expect(draft.ways == 2 && draft.rest == 23 && draft.parts == nil && draft.problem == nil)
        // One that isn't sorted starts with what was chosen, or what the month spent the most on.
        let unknown = try Self.draft("what")
        #expect(unknown.typed[0].category == "health" && unknown.restCategory == "shopping")
        #expect(try Self.draft("what", for: "gifts").typed[0].category == "gifts")
    }

    @Test func severalWays() throws {
        var draft = try Self.draft("drugstore")
        draft.typed[0].amount = 8
        #expect(draft.parts == [LinePart(amount: -8, category: "shopping"), LinePart(amount: -15, category: "health")])
        draft.add(Self.library.settings)
        // The next one is for something else, and needs an amount.
        #expect(draft.ways == 3 && Set(draft.typed.map(\.category) + [draft.restCategory]).count == 3)
        #expect(draft.parts == nil && draft.problem == nil)
        draft.typed[1].amount = 5
        #expect(draft.rest == 10 && draft.parts?.map(\.amount) == [-8, -5, -10])
        draft.remove(draft.typed[0].id)
        #expect(draft.ways == 2 && draft.parts?.map(\.amount) == [-5, -18])
        // One always stays.
        draft.remove(draft.typed[0].id)
        #expect(draft.ways == 2)
    }

    @Test func whatKeepsItWhole() throws {
        var draft = try Self.draft("drugstore")
        draft.typed[0].amount = 30
        #expect(draft.rest == -7 && draft.parts == nil && draft.problem == "The parts come to more than the payment.")
        draft.typed[0].amount = 23
        #expect(draft.parts == nil && draft.problem != nil)
        for amount: Decimal in [0, -5] {
            draft.typed[0].amount = amount
            #expect(draft.parts == nil && draft.problem == "Each part needs an amount above zero.")
        }
        draft.typed[0].amount = 1
        #expect(draft.parts != nil && draft.problem == nil)
        draft.restCategory = "shopping"
        #expect(draft.parts == nil && draft.problem != nil)
    }

    /// Money back is split into parts above zero.
    @Test func moneyBack() {
        let back = Self.line("back", 40, "Drogerie Linden", "shopping")
        var library = Self.library
        library.upsert(back)
        var draft = SplitDraft(back, month: Valuator(library: library).spendingMonth("2026-11", in: library),
                               settings: library.settings)
        draft.typed[0].amount = 15
        #expect(draft.parts?.map(\.amount) == [15, 25])
    }

    /// One that's split already starts with its parts.
    @Test func splitAlready() throws {
        var library = Self.library
        var line = try #require(library.lines(for: "conto").first { $0.id == "drugstore" })
        let parts = [LinePart(amount: -10, category: "shopping"), LinePart(amount: -8, category: "drugstore"),
                     LinePart(amount: -5, category: "gifts")]
        line.split(into: parts)
        library.save([line])
        let draft = try Self.draft("drugstore", in: library)
        #expect(draft.ways == 3 && draft.rest == 5 && draft.parts == parts)
    }

    /// A split line that turns out to be money moved: the others follow and
    /// it's remembered, as for any line.
    @Test func aSplitLineThatWasMoved() throws {
        var library = Self.library
        library.importProfiles["bank"] = ImportProfile(id: "bank", name: "Bank", layout: .statement,
                                                       constants: .init(account: "conto"))
        var line = try #require(library.lines(for: "conto").first { $0.id == "drugstore" })
        line.split(into: [LinePart(amount: -15, category: "shopping"), LinePart(amount: -8, category: "drugstore")])
        library.save([line])
        var edit = MonthLineEdit(line)
        #expect(edit.isSplit && !edit.offersSimilar)
        edit.statementClass = .transfer
        #expect(!edit.isSplit && edit.offersSimilar)
        edit.appliesToSimilar = true
        edit.remembers = true
        edit.apply(to: line, after: "2026-10-31", through: "2026-11-30", library: &library)
        let moved = library.lines(for: "conto").filter { $0.statementClass == .transfer }
        #expect(Set(moved.map(\.id)) == ["drugstore", "again"] && moved.allSatisfy { $0.parts == nil })
        #expect(library.importProfiles["bank"]?.rules.map(\.statementClass) == [.transfer])
    }

    @Test func splittingItAndPuttingItBack() throws {
        var library = Self.library
        let line = try #require(library.lines(for: "conto").first { $0.id == "drugstore" })
        var edit = MonthLineEdit(line)
        edit.parts = [LinePart(amount: -8, category: "drugstore"), LinePart(amount: -15, category: "shopping")]
        // What was split says nothing about the shop's others.
        edit.appliesToSimilar = true
        edit.remembers = true
        edit.apply(to: line, after: "2026-10-31", through: "2026-11-30", library: &library)
        let split = try #require(library.line(line.key))
        #expect(split.category == "shopping" && split.countedParts.count == 2 && split.isConfirmed)
        #expect(library.lines(for: "conto").first { $0.id == "again" }?.category == nil)

        let month = Valuator(library: library).spendingMonth("2026-11", in: library)
        #expect(month.spending.amount(of: "health") == 88)
        let words = TransactionWords(settings: library.settings, accounts: library.accounts)
        let listed = try #require(month.lines(.all).first { $0.line.id == "drugstore" })
        #expect(words.detail(listed) == "Shopping and Drugstore")
        let part = try #require(month.lines(.category("health")).first { $0.line.id == "drugstore" })
        #expect(words.detail(part) == "Drugstore, part of it" && part.amount == -8)
        #expect(words.found("health", in: month.lines(.all)).map(\.line.id).contains("drugstore"))
        // Under a list's first transactions.
        let all = month.lines(.all)
        #expect(words.more(all, after: all.count) == nil)
        #expect(words.more(all, after: 1)?.hasPrefix("and \(all.count - 1) more, back to ") == true)

        // Opened again, it has both parts; choosing one category puts all of it there.
        var again = MonthLineEdit(split)
        #expect(again.parts.count == 2)
        again.category = "health"
        #expect(again.parts.isEmpty)
        again.apply(to: split, after: "2026-10-31", through: "2026-11-30", library: &library)
        #expect(library.line(line.key)?.parts == nil && library.line(line.key)?.category == "health")
    }
}
