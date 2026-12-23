import Automerge
import Foundation
import Model
import Storage
import Testing
import TestSupport
@testable import DeviceSync
import SyncKit

/// A new document for a file, as a device starts it.
func newDocument(_ path: String) throws -> LibraryDocument {
    let genesis = try #require(LibraryDocument.entity(path).flatMap(LibraryDocument.genesis))
    let document = try genesis.document()
    document.actor = ActorId()
    return LibraryDocument(path: path, document: document)
}

extension LibraryDocument {
    /// A copy on another device.
    func copy() throws -> LibraryDocument {
        let copy = try Document(document.save())
        copy.actor = ActorId()
        return LibraryDocument(path: path, document: copy)
    }

    /// Writes the file's JSON `seconds` after the clocks started.
    func write(_ json: JSONValue, at seconds: TimeInterval) throws {
        // Automerge can fail later on a document that committed nothing.
        guard self.json() != json else { return }
        try update(to: json)
        document.commitWith(message: nil, timestamp: Date(timeIntervalSince1970: seconds))
        #expect(self.json() == json)
    }

    /// Merges two devices' copies both ways. Both show the same.
    func meet(_ other: LibraryDocument) throws {
        try document.merge(other: other.document)
        try other.document.merge(other: document)
        #expect(json() == other.json())
        #expect(conflicts() == other.conflicts())
    }
}

func version(_ value: JSONValue, at seconds: TimeInterval) -> SyncConflict.Version {
    .init(value: value, writtenAt: Date(timeIntervalSince1970: seconds))
}

@Suite struct DocumentTests {
    @Test func everyExampleFileComesBackTheSame() throws {
        for path in Fixtures.allJSONFiles where LibraryFile(path: path) != nil {
            let json = try CanonicalJSON.parse(Fixtures.data(for: path))
            let document = try newDocument(path)
            try document.update(to: json)
            let reopened = try document.copy()
            let back = try #require(reopened.json())
            #expect(try back == LibraryDocument.normalized(json, path: path), "\(path)")
            // Byte for byte, but for empty record lists, which are left out.
            guard case .object(let members) = json else { Issue.record("\(path) isn't an object"); continue }
            let full = members.filter { $0.value != .array([]) }
            #expect(CanonicalJSON.data(for: back) == CanonicalJSON.data(for: .object(full)), "\(path)")
        }
    }

