import Foundation
import Importer
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Sorting a month's spending (UI.md, "Sorting"): the queue, a step and
/// taking it back, and the words. A made-up autumn.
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

    private func month(_ month: YearMonth = "2026-11", in library: Library = library) -> BudgetMonth {
        Valuator(library: library).budgetMonth(month, in: library)
    }

    private func step(_ line: BankLine, always: Bool, library: inout Library) -> SortStep {
        SortStep(line, into: "coffee", similar: always, remembers: always, after: "2026-10-31", through: "2026-11-30",
                 library: &library)
    }

    @Test func theQueue() {
        let november = month()
        var queue = SortQueue()
        // Money that left as a one-off says what it is.
        #expect(SortQueue.unsorted(november).map(\.line.id) == ["praxis", "luca-2", "luca"])
        #expect(queue.current(in: [november])?.line.id == "praxis")
        for line in SortQueue.unsorted(november) { queue.putOff(line.id) }
        #expect(queue.current(in: [november]) == nil && queue.putOff(in: [november]) == 3)
        queue.startAgain()
        #expect(queue.current(in: [november])?.line.id == "praxis" && queue.putOff(in: [november]) == 0)
        // Several months, the latest first.
        #expect(SortQueue.unsorted([month("2026-10"), november]).last?.line.id == "october")
        let waiting = SortQueue.waiting(in: ["2026-10", "2026-11"]) { month($0) }
        #expect(waiting?.month == "2026-11" && waiting?.count == 3)
        #expect(SortQueue.waiting(in: ["2026-09"]) { month($0) } == nil)
    }

    @Test func aStepAndTakingItBack() throws {
        var library = Self.library
        let line = try #require(SortQueue.unsorted(month()).last?.line)
        let step = self.step(line, always: true, library: &library)
        #expect(step.before.count == 2)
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

    @Test func alwaysStartsOffForAPerson() throws {
        var library = Self.library
        let luca = try #require(SortQueue.unsorted(month()).last?.line)
        #expect(SortStep.startsWithAlways(luca, in: library))
        library.save([Self.line("2026-08-02", "lent", -200, "Luca 02/08", .transfer)])
        #expect(!SortStep.startsWithAlways(luca, in: library))
    }

    @Test func theWords() {
        #expect(SortWords.reason(.init(category: "coffee")) == "It’s the usual one for a name like this")
        #expect(SortWords.reason(.init(category: "coffee", name: "Luca", sorted: 1, lines: 1))
            == "Where the last one from Luca went")
        #expect(SortWords.reason(.init(category: "coffee", name: "Luca", sorted: 3, lines: 3))
            == "All 3 from Luca went here")
        #expect(SortWords.reason(.init(category: "coffee", name: "Luca", sorted: 3, lines: 4))
            == "3 of 4 from Luca went here")
        #expect(SortWords.position(left: 16, of: 16) == "1 of 16" && SortWords.position(left: 1, of: 16) == "16 of 16")
        #expect(SortWords.done(putOff: 0) == "All sorted" && SortWords.done(putOff: 2) == "2 skipped")
    }
}
