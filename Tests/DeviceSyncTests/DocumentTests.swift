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

    /// The same record added on two devices: one wins whole, and the other is
    /// listed as a conflict.
    @Test func theSameRecordAddedTwiceIsAConflict() throws {
        let path = "history/2027/2027-01.json"
        let a = try newDocument(path)
        let b = try newDocument(path)
        try a.update(to: ["prices": [["date": "2027-01-02", "instrument": "vwce", "price": "120"]]])
        try b.update(to: ["prices": [["date": "2027-01-02", "instrument": "vwce", "price": "125"]]])
        try a.document.merge(other: b.document)
        try b.document.merge(other: a.document)
        #expect(a.json() == b.json())
        #expect(try #require(a.json()?["prices"]?.arrayValue).count == 1)
        let conflict = try #require(a.conflicts().first)
        #expect(conflict.location == ["prices", "2027-01-02|vwce"])
        #expect(conflict.hidden.count == 1)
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
