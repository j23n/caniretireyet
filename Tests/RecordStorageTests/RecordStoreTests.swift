import Foundation
import Model
import SyncKit
import Testing
import TestSupport
@testable import RecordStorage

@Suite("The record store")
struct RecordStoreTests {
    static let checking: AccountID = "checking"

    /// Records with something of every kind.
    static func everything() throws -> Records {
        var records = Records(converting: try Fixtures.exampleLibrary())
        records.accounts[checking] = Account(id: checking, name: "Checking", kind: .cash, currency: .eur, opened: "2026-01-01")
        records.settings.categories = ["one", "two", "three"].map { SpendingCategory(id: CategoryID(rawValue: $0), name: $0) }
        records.add([file()])
        let key = BankLineKey(account: checking, date: "2026-01-05", id: "line")
        var choice = LineChoice()
        choice.category = "groceries"
        records.choices[key] = choice
        records.tradeChanges[TradeKey(account: checking, date: "2026-01-05", id: "trade")] = TradeChange(nil)
        let line = BankLine(account: checking, date: "2026-01-07", id: "typed", amount: -5, text: "Ice cream", statementClass: .spending)
        records.typedLines[line.key] = line
        let trade = Trade(account: checking, date: "2026-01-08", id: "typed", type: .deposit, amount: 5)
        records.typedTrades[trade.key] = trade
        records.type(100.25, of: checking, on: "2026-01-31", paidIn: 5)
        records.gapAnswers[GapKey(account: checking, from: "2026-01-01", through: "2026-01-04")] = GapAnswer(.spent, difference: -3)
        records.paymentAnswers[PaymentKey(key, line.key)] = .twoPayments
        return records
    }

    static func file(_ text: String = "Shop") -> ImportRecord {
        ImportRecord(id: "a1b2", batch: "2026-02-01 batch", addedAt: 5, file: "january.csv",
                     covers: [CoveredDays(account: checking, first: "2026-01-05", last: "2026-01-31")],
                     lines: [BankLine(account: checking, date: "2026-01-05", id: "line", amount: -12.34, text: text, statementClass: .spending)])
    }

    // MARK: One device

    @Test("Everything comes back after the app starts again, without a place to sync through")
    func everythingIsKept() async throws {
        let device = try await TestDevice("Mac"), records = try Self.everything()
        #expect(await device.store.hasLibrary == false)
        try await device.store.replace(with: records)
        #expect(await device.records == records)
        try await device.restart()
        #expect(await device.store.hasLibrary)
        #expect(await device.store.unreadable.isEmpty)
        #expect(await device.records == records)
        // And the US library, in its place.
        let other = Records(converting: try Fixtures.usExampleLibrary())
        try await device.store.replace(with: other)
        try await device.restart()
        #expect(await device.records == other)
    }

    @Test("A library whose settings are all the usual ones is one too")
    func plainSettings() async throws {
        let device = try await TestDevice("Mac")
        try await device.store.replace(with: Records())
        try await device.restart()
        #expect(await device.store.hasLibrary)
    }

    @Test("Edits, undoing them and deletions are kept")
    func edits() async throws {
        let device = try await TestDevice("Mac"), records = try Self.everything()
        try await device.store.replace(with: records)
        var after = records
        after.accounts[Self.checking]?.name = "Main"
        after.accounts[Self.checking]?.institution = nil
        after.choices = [:]
        after.removeBatch("2026-02-01 batch")
        after.settings.categories = after.settings.categories.map { Array($0.reversed().dropLast()) }
        after.paidIn = after.paidIn.mapValues { PaidIn(id: $0.id, account: $0.account, date: "2026-03-01", amount: $0.amount) }
        let changes = RecordChanges(from: records, to: after)
        try await device.store.save(changes)
        try await device.restart()
        #expect(await device.records == after)
        try await device.edit { $0.undo(changes) }
        try await device.restart()
        #expect(await device.records == records)
    }