    /// A number never goes through `Double`, and no text is taken for one.
    @Test(arguments: ["1.123456789012345678", "0.1", "-0.04", "3", "-9223372036854775808", "123456789012345678901234567890",
                      #""sync:number:3""#, #""sync:text:a""#, #""1.50""#])
    func valuesStayExact(_ text: String) throws {
        let json = try CanonicalJSON.parse(Data(#"{"a":\#(text),"list":[\#(text)]}"#.utf8))
        let document = try newDocument("plans/base.json")
        try document.update(to: json)
        #expect(try document.copy().json() == json)
    }

    @Test func writingTheSameJSONChangesNothing() throws {
        let path = "history/2026/2026-09.json"
        let json = try CanonicalJSON.parse(Fixtures.data(for: path))
        let document = try newDocument(path)
        try document.update(to: json)
        document.document.commitWith(message: nil, timestamp: Date())
        let heads = document.document.heads()
        try document.update(to: json)
        #expect(document.document.heads() == heads)
    }

    /// The genesis changes are part of the format: never change one of these.
    @Test(arguments: [
        ("library.json", "c50fec50c4b2a12a02702daf4a8683bf37473c841ca58bf87ba97d03acad0d97"),
        ("history/2027/2027-01.json", "615108a7d6bc8effaed7ee41fa8067f9fba503181038f1ed5b99c26502c85b07"),
        ("projections/base/headlines/2027.json", "87d2df317f52910a38052f970e2731336a61753d7fde685151aed978b5ea84f8"),
    ])
    func genesisChangesStayTheSame(path: String, hash: String) throws {
        let genesis = try #require(LibraryDocument.entity(path).flatMap(LibraryDocument.genesis))
        #expect(try genesis.hash() == hash)
    }

    @Test func onlyLibraryFilesAreEntities() {
        #expect(LibraryDocument.entity("README.md") == nil)
        #expect(LibraryDocument.entity("backups/2026-09-30-142501-import/library.json") == nil)
        for path in Fixtures.allJSONFiles where LibraryFile(path: path) != nil { #expect(LibraryDocument.entity(path)?.name == path) }
    }

    /// Two devices that create the same month offline both keep their records.
    @Test func recordsAddedOnTwoDevicesBothCount() throws {
        let path = "history/2027/2027-01.json"
        let a = try newDocument(path)
        let b = try newDocument(path)
        try a.update(to: ["month": "2027-01", "prices": [["date": "2027-01-02", "instrument": "vwce", "price": "120", "currency": "EUR"]]])
        try b.update(to: ["month": "2027-01", "prices": [["date": "2027-01-03", "instrument": "vwce", "price": "121", "currency": "EUR"]]])
        try a.document.merge(other: b.document)
        let prices = try #require(a.json()?["prices"]?.arrayValue)
        #expect(prices.count == 2)
        #expect(a.conflicts().isEmpty)
    }

    /// The same record added on two devices is one whose fields merge.
    @Test func theSameRecordAddedTwiceMerges() throws {
        func prices(_ fields: [String: JSONValue]) -> JSONValue {
            ["prices": [.object(["date": "2027-01-02", "instrument": "vwce"].merging(fields) { $1 })]]
        }
        let a = try newDocument("history/2027/2027-01.json"), b = try newDocument("history/2027/2027-01.json")
        try a.write(prices(["price": "120", "source": "manual"]), at: 1)
        try b.write(prices(["price": "125"]), at: 2)
        try a.meet(b)
        #expect(a.json() == prices(["price": "125", "source": "manual"]))
        #expect(a.conflicts() == [SyncConflict(path: a.path, location: ["prices", "2027-01-02|vwce", "price"],
                                               versions: [version("125", at: 2), version("120", at: 1)])])

        // Both devices change it afterwards, in either copy of the record.
        try a.write(prices(["price": "125", "source": "yahoo"]), at: 3)
        try b.write(prices(["price": "130", "source": "manual"]), at: 4)
        try a.meet(b)
        #expect(a.json() == prices(["price": "130", "source": "yahoo"]))
        #expect(a.conflicts().isEmpty)
        // A field taken out is out of both, and so is the record.
        try a.write(prices(["price": "130"]), at: 5)
        try a.meet(b)
        #expect(b.json() == prices(["price": "130"]))
        try b.write([:], at: 6)
        try a.meet(b)
        #expect(a.json() == [:])
        try a.write(prices(["price": "130"]), at: 7)
        try a.meet(b)
        #expect(b.json() == prices(["price": "130"]))
        #expect(b.conflicts().isEmpty)
    }

    /// A pension or a flexible spending rule added to a plan on both devices.
    @Test func anObjectAddedOnTwoDevicesMerges() throws {
        let a = try newDocument("plans/base.json"), b = try newDocument("plans/base.json")
        try a.write(["spending": ["monthly": "2700", "tags": ["a"]]], at: 1)
        try b.write(["spending": ["monthly": "3000", "floor": "2000", "tags": ["b"]]], at: 2)
        try a.meet(b)
        #expect(a.json() == ["spending": ["monthly": "3000", "floor": "2000", "tags": ["b"]]])
        #expect(Set(a.conflicts().map(\.location)) == [["spending", "monthly"], ["spending", "tags"]])
        try a.write(["spending": ["monthly": "3000", "floor": "2000", "tags": ["b", "c"]]], at: 3)
        try a.meet(b)
        #expect(b.json()?["spending"]?["tags"] == ["b", "c"])
    }

    /// The later one by the devices' clocks, whichever Automerge would show.
    @Test(arguments: [true, false]) func theLaterValueCounts(firstIsLater: Bool) throws {
        let a = try newDocument("plans/base.json")
        try a.write(["pay": "1"], at: 1)
        let b = try a.copy()
        // More changes on one device don't make its value count.
        try a.write(["pay": "2"], at: 2)
        try a.write(["pay": "3"], at: 3)
        try a.write(["pay": "4"], at: firstIsLater ? 9 : 4)
        try b.write(["pay": "5"], at: 5)
        try a.meet(b)
        #expect(a.json() == ["pay": firstIsLater ? "4" : "5"])
        // Something newer elsewhere in the file changes nothing.
        try (firstIsLater ? b : a).write(["pay": try #require(a.json()?["pay"]), "note": "x"], at: 20)
        try a.meet(b)
        #expect(a.json()?["pay"] == (firstIsLater ? "4" : "5"))
        #expect(a.conflicts().first?.versions.map(\.value) == (firstIsLater ? ["4", "5"] : ["5", "4"]))
    }

    /// Choosing settles a conflict, also with the value that shows already.
    @Test(arguments: ["100", "120"]) func choosingSettles(value: String) throws {
        let record: [JSONValue] = [["date": "2027-01-31", "account": "directa", "balance": "90"]]
        func valuations(_ balance: String) -> JSONValue { ["valuations": [["date": "2027-01-31", "account": "directa", "balance": .string(balance)]]] }
        let a = try newDocument("history/2027/2027-01.json")
        try a.write(["valuations": .array(record)], at: 1)
        let b = try a.copy()
        try a.write(valuations("100"), at: 2)
        try b.write(valuations("120"), at: 3)
        try a.meet(b)
        let conflict = try #require(a.conflicts().first)
        #expect(conflict.location == ["valuations", "2027-01-31|directa", "balance"])
        try a.settle(conflict.location, to: .string(value))
        a.document.commitWith(message: nil, timestamp: Date(timeIntervalSince1970: 4))
        try a.meet(b)
        #expect(b.json() == valuations(value))
        #expect(b.conflicts().isEmpty)

        // An edit another device made before the choice doesn't undo it.
        let late = try newDocument(a.path)
        try late.write(valuations("130"), at: 3.5)
        try a.meet(late)
        #expect(a.json() == valuations(value))
    }

    /// Also when each device added the record itself.
    @Test(arguments: ["100", "120"]) func choosingSettlesARecordAddedTwice(value: String) throws {
        func valuations(_ balance: String) -> JSONValue { ["valuations": [["date": "2027-01-31", "account": "directa", "balance": .string(balance)]]] }
        let a = try newDocument("history/2027/2027-01.json"), b = try newDocument(a.path), late = try newDocument(a.path)
        try a.write(valuations("100"), at: 2)
        try b.write(valuations("120"), at: 3)
        try a.meet(b)
        try b.settle(["valuations", "2027-01-31|directa", "balance"], to: .string(value))
        b.document.commitWith(message: nil, timestamp: Date(timeIntervalSince1970: 5))
        try late.write(valuations("130"), at: 4)
        try b.meet(late)
        try a.meet(b)
        #expect(a.json() == valuations(value))
    }

    /// Random edits to records that three devices add on their own.
    @Test(arguments: 0..<30) func recordEditsConverge(seed: Int) throws {
        var random = HouseholdRandom(seed: UInt64(seed))
        let devices = try (0..<3).map { _ in try newDocument("history/2027/2027-01.json") }
        for time in 1..<25 {
            let device = devices.randomElement(using: &random)!
            var records = device.json()?["valuations"]?.arrayValue ?? []
            let account = ["a", "b"].randomElement(using: &random)!
            var record: [String: JSONValue] = ["date": "2027-01-31", "account": .string(account)]
            if let index = records.firstIndex(where: { $0["account"]?.stringValue == account }), case .object(let there) = records.remove(at: index) {
                record = there
            }
            switch Int.random(in: 0..<6, using: &random) {
            case 0: record = [:]
            case 1: record["positions"] = [["instrument": "vwce", "quantity": .number(Decimal(Int.random(in: 1..<9, using: &random)))]]
            case 2: record["note"] = record["note"] == nil ? "n" : nil
            default: record["balance"] = .string("\(Int.random(in: 0..<4, using: &random))")
            }
            if !record.isEmpty { records.append(.object(record)) }
            records.sort { ($0["account"]?.stringValue ?? "") < ($1["account"]?.stringValue ?? "") }
            try device.write(records.isEmpty ? [:] : ["valuations": .array(records)], at: Double(time))
            if Bool.random(using: &random) { try device.document.merge(other: devices.randomElement(using: &random)!.copy().document) }
        }
        for a in devices { for b in devices where a.document !== b.document { try a.document.merge(other: b.document) } }
        for a in devices { for b in devices where a.document !== b.document { try a.meet(b) } }
    }

    @Test func choosingSettlesInsideAPlansLists() throws {
        func plan(_ pay: JSONValue) -> JSONValue { ["work": [["name": "First", "netIncome": "1"], ["name": "Second", "netIncome": pay]]] }
        let document = try merged("plans/base.json", plan("40"), plan("42"), plan("45"))
        let conflict = try #require(document.conflicts().first)
        try document.settle(conflict.location, to: "50")
        #expect(document.json() == plan("50"))
        #expect(document.conflicts().isEmpty)
        // A place that's gone.
        try document.settle(["work", "7", "netIncome"], to: "1")
        #expect(document.json() == plan("50"))
    }

    @Test func keepingADeletedRecordSettlesIt() throws {
        let item: JSONValue = ["id": "food", "name": "Food"], edited: JSONValue = ["id": "food", "name": "Meals"]
        let document = try merged("library.json", ["categories": [item]], ["categories": []], ["categories": [edited]])
        let conflict = try #require(document.conflicts().first)
        try document.settleKept(conflict.location)
        #expect(document.json() == ["categories": [edited]])
        #expect(document.conflicts().isEmpty)
    }

    /// What the person confirmed a line to be beats a later suggestion.
    @Test(arguments: [true, false]) func aConfirmedLineBeatsASuggestion(isInBothFiles: Bool) throws {
        func line(_ fields: [String: JSONValue]) -> JSONValue {
            ["lines": [.object(["date": "2027-01-02", "account": "conto", "id": "a", "amount": "-5"].merging(fields) { $1 })]]
        }
        let a = try newDocument("history/2027/2027-01.json")
        let b = isInBothFiles ? try newDocument(a.path) : a
        try a.write(line(["class": "spending", "category": "shopping"]), at: 1)
        let c = isInBothFiles ? b : try a.copy()
        try a.write(line(["class": "spending", "category": "groceries", "confirmed": true]), at: 2)
        try c.write(line(["class": "spending", "category": "transport"]), at: 3)
        try a.meet(c)
        #expect(c.json() == line(["class": "spending", "category": "groceries", "confirmed": true]))
    }

    @Test func editsToDifferentFieldsOfOneRecordMerge() throws {
        let path = "history/2027/2027-01.json"
        let a = try newDocument(path)
        try a.update(to: ["valuations": [["date": "2027-01-31", "account": "directa", "balance": "100"]]])
        let b = try a.copy()
        try a.update(to: ["valuations": [["date": "2027-01-31", "account": "directa", "balance": "150"]]])
        try b.update(to: ["valuations": [["date": "2027-01-31", "account": "directa", "balance": "100", "note": "bonus"]]])
        try a.document.merge(other: b.document)
        let valuation = try #require(a.json()?["valuations"]?.arrayValue?.first)
        #expect(valuation["balance"] == "150")
        #expect(valuation["note"] == "bonus")
    }

    @Test func listsKeepTheirOrderAndChangeOnlyWhatDiffers() throws {
        let path = "accounts/directa.json"
        let document = try newDocument(path)
        try document.update(to: ["id": "directa", "tags": ["a", "b", "c"]])
        try document.update(to: ["id": "directa", "tags": ["a", "x", "c", "d"]])
        #expect(document.json()?["tags"] == ["a", "x", "c", "d"])
    }

    /// Spending categories in library.json: a list the person orders, whose
    /// items have an `id`.
    @Test func categoriesMergeByID() throws {
        let path = "library.json"
        let a = try newDocument(path)
        try a.update(to: ["categories": [["id": "food", "name": "Food"], ["id": "rent", "name": "Rent"]]])
        let b = try a.copy()
        try a.update(to: ["categories": [["id": "food", "name": "Groceries"], ["id": "rent", "name": "Rent"],
                                         ["id": "travel", "name": "Travel"]]])
        try b.update(to: ["categories": [["id": "food", "name": "Food", "color": "green"], ["id": "rent", "name": "Rent"],
                                         ["id": "travel", "name": "Trips"], ["id": "gifts", "name": "Gifts"]]])
        try a.document.merge(other: b.document)
        try b.document.merge(other: a.document)
        let categories = try #require(a.json()?["categories"]?.arrayValue)
        #expect(a.json() == b.json())
        #expect(categories.compactMap { $0["id"]?.stringValue } .sorted() == ["food", "gifts", "rent", "travel"])
        let food = try #require(categories.first { $0["id"] == "food" })
        #expect(food["name"] == "Groceries")
        #expect(food["color"] == "green")
    }

    /// Two copies of `json`, each changed at the same time, merged both ways.
    private func merged(_ path: String, _ json: JSONValue, _ first: JSONValue, _ second: JSONValue) throws -> LibraryDocument {
        let a = try newDocument(path)
        try a.update(to: json)
        let b = try a.copy()
        try a.update(to: first)
        try b.update(to: second)
        #expect(a.json() == first)
        #expect(b.json() == second)
        try a.document.merge(other: b.document)
        try b.document.merge(other: a.document)
        #expect(a.json() == b.json())
        #expect(a.conflicts() == b.conflicts())
        return a
    }

    /// A plan's jobs, pensions and events have no `id`. Both pays would count.
    @Test func aJobEditedOnTwoDevicesStaysOneJob() throws {
        func plan(_ pay: JSONValue, until: JSONValue = "2028-12-31") -> JSONValue {
            ["work": [["from": "2026-01-01", "name": "Employee", "netIncome": pay, "until": until],
                      ["from": "2029-01-01", "name": "Self-employed", "netIncome": "48000"]]]
        }
        let document = try merged("plans/base.json", plan("40000"), plan("42000"), plan("45000", until: "2027-12-31"))
        let jobs = try #require(document.json()?["work"]?.arrayValue)
        #expect(jobs.count == 2)
        #expect(jobs[0]["until"] == "2027-12-31")
        let conflict = try #require(document.conflicts().first)
        #expect(document.conflicts().count == 1)
        #expect(conflict.location == ["work", "0", "netIncome"])
        #expect(Set([conflict.shown] + conflict.hidden) == ["42000", "45000"])
    }

    /// Whatever kind of object it is, and also inside a record.
    @Test(arguments: [
        ("history/2027/2027-01.json", "valuations", ["date": "2027-01-31", "account": "directa", "balance": "100"], "balance"),
        ("plans/base.json", "events", ["age": 62, "name": "Inheritance", "amount": "100"], "amount"),
        ("library.json", "categories", ["id": "food", "name": "Food"], "name"),
    ] as [(String, String, [String: JSONValue], String)])
    func anEditOutlivesADeletion(path: String, list: String, item: [String: JSONValue], field: String) throws {
        var edited = item
        edited[field] = "200"
        let document = try merged(path, ["x": "y", list: [.object(item)]], ["x": "y"], ["x": "y", list: [.object(edited)]])
        #expect(document.json() == ["x": "y", list: [.object(edited)]])
        let conflict = try #require(document.conflicts().first)
        #expect(document.conflicts().count == 1)
        #expect(conflict.wasDeleted)

        // An edit elsewhere in the file settles nothing; deleting it again does.
        try document.update(to: ["x": "z", list: [.object(edited)]])
        #expect(document.conflicts().count == 1)
        try document.update(to: ["x": "z"])
        #expect(document.json() == ["x": "z"])
        #expect(document.conflicts().isEmpty)
        // And it can come back as it was.
        try document.update(to: ["x": "z", list: [.object(edited)]])
        #expect(document.json() == ["x": "z", list: [.object(edited)]])
        #expect(document.conflicts().isEmpty)
    }

    @Test func anEditKeepsARecordThatWasDeletedMeanwhile() throws {
        let path = "history/2027/2027-01.json"
        let item: JSONValue = ["date": "2027-01-31", "account": "directa", "balance": "100"]
        let edited: JSONValue = ["date": "2027-01-31", "account": "directa", "balance": "200"]
        let document = try merged(path, ["valuations": [item]], [:], ["valuations": [edited]])
        // Back to what it held when it was deleted: it's still there.
        try document.update(to: ["valuations": [item]])
        #expect(document.json() == ["valuations": [item]])
        #expect(document.conflicts().isEmpty)
    }

    /// Deleting the last event leaves the list out of the file.
    @Test func anEventAddedWhileTheLastOneIsDeletedStays() throws {
        let first: JSONValue = ["name": "New car", "year": 2031], second: JSONValue = ["name": "Boat", "year": 2035]
        let document = try merged("plans/base.json", ["events": [first]], [:], ["events": [first, second]])
        #expect(document.json() == ["events": [second]])
        try document.update(to: ["events": []])
        #expect(document.json() == ["events": []])
        try document.update(to: [:])
        #expect(document.json() == [:])
    }

    @Test func aDeletionOnBothDevicesIsADeletion() throws {
        let item: JSONValue = ["id": "food", "name": "Food"], rent: JSONValue = ["id": "rent", "name": "Rent"]
        let document = try merged("library.json", ["categories": [item, rent]], ["categories": [rent]], ["categories": [rent]])
        #expect(document.json() == ["categories": [rent]])
        #expect(document.conflicts().isEmpty)
    }

    @Test func aCategoryRenamedOnTwoDevicesIsAConflict() throws {
        func categories(_ name: JSONValue) -> JSONValue { ["categories": [["id": "rent", "name": "Rent"], ["id": "food", "name": name]]] }
        let document = try merged("library.json", categories("Food"), categories("Groceries"), categories("Eating"))
        #expect(document.conflicts().map(\.location) == [["categories", "food", "name"]])
    }

    /// Saving something else in the file must not settle a conflict that
    /// nobody has looked at.
    @Test func aConflictStaysUntilItsValueIsWritten() throws {
        let document = try merged("accounts/directa.json", ["name": "A", "notes": "n"], ["name": "B", "notes": "n"], ["name": "C", "notes": "n"])
        let shown = try #require(document.json()?["name"])
        try document.update(to: ["name": shown, "notes": "m"])
        #expect(document.conflicts().count == 1)
        try document.update(to: ["name": "D", "notes": "m"])
        #expect(document.conflicts().isEmpty)
    }

    /// Random edits to a list, on two devices at once: each shows what it
    /// wrote, and both end up with the same.
    @Test(arguments: 0..<40) func listEditsConverge(seed: Int) throws {
        var random = HouseholdRandom(seed: UInt64(seed))
        func item() -> JSONValue {
            ["name": .string(["a", "b", "c", "d"].randomElement(using: &random)!), "year": .number(Decimal(Int.random(in: 0..<4, using: &random))),
             "amount": .number(Decimal(Int.random(in: 0..<4, using: &random)))]
        }
        func edited(_ items: [JSONValue]) -> [JSONValue] {
            var items = items
            for _ in 0..<Int.random(in: 1...3, using: &random) {
                let index = Int.random(in: 0...items.count, using: &random)
                switch Int.random(in: 0..<3, using: &random) {
                case 0: items.insert(item(), at: index)
                case 1: if index < items.count { items.remove(at: index) }
                default: if index < items.count { items[index] = item() }
                }
            }
            return items
        }
        var items = (0..<4).map { _ in item() }
        let a = try newDocument("plans/base.json")
        try a.update(to: ["events": .array(items)])
        let b = try a.copy()
        for _ in 0..<6 {
            for document in [a, b] {
                let wanted: JSONValue = ["events": .array(edited(items))]
                try document.update(to: wanted)
                #expect(document.json() == wanted)
            }
            try a.document.merge(other: b.document)
            try b.document.merge(other: a.document)
            #expect(a.json() == b.json())
            items = a.json()?["events"]?.arrayValue ?? []
        }
    }

    // MARK: Merging a file that is behind

    private func merge(_ base: JSONValue, _ theirs: JSONValue, _ current: JSONValue) -> JSONValue? {
        JSONMerge.merge(base: base, theirs: theirs, current: current, shape: .plain)
    }

    @Test func listsMergeElementByElement() {
        func job(_ name: String, _ pay: Int) -> JSONValue { ["name": .string(name), "pay": .number(Decimal(pay))] }
        let base: JSONValue = [job("a", 1), job("b", 1), job("c", 1)]
        // A change here and one there.
        #expect(merge(base, [job("a", 2), job("b", 1), job("c", 1)], [job("a", 1), job("b", 1), job("c", 3)])
            == [job("a", 2), job("b", 1), job("c", 3)])
        // Both added one.
        #expect(merge(base, [job("a", 1), job("x", 1), job("b", 1), job("c", 1)], [job("a", 1), job("b", 1), job("c", 1), job("y", 1)])
            == [job("a", 1), job("x", 1), job("b", 1), job("c", 1), job("y", 1)])
        // Deleted here; there it was left alone, or edited.
        #expect(merge(base, [job("b", 1), job("c", 1)], [job("a", 1), job("b", 1), job("c", 2)]) == [job("b", 1), job("c", 2)])
        #expect(merge(base, [job("b", 1), job("c", 1)], [job("a", 5), job("b", 1), job("c", 1)]) == [job("a", 5), job("b", 1), job("c", 1)])
        // Edited here, deleted there.
        #expect(merge(base, [job("a", 1), job("b", 7), job("c", 1)], [job("a", 1), job("c", 1)]) == [job("a", 1), job("b", 7), job("c", 1)])
    }

    @Test func numbersStayExact() throws {
        let document = try newDocument("plans/base.json")
        let json: JSONValue = ["endAge": 95, "share": .number(Decimal(string: "0.035")!), "big": 12_345_678_901]
        try document.update(to: json)
        #expect(document.json() == json)
    }

    /// A lost change made on both devices to the same value isn't worth
    /// showing.
    @Test func theSameEditOnTwoDevicesIsNoConflict() throws {
        let a = try newDocument("accounts/directa.json")
        try a.update(to: ["id": "directa", "name": "Directa"])
        let b = try a.copy()
        try a.update(to: ["id": "directa", "name": "Directa SIM"])
        try b.update(to: ["id": "directa", "name": "Directa SIM"])
        try a.document.merge(other: b.document)
        #expect(a.conflicts().isEmpty)
    }
}
