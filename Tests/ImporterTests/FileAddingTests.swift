import Foundation
import Testing
@testable import Importer
import Model

/// Adding files to the records: what goes in, what waits, and what was there.
@Suite struct FileAddingTests {
    private static let checking = Account(id: "checking", name: "Checking", kind: .cash, currency: .usd, opened: "2026-11-30")
    private static let savings = Account(id: "savings", name: "Savings", kind: .savings, currency: .usd, opened: "2026-11-30")
    private let today: CalendarDate = "2027-01-14"

    private func records(_ accounts: [Account] = [checking, savings]) -> Records {
        var records = Records(settings: LibrarySettings(baseCurrency: .usd))
        for account in accounts { records.accounts[account.id] = account }
        return records
    }

    private func file(_ name: String, _ rows: String...) -> AddedFile {
        AddedFile(name: name, data: Data((["Date,Description,Amount,Balance"] + rows).joined(separator: "\n").utf8))
    }

    private var december: AddedFile {
        file("checking-activity.csv", "12/01/2026,Corner Cafe,-4.00,996.00", "12/05/2026,Grocer,-96.00,900.00",
             "12/15/2026,Payroll Acme,2000.00,2900.00")
    }

    private func add(_ files: [AddedFile], to records: inout Records, _ batch: String = "1") -> FilesAdded {
        let library = records.library()
        return records.add(files, in: ImportMark(on: today, id: batch, device: nil), library: library, addedAt: Int(batch) ?? 1,
                           today: today)
    }

    @Test func theFirstFilesStartTheirAccountsAndGiveThemValues() {
        var records = records([])
        let added = add([december, file("savings.csv", "12/01/2026,Interest,4.00,504.00", "12/31/2026,Interest,4.00,508.00")],
                        to: &records)
        let library = records.library()
        #expect(added.added.count == 2 && added.unknown.isEmpty)
        #expect(library.accounts.values.map(\.name).sorted() == ["Checking", "Savings"])
        #expect(library.valuations(for: "checking").last?.balance == 2900)
        #expect(library.valuations(for: "savings").last?.balance == 508)
        #expect(records.importProfiles.count == 2)
    }

    @Test func aFileIsReadWithTheColumnsAPersonNamed() throws {
        let data = Data("""
        Aa,Bb,Cc,Dd
        2026-12-01,7,Corner Cafe,-4.00
        2026-12-05,8,Grocer,-96.00
        """.utf8)
        let session = try ImportSession(data: data, columns: [1: .date, 3: .description, 4: .amount])
        #expect(session.fileColumns == [1: .date, 3: .description, 4: .amount])
        var records = records()
        let library = records.library(), file = AddedFile(name: "export.csv", data: data)
        let added = records.add(file, to: "checking", session: session, in: ImportMark(on: today, id: "1", device: nil),
                                library: library, addedAt: 1, today: today)
        #expect(added.added.count == 1)
        #expect(records.library().lines(for: "checking").map(\.amount) == [-4, -96])

        let trades = Data("""
        W,K,S,N,P
        2026-12-01,Buy,VXUS,3,77.28
        """.utf8)
        let broker = try ImportSession(data: trades, columns: [1: .date, 2: .tradeType, 3: .instrument, 4: .quantity, 5: .price])
        #expect(broker.profile.layout == .trades)
        #expect(broker.fileColumns[3] == .instrument)
    }

    @Test func aFileThatIsHereChangesNothing() {
        var records = records([])
        _ = add([december], to: &records)
        let before = records
        let again = add([december], to: &records, "2")
        #expect(again.added.isEmpty && again.known == ["checking-activity.csv"])
        #expect(records == before)
        // Nor does a part of it under another name.
        let part = add([file("export.csv", "12/05/2026,Grocer,-96.00,900.00", "12/15/2026,Payroll Acme,2000.00,2900.00")],
                       to: &records, "3")
        #expect(part.added.isEmpty && part.known == ["export.csv"])
        #expect(records.imports == before.imports)
    }