    @Test("An account made again under a deleted one's name has nothing of it")
    func madeAgain() async throws {
        let device = try await TestDevice("Mac")
        try await device.store.replace(with: try Self.everything())
        try await device.edit { $0.accounts[Self.checking]?.institution = "Old bank" }
        try await device.edit { $0.accounts[Self.checking] = nil }
        let new = Account(id: Self.checking, name: "New", kind: .cash, currency: .eur, opened: "2026-01-01")
        try await device.edit { $0.accounts[Self.checking] = new }
        try await device.restart()
        #expect(await device.records.accounts[Self.checking] == new)
    }

    @Test("An import keeps the file it was read from, until it's removed")
    func originalFile() async throws {
        let device = try await TestDevice("Mac"), data = Data("Date;Amount\n".utf8)
        try await device.store.replace(with: Records())
        var after = Records()
        after.add([Self.file()])
        try await device.store.save(RecordChanges(from: Records(), to: after), files: ["a1b2": data])
        #expect(try await device.store.originalFile(of: "a1b2") == data)
        // Read again, it stays.
        try await device.edit { $0.add([Self.file("Shop, Milano")]) }
        #expect(try await device.store.originalFile(of: "a1b2") == data)
        try await device.edit { $0.removeImport("a1b2") }
        #expect(try await device.store.originalFile(of: "a1b2") == nil)
    }

    @Test("What can't be read stays in the store, and the rest shows")
    func unreadable() async throws {
        let device = try await TestDevice("Mac"), records = try Self.everything()
        try await device.store.replace(with: records)
        let account = try RecordEntities.id(.account, "later"), month = try RecordEntities.id(.month, "2026-01")
        try await device.store.engine.edit(account) { try $0.put(obj: .ROOT, key: "name", value: .String("[1]")) }
        try await device.store.engine.edit(month) {
            try $0.put(obj: .ROOT, key: "value|later", value: .String("{}"))
            try $0.put(obj: .ROOT, key: "somethingnew|later", value: .String("{}"))
        }
        try await device.restart()
        #expect(await device.store.unreadable == ["account:later", "month:2026-01|value|later"])
        #expect(await device.records == records)
        try await device.edit { $0.typedValues = [:] }
        #expect(try await device.store.engine.read(month) { $0.keys(obj: .ROOT).filter { $0.hasSuffix("|later") }.count } == 2)
    }

    /// Nothing reads it any more, and nothing takes it away (docs/RECORDS.md, "What earlier versions kept").
    @Test("What earlier versions kept about budgets stays in the store")
    func earlierBudgets() async throws {
        let device = try await TestDevice("Mac")
        var records = try Self.everything()
        records.plans["base"]?.spending.lines = [PlanSpendingLine(id: "groceries", working: 6_000, retired: 5_000)]
        try await device.store.replace(with: records)
        let settings = try RecordEntities.id(.settings, "library"), month = try RecordEntities.id(.month, "2026-09")
        let pay = #"{"since":"2026-09","start":{"rest":"200"}}"#
        let category = #"{"fillsUpSince":"2026-01","fullAt":"2000","id":"one","name":"one"}"#
        let answer = #"{"key":"base","value":{"budget":{"accounts":[],"amounts":{"groceries":"500"},"month":"2026-09"},"#
            + #""date":"2026-09-30","engine":"1","planHash":"x"}}"#
        try await device.store.engine.edit(settings) {
            try $0.put(obj: .ROOT, key: "payJobs", value: .String(pay))
            try $0.put(obj: .ROOT, key: "categories#one", value: .String(category))
        }
        try await device.store.engine.edit(month) {
            try $0.put(obj: .ROOT, key: "answer|base|2026-09-30", value: .String(answer))
        }
        try await device.restart()
        #expect(await device.store.unreadable.isEmpty)
        #expect(await device.records.plans == records.plans)

        try await device.edit {
            $0.settings.taxResidence = "FR"
            $0.settings.categories?[1].name = "Two"
            $0.plans["base"]?.name = "Renamed"
            $0.accounts[Self.checking]?.name = "Current"
        }
        try await device.restart()
        #expect(await device.records.settings.taxResidence == "FR")
        #expect(await device.records.plans["base"]?.spending == records.plans["base"]?.spending)
        func text(_ id: EntityID, _ key: String) async throws -> String {
            try await device.store.engine.read(id) { document in
                guard case .Scalar(.String(let text)) = try document.get(obj: .ROOT, key: key) else { return "" }
                return text
            } ?? ""
        }
        #expect(try await text(settings, "payJobs") == pay)
        #expect(try await text(settings, "categories#one") == category)
        #expect(try await text(month, "answer|base|2026-09-30") == answer)
    }

