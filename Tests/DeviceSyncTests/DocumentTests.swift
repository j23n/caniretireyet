import Automerge
import Foundation
import Model
import Storage
import Testing
import TestSupport
@testable import DeviceSync

/// The JSON without empty lists and objects, which a document leaves out
/// of a record list.
func normalized(_ value: JSONValue) -> JSONValue {
    switch value {
    case .object(let members):
        var result: [String: JSONValue] = [:]
        for (key, member) in members {
            if case .array(let items) = member, items.isEmpty { continue }
            result[key] = normalized(member)
        }
        return .object(result)
    case .array(let items): return .array(items.map(normalized))
    default: return value
    }
}

func sortedRecords(_ value: JSONValue, _ path: String) -> JSONValue {
    let shape = DocumentShape.of(path)
    guard case .object(var members) = normalized(value) else { return value }
    for (name, rule) in shape.records {
        guard case .array(let items)? = members[name] else { continue }
        members[name] = .array(items.sorted { LibraryDocument.recordKey($0, rule) < LibraryDocument.recordKey($1, rule) })
    }
    return .object(members)
}

@Suite struct DocumentTests {
    @Test func everyExampleFileComesBackTheSame() throws {
        for path in Fixtures.allJSONFiles where LibraryFile(path: path) != nil {
            let json = try CanonicalJSON.parse(Fixtures.data(for: path))
            let document = try LibraryDocument(path: path, device: UUID().uuidString.lowercased())
            try document.update(to: json, at: Date())
            let reopened = try LibraryDocument(path: path, bytes: document.save(), device: UUID().uuidString.lowercased())
            let back = try #require(reopened.json())
            #expect(sortedRecords(back, path) == sortedRecords(json, path), "\(path)")
        }
    }

    @Test func writingTheSameJSONChangesNothing() throws {
        let path = "history/2026/2026-09.json"
        let json = try CanonicalJSON.parse(Fixtures.data(for: path))
        let document = try LibraryDocument(path: path, device: UUID().uuidString.lowercased())
        #expect(try document.update(to: json, at: Date()))
        #expect(try !document.update(to: json, at: Date()))
    }

    @Test func genesisIsTheSameOnEveryDevice() throws {
        let path = "history/2027/2027-01.json"
        let first = try LibraryDocument(path: path, device: UUID().uuidString.lowercased())
        let second = try LibraryDocument(path: path, device: UUID().uuidString.lowercased())
        #expect(first.heads == second.heads)
    }

    /// Two devices that create the same month offline both keep their records.
    @Test func recordsAddedOnTwoDevicesBothCount() throws {
        let path = "history/2027/2027-01.json"
        let a = try LibraryDocument(path: path, device: UUID().uuidString.lowercased())
        let b = try LibraryDocument(path: path, device: UUID().uuidString.lowercased())
        try a.update(to: ["month": "2027-01", "prices": [["date": "2027-01-02", "instrument": "vwce", "price": "120", "currency": "EUR"]]], at: Date())
        try b.update(to: ["month": "2027-01", "prices": [["date": "2027-01-03", "instrument": "vwce", "price": "121", "currency": "EUR"]]], at: Date())
        try a.document.merge(other: b.document)
        let prices = try #require(a.json()?["prices"]?.arrayValue)
        #expect(prices.count == 2)
        #expect(a.conflicts().isEmpty)
    }

    /// The same record added on two devices: one wins whole, and the other is
    /// listed as a conflict.
    @Test func theSameRecordAddedTwiceIsAConflict() throws {
        let path = "history/2027/2027-01.json"
        let a = try LibraryDocument(path: path, device: UUID().uuidString.lowercased())
        let b = try LibraryDocument(path: path, device: UUID().uuidString.lowercased())
        try a.update(to: ["prices": [["date": "2027-01-02", "instrument": "vwce", "price": "120"]]], at: Date())
        try b.update(to: ["prices": [["date": "2027-01-02", "instrument": "vwce", "price": "125"]]], at: Date())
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
        let a = try LibraryDocument(path: path, device: UUID().uuidString.lowercased())
        try a.update(to: ["valuations": [["date": "2027-01-31", "account": "directa", "balance": "100"]]], at: Date())
        let b = try LibraryDocument(path: path, bytes: a.save(), device: UUID().uuidString.lowercased())
        try a.update(to: ["valuations": [["date": "2027-01-31", "account": "directa", "balance": "150"]]], at: Date())
        try b.update(to: ["valuations": [["date": "2027-01-31", "account": "directa", "balance": "100", "note": "bonus"]]], at: Date())
        try a.document.merge(other: b.document)
        let valuation = try #require(a.json()?["valuations"]?.arrayValue?.first)
        #expect(valuation["balance"] == "150")
        #expect(valuation["note"] == "bonus")
    }

    @Test func listsKeepTheirOrderAndChangeOnlyWhatDiffers() throws {
        let path = "accounts/directa.json"
        let document = try LibraryDocument(path: path, device: UUID().uuidString.lowercased())
        try document.update(to: ["id": "directa", "tags": ["a", "b", "c"]], at: Date())
        try document.update(to: ["id": "directa", "tags": ["a", "x", "c", "d"]], at: Date())
        #expect(document.json()?["tags"] == ["a", "x", "c", "d"])
    }

    /// Spending categories in library.json: a list the person orders, whose
    /// items have an `id`.
    @Test func categoriesMergeByID() throws {
        let path = "library.json"
        let a = try LibraryDocument(path: path, device: UUID().uuidString.lowercased())
        try a.update(to: ["categories": [["id": "food", "name": "Food"], ["id": "rent", "name": "Rent"]]], at: Date())
        let b = try LibraryDocument(path: path, bytes: a.save(), device: UUID().uuidString.lowercased())
        try a.update(to: ["categories": [["id": "food", "name": "Groceries"], ["id": "rent", "name": "Rent"],
                                         ["id": "travel", "name": "Travel"]]], at: Date())
        try b.update(to: ["categories": [["id": "food", "name": "Food", "color": "green"], ["id": "rent", "name": "Rent"],
                                         ["id": "travel", "name": "Trips"], ["id": "gifts", "name": "Gifts"]]], at: Date())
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
        let document = try LibraryDocument(path: "plans/base.json", device: UUID().uuidString.lowercased())
        let json: JSONValue = ["endAge": 95, "share": .number(Decimal(string: "0.035")!), "big": 12_345_678_901]
        try document.update(to: json, at: Date())
        #expect(document.json() == json)
    }

    @Test func aDeletedFileHasNoJSON() throws {
        let document = try LibraryDocument(path: "accounts/old.json", device: UUID().uuidString.lowercased())
        try document.update(to: ["id": "old"], at: Date())
        try document.update(to: nil, at: Date())
        #expect(document.json() == nil)
        try document.update(to: ["id": "old", "name": "Back"], at: Date())
        #expect(document.json()?["name"] == "Back")
    }
}