    @Test func aPartOfAFileAddedWithItChangesNothing() {
        let part = file("checking-part.csv", "12/05/2026,Grocer,-96.00,900.00", "12/15/2026,Payroll Acme,2000.00,2900.00")
        for files in [[december, part], [part, december]] {
            var records = records([])
            let added = add(files, to: &records)
            #expect(added.added == [december.id] && added.known == ["checking-part.csv"])
        }
    }

    @Test func twoUnreadableFilesOfOneNameStayApart() {
        var records = records()
        let files = ["hello\nworld", "something else"].map { AddedFile(name: "notes.csv", data: Data($0.utf8)) }
        #expect(add(files, to: &records).unread.map(\.id) == files.map(\.id))
    }

    /// Only one of the two readings runs one way.
    @Test(arguments: [["10/11", "01/12", "05/12"], ["11/10", "12/01", "12/05"]])
    func namedColumnsReadDatesAsTheFileSays(_ dates: [String]) throws {
        let data = Data((["W,K,S"] + dates.map { "\($0)/2026,Cafe,-4.00" }).joined(separator: "\n").utf8)
        let session = try ImportSession(data: data, columns: [1: .date, 2: .description, 3: .amount])
        var records = records()
        let library = records.library()
        let added = records.add(AddedFile(name: "a.csv", data: data), to: "checking", session: session,
                                in: ImportMark(on: today, id: "1", device: nil), library: library, addedAt: 1, today: today)
        let id = try #require(added.added.first)
        #expect(records.imports[id]?.covers.first?.first == "2026-11-10")
    }

    @Test func aFileWithoutAnAccountWaitsForIt() throws {
        var records = records()
        let export = file("export.csv", "12/01/2026,Corner Cafe,-4.00,996.00", "12/05/2026,Grocer,-96.00,900.00")
        let added = add([export], to: &records)
        let id = try #require(added.added.first)
        #expect(added.unknown[id]?.accounts == ["checking", "savings"])
        #expect(records.imports[id]?.unfiled?.count == 2)
        #expect(records.library().months.values.allSatisfy { $0.lines.isEmpty })

        let library = records.library()
        let batch = try #require(records.imports[id]?.batch)
        _ = records.add(export, to: "savings", in: batch, library: library, addedAt: 1, today: today)
        #expect(records.imports[id]?.unfiled == nil)
        #expect(records.library().lines(for: "savings").count == 2)
        #expect(records.library().countsOfNew(since: library) == ["savings": 2])
    }

    @Test func theOrderFilesAreGivenInDoesntMatter() {
        let plain = file("export-2.csv", "12/05/2026,From checking,400.00,31276.35", "12/31/2026,Interest,101.88,31378.23")
        for files in [[december, plain], [plain, december]] {
            var records = records([])
            let added = add(files, to: &records)
            #expect(records.accounts.values.map(\.name) == ["Checking"])
            #expect(added.unknown.values.map(\.name) == ["export-2.csv"])
            #expect(records.library().valuations(for: "checking").last?.balance == 2900)
        }
    }

    @Test func takingABatchBackLeavesTheOthers() {
        var records = records([])
        _ = add([december], to: &records)
        let before = records.library()
        _ = add([file("checking-activity.csv", "12/15/2026,Payroll Acme,2000.00,2900.00", "12/20/2026,Books,-50.00,2850.00")],
                to: &records, "2")
        #expect(records.library().valuations(for: "checking").last?.balance == 2850)
        records.removeBatch(ImportMark(on: today, id: "2", device: nil))
        #expect(records.library().lines(for: "checking") == before.lines(for: "checking"))
        #expect(records.library().valuations(for: "checking") == before.valuations(for: "checking"))
    }

    @Test func aFileOfAnUnreadableTableSaysSo() {
        var records = records()
        let added = add([AddedFile(name: "notes.csv", data: Data("hello\nworld".utf8))], to: &records)
        #expect(added.unread.map(\.name) == ["notes.csv"] && added.unread.first?.reason == .noTable)
        #expect(records.imports.isEmpty)
    }
}
