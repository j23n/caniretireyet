import Foundation
import Model
import Testing

struct ImportMarkTests {
    @Test func aMarkSaysTheDayAndTheDevice() {
        let mark = ImportMark(on: "2026-10-31", id: "k3f9q2ab", device: " Anna's MacBook Pro ")
        #expect(mark.rawValue == "2026-10-31 k3f9q2ab Anna's MacBook Pro")
        #expect(mark.day == "2026-10-31")
        #expect(mark.device == "Anna's MacBook Pro")
        for device in [nil, "", " "] {
            #expect(ImportMark(on: "2026-10-31", id: "k3f9q2ab", device: device).rawValue == "2026-10-31 k3f9q2ab")
        }
        #expect(ImportMark("2026-10-31 k3f9q2ab").device == nil)
        #expect(ImportMark("something else").day == nil)
    }

    @Test func onlyWhatAnImportAddedIsMarked() {
        func line(_ id: BankLineID, _ source: DataSource) -> BankLine {
            BankLine(account: "conto", date: "2026-10-05", id: id, amount: -5, statementClass: .spending, source: source)
        }
        func trade(_ id: TradeID) -> Trade { Trade(account: "broker", date: "2026-10-05", id: id, type: .deposit, amount: 5, source: .import) }
        var before = Library()
        before.upsert(line("old", .import))
        before.upsert(trade("old"))
        var after = before
        after.upsert(line("new", .import))
        after.upsert(line("typed", .manual))
        after.upsert(trade("new"))
        let mark = ImportMark(on: "2026-10-31", device: "Mac")
        after.markImported(mark, since: before)
        #expect(after.lines(for: "conto").filter { $0.importMark == mark }.map(\.id) == ["new"])
        #expect(after.trades(for: "broker").filter { $0.importMark == mark }.map(\.id) == ["new"])

        // A later import's mark leaves the first's.
        let first = after
        after.upsert(line("newer", .import))
        after.markImported(ImportMark(on: "2026-11-30", device: "iPhone"), since: first)
        #expect(after.lines(for: "conto").filter { $0.importMark == mark }.map(\.id) == ["new"])
    }
}
