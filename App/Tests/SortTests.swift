import Foundation
import Importer
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Sorting a month's spending (UI.md, "Sorting"): what's left, the list,
/// a step and taking it back, and the words. A made-up autumn.
struct SortTests {
    private static func line(_ date: CalendarDate, _ id: BankLineID, _ amount: Decimal, _ text: String,
                             _ statementClass: StatementClass = .spending, _ category: CategoryID? = nil) -> BankLine {
        BankLine(account: "conto", date: date, id: id, amount: amount, text: text, statementClass: statementClass,
                 category: category)
    }

    private static let library: Library = {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
        ])
        library.importProfiles["bank"] = ImportProfile(id: "bank", name: "Bank", layout: .statement,
                                                       constants: .init(account: "conto"))
        library.save([
            line("2026-10-05", "october", -8, "Emil Kiosk 5/10"),
            line("2026-11-03", "luca", -34, "Luca 03/11"), line("2026-11-09", "luca-2", -12, "Luca 09/11"),
            line("2026-11-10", "praxis", -40, "Praxis Hahn"), line("2026-11-12", "wedding", -300, "Gift", .oneOff),
            line("2026-11-14", "market", -45, "Mercato", .spending, "market"),
        ])
        return library
    }()

    private func month(_ month: YearMonth = "2026-11", in library: Library = library) -> SpendingMonth {
        Valuator(library: library).spendingMonth(month, in: library)
    }

    private func step(_ line: BankLine, always: Bool, library: inout Library) -> SortStep {
        var edit = MonthLineEdit(line, sortedInto: "coffee")
        edit.appliesToSimilar = always
        edit.remembers = always
        return SortStep(line, edit, after: "2026-10-31", through: "2026-11-30", library: &library)
    }

    private func rows(_ list: SortList, in library: Library) -> [SortList.Row] {
        list.rows(unsorted: SortQueue.unsorted(month(in: library)), library: library,
                  history: CategoryHistory(library))
    }

    @Test func whatIsLeft() {
        let november = month()
        // Money that left as a one-off says what it is.
        #expect(SortQueue.unsorted(november).map(\.line.id) == ["praxis", "luca-2", "luca"])
        // Several months, the latest first.
        #expect(SortQueue.unsorted([month("2026-10"), november]).last?.line.id == "october")
        let waiting = SortQueue.waiting(in: ["2026-10", "2026-11"]) { month($0) }
        #expect(waiting?.month == "2026-11" && waiting?.count == 3)
        #expect(SortQueue.waiting(in: ["2026-09"]) { month($0) } == nil)
    }

    /// What's sorted stays in the list, at its place.
    @Test func theList() throws {
        var library = Self.library
        var list = SortList()
        list.add(SortQueue.unsorted(month()))
        #expect(rows(list, in: library).map(\.id.id) == ["praxis", "luca-2", "luca"])
        #expect(rows(list, in: library).allSatisfy { !$0.isSorted })
        let line = try #require(library.lines(for: "conto").first { $0.id == "luca-2" })
        _ = step(line, always: false, library: &library)
        let after = rows(list, in: library)
        #expect(after.map(\.isSorted) == [false, true, false])
        // It says where the other one goes, and has no suggestion itself.
        #expect(after.map(\.suggestion?.category).last == "coffee" && after[1].suggestion == nil)
        #expect(after[1].line.category == "coffee")
        // One that's removed is gone.
        var removed = line
        removed.removed = true
        library.save([removed])
        #expect(rows(list, in: library).map(\.id.id) == ["praxis", "luca"])
    }

    @Test func sayingYesToAll() throws {
        var library = Self.library
        let luca = try #require(library.lines(for: "conto").first { $0.id == "luca" })
        _ = step(luca, always: false, library: &library)
        var praxis = try #require(library.lines(for: "conto").first { $0.id == "october" })
        praxis.text = "Praxis Hahn"
        praxis.category = "doctors"
        praxis.confirmed = true
        library.save([praxis])
        let before = library
        let suggested = rows(SortList(), in: library).filter { $0.suggestion != nil }
        #expect(suggested.map(\.suggestion?.category) == ["doctors", "coffee"])
        let step = SortStep(accepting: suggested, library: &library)
        #expect(step.words == "2 sorted" && SortQueue.unsorted(month(in: library)).isEmpty)
        // A yes remembers nothing for the next import.
        #expect(library.importProfiles == before.importProfiles)
        #expect(step.canUndo(in: library))
        step.undo(in: &library)
        #expect(library == before)
        let one = SortStep(accepting: Array(suggested.suffix(1)), library: &library)
        #expect(one.words.hasPrefix("Sorted to "))
        #expect(SortQueue.unsorted(month(in: library)).map(\.line.id) == ["praxis"])
    }

    @Test func aStepAndTakingItBack() throws {
        var library = Self.library
        let line = try #require(SortQueue.unsorted(month()).last?.line)
        let step = self.step(line, always: true, library: &library)
        #expect(step.before.count == 2 && step.words.hasPrefix("2 sorted to "))
        #expect(SortQueue.unsorted(month(in: library)).map(\.line.id) == ["praxis"])
        #expect(library.importProfiles["bank"]?.rules.map(\.category) == ["coffee"])
        #expect(step.canUndo(in: library))
        // A rule remembered since isn't lost.
        var other = library
        other.importProfiles["bank"]?.rules.append(StatementRule(match: "Praxis", statementClass: .spending))
        #expect(!step.canUndo(in: other))
        step.undo(in: &library)
        #expect(library == Self.library)

        // One alone, and changed again since.
        let alone = self.step(line, always: false, library: &library)
        #expect(SortQueue.unsorted(month(in: library)).count == 2)
        #expect(library.importProfiles["bank"]?.rules.isEmpty == true)
        var changed = try #require(library.line(line.key))
        changed.category = "gifts"
        library.save([changed])
        #expect(!alone.canUndo(in: library))
    }

    /// What's sorted says where the next one goes, one at a time too.
    @Test func theNextSuggestion() throws {
        var library = Self.library
        let lines = SortQueue.unsorted(month()).map(\.line)
        let (first, next) = (try #require(lines.last), try #require(lines.dropLast().last))
        #expect(CategoryHistory(library).suggestion(for: next)?.name == nil)
        _ = step(first, always: false, library: &library)
        #expect(CategoryHistory(library).suggestion(for: next)
            == .init(category: "coffee", name: "Luca", sorted: 1, lines: 1))
    }

    /// Money moved to someone who was also paid isn't remembered by itself.
    @Test func whatASheetStartsWith() throws {
        var library = Self.library
        let lines = SortQueue.unsorted(month()).map(\.line)
        let (luca, next) = (try #require(lines.last), try #require(lines.dropLast().last))
        #expect(SortDefaults.remembers(luca, in: library))
        func takesOthers(into category: CategoryID) -> Bool {
            SortDefaults.takesOthers(next, into: category, suggestion: CategoryHistory(library).suggestion(for: next),
                                     in: library)
        }
        // Nothing before says where the others go.
        #expect(!takesOthers(into: "coffee"))
        _ = step(luca, always: false, library: &library)
        #expect(takesOthers(into: "coffee") && !takesOthers(into: "gifts"))
        library.save([Self.line("2026-08-03", "present", -20, "Luca 03/08", .spending, "gifts")].map {
            var line = $0
            line.confirmed = true
            return line
        })
        #expect(!takesOthers(into: "coffee"))
        library.save([Self.line("2026-08-02", "lent", -200, "Luca 02/08", .transfer)])
        #expect(!SortDefaults.remembers(luca, in: library))
    }

    /// Steps that aren't a category, and taking one back.
    @Test func itWasNotSpending() throws {
        var library = Self.library
        library.accounts["cash"] = Account(id: "cash", name: "Cash", kind: .wallet, currency: .eur,
                                           opened: "2020-01-01")
        let before = library
        let line = try #require(library.lines(for: "conto").first { $0.id == "praxis" })
        var edit = MonthLineEdit(line)
        edit.statementClass = .transfer
        edit.other = "cash"
        let moved = SortStep(line, edit, after: "2026-10-31", through: "2026-11-30", library: &library)
        #expect(moved.words == "Moved to Cash")
        var list = SortList()
        list.add(SortQueue.unsorted(month()))
        let row = try #require(rows(list, in: library).first)
        let words = TransactionWords(settings: library.settings, accounts: library.accounts)
        #expect(row.isSorted && words.what(row.line).words == "Moved to Cash")
        moved.undo(in: &library)
        #expect(library == before)
        edit.statementClass = .income
        #expect(SortWords.did(edit, count: 1, library: library) == "Marked as income")
        edit.statementClass = .ignore
        #expect(SortWords.did(edit, count: 1, library: library) == "Not counted")

        edit = MonthLineEdit(line)
        edit.parts = [LinePart(amount: -10, category: "gifts"), LinePart(amount: -25, category: "doctors"),
                      LinePart(amount: -5, category: "coffee")]
        let split = SortStep(line, edit, after: "2026-10-31", through: "2026-11-30", library: &library)
        #expect(split.words == "Split 3 ways")
        let saved = try #require(library.line(line.key))
        #expect(words.what(saved).emoji == "✂️" && words.what(saved).words == words.names(saved.countedParts))
        // Choosing its own category again puts all of it there.
        #expect(!MonthLineEdit(saved, sortedInto: "doctors").isSplit)
    }

    @Test func theWords() throws {
        let luca = try #require(SortQueue.unsorted(month()).last?.line)
        func reason(_ name: String?, _ sorted: Int, _ lines: Int) -> String {
            SortWords.reason(.init(category: "coffee", name: name, sorted: sorted, lines: lines), for: luca)
        }
        #expect(reason(nil, 0, 0) == "Usual for a name like this")
        #expect(reason("Luca", 1, 1) == "The last one went here")
        #expect(reason("Luca", 3, 3) == "All 3 went here")
        #expect(reason("Luca", 3, 4) == "3 of 4 went here")
        #expect(reason("SUMUP", 3, 4) == "3 of 4 from SUMUP went here")
        #expect(SortWords.title(left: 5) == "5 transactions to sort" && SortWords.title(left: 0) == "All sorted")
        #expect(SortWords.title(left: 1) == "1 transaction to sort")
        #expect(SortWords.accept(1) == "Accept 1 Suggestion" && SortWords.accept(4) == "Accept 4 Suggestions")
        #expect(SortWords.others(1, from: "Luca") == "The same for the other one from Luca")
        #expect(SortWords.others(2, from: "Luca") == "The same for the 2 others from Luca")
    }
}