    @Test("Settings that only a newer version can read are a library, and nothing takes their place")
    func unreadableSettings() async throws {
        let device = try await TestDevice("Mac"), settings = try RecordEntities.id(.settings, "library")
        try await device.store.engine.edit(settings) {
            try $0.put(obj: .ROOT, key: "baseCurrency", value: .String("{}"))
            try $0.put(obj: .ROOT, key: "later", value: .String("1"))
        }
        try await device.restart()
        #expect(await device.store.hasLibrary)
        #expect(await device.store.unreadable == ["settings:library"])
        try await device.store.replace(with: Records())
        #expect(try await device.store.engine.read(settings) { $0.keys(obj: .ROOT).sorted() } == ["baseCurrency", "later"])
    }

    // MARK: Two devices

    @Test("A device that joins gets the library, in place of its own or added to it", arguments: [false, true])
    func joining(keepingEdits: Bool) async throws {
        var own = Records()
        own.accounts["phone"] = Account(id: "phone", name: "Phone", kind: .cash, currency: .eur, opened: "2026-01-01")
        let records = try Self.everything()
        let pair = try await TestPair(records, others: own, keepingEdits: keepingEdits)
        var both = records
        if keepingEdits { both.accounts["phone"] = own.accounts["phone"] }
        #expect(await pair.phone.records.accounts == both.accounts)
        #expect(await pair.phone.records.imports == both.imports)
        #expect(await pair.phone.records == pair.mac.records)
        try await pair.phone.restart()
        #expect(await pair.phone.records == pair.mac.records)
    }

    @Test("Changes made on two devices at once come together")
    func merging() async throws {
        let pair = try await TestPair(try Self.everything())
        let categories = try #require(await pair.mac.records.settings.categories)
        try await pair.mac.edit {
            $0.accounts[Self.checking]?.name = "Main"
            $0.settings.categories?[0].name = "First"
            $0.type(200, of: Self.checking, on: "2026-02-28")
            $0.removeImport("a1b2")
        }
        try await pair.phone.edit {
            $0.accounts[Self.checking]?.institution = "Bank"
            $0.settings.categories?[1].name = "Second"
            $0.type(300, of: Self.checking, on: "2026-02-27")
        }
        try await pair.settle()
        let records = await pair.phone.records
        #expect(await pair.mac.records == records)
        #expect(records.accounts[Self.checking]?.name == "Main" && records.accounts[Self.checking]?.institution == "Bank")
        #expect(records.settings.categories?.map(\.name) == ["First", "Second"] + categories.dropFirst(2).map(\.name))
        #expect(records.typedValues[ValuationKey(account: Self.checking, date: "2026-02-28")]?.value.balance == 200)
        #expect(records.typedValues[ValuationKey(account: Self.checking, date: "2026-02-27")]?.value.balance == 300)
        #expect(records.imports["a1b2"] == nil)
        try await pair.mac.restart()
        #expect(await pair.mac.records == records)
    }

    @Test("An edit made before another device's change arrived, and saved after it, keeps both")
    func savedAfterAnotherChange() async throws {
        let pair = try await TestPair(try Self.everything())
        let before = await pair.mac.records
        var after = before
        after.accounts[Self.checking]?.name = "Main"
        try await pair.phone.edit { $0.accounts[Self.checking]?.institution = "Bank" }
        try await pair.settle()
        #expect(try await pair.mac.store.save(RecordChanges(from: before, to: after)))
        let account = await pair.mac.records.accounts[Self.checking]
        #expect(account?.name == "Main" && account?.institution == "Bank")
        let now = await pair.mac.records
        try await pair.mac.restart()
        #expect(await pair.mac.records == now)
    }

    @Test("The same file added on two devices is one import, and its original arrives")
    func sameFile() async throws {
        let pair = try await TestPair(Records()), data = Data("Date;Amount\n".utf8)
        for device in [pair.mac, pair.phone] {
            var after = await device.records
            after.add([Self.file()])
            try await device.store.save(RecordChanges(from: device.records, to: after), files: device === pair.mac ? ["a1b2": data] : [:])
        }
        try await pair.settle()
        try await pair.mac.service.transfer()
        try await pair.settle()
        #expect(await pair.phone.records.imports.count == 1)
        #expect(try await pair.phone.store.originalFile(of: "a1b2") == data)
    }

    @Test("An item that one device changed while another removed the whole list stays")
    func listRemoved() async throws {
        let pair = try await TestPair(try Self.everything())
        try await pair.mac.edit { $0.settings.categories = [] }
        try await pair.phone.edit { $0.settings.categories?[1].name = "Second" }
        try await pair.settle()
        #expect(await pair.mac.records.settings.categories?.map(\.name) == ["Second"])
        #expect(await pair.phone.records == pair.mac.records)
    }

    // MARK: Backups

    @Test("A backup of each day is kept for a week, and comes back as it was")
    func backups() throws {
        let folder = try TemporaryFolder(), records = try Self.everything()
        let backups = RecordBackups(folder: folder.url.appendingPathComponent("Backups"))
        #expect(backups.all().isEmpty)
        for day in 1...9 { try backups.write(Records(), on: CalendarDate("2026-05-01").adding(days: day - 1)) }
        try backups.write(records, on: "2026-05-09")
        for _ in 1...11 { try backups.write(Records(), on: "2026-05-09", reason: "before restoring") }
        let all = backups.all()
        #expect(all.map(\.reason) == (5...11).reversed().map { "before restoring \($0)" } + Array(repeating: nil, count: 7))
        #expect(all.last?.date == "2026-05-03")
        #expect(try RecordBackups.records(from: Data(contentsOf: all[7].url)) == records)
        #expect(all[7].bytes > 1000)
    }

    // MARK: The folder of an earlier version

    @Test("The example library's folder converts without a difference, and isn't changed")
    func converting() throws {
        let folder = try TemporaryFolder.exampleLibrary()
        let before = try FileManager.default.subpathsOfDirectory(atPath: folder.url.path).sorted()
        let conversion = try LibraryConversion(folder: folder.url)
        #expect(conversion.differences.isEmpty)
        #expect(conversion.records == Records(converting: try Fixtures.exampleLibrary()))
        #expect(try FileManager.default.subpathsOfDirectory(atPath: folder.url.path).sorted() == before)
        #expect(LibraryConversion(try Fixtures.usExampleLibrary()).differences.isEmpty)
    }

    @Test("It says what a converted library has differently")
    func differences() throws {
        let old = try Fixtures.exampleLibrary()
        var new = old
        let value = try #require(old.allValuations.first { $0.balance != nil })
        var other = value
        other.balance = (value.balance ?? 0) + 1
        new.upsert(other)
        new.settings.taxResidence = nil
        let found = LibraryConversion.differences(from: old, to: new)
        #expect(found.contains(.setup))
        #expect(found.contains { if case .worth(value.account, value.date, _, _) = $0 { true } else { false } })
    }
}
