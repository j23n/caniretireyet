import Foundation
import Model

/// What one entity holds: each key of its document, with the value as JSON
/// text (docs/RECORDS.md, "In the store").
typealias EntityFields = [String: String]

/// What a save changes in one entity.
struct EntityEdit: Sendable, Equatable {
    /// The keys to write.
    var set: EntityFields = [:]
    var removed: Set<String> = []
    /// Whether the entity is made, so what an earlier one of the same name
    /// held has to go.
    var isNew = false
}

/// A record of its own, such as an account, as fields: one for each key of its
/// JSON. A list whose items all have an `id` gets a field for each item,
/// `<key>#<id>`, and one for their order, `<key>#`. So two devices can change
/// different fields, and different items of a list.
enum RecordFields {
    private static let mark: Character = "#"

    static func fields(of record: some Encodable) throws -> EntityFields {
        guard case .object(let members) = try JSONValue(encoding: record) else { throw RecordStoreError.notAnObject }
        var fields: EntityFields = [:]
        for (key, value) in members {
            guard let ids = ids(of: value), let items = value.arrayValue else {
                fields[key] = try RecordJSON.text(of: value)
                continue
            }
            fields[key + String(mark)] = try RecordJSON.text(of: ids)
            for (id, item) in zip(ids, items) { fields[key + String(mark) + id] = try RecordJSON.text(of: item) }
        }
        return fields
    }

    static func record<Record: Decodable>(_ type: Record.Type = Record.self, from fields: EntityFields) throws -> Record {
        var members: [String: String] = [:]
        var lists: [String: [String: String]] = [:]
        for (field, text) in fields {
            guard let place = field.firstIndex(of: mark) else {
                members[field] = text
                continue
            }
            lists[String(field[..<place]), default: [:]][String(field[field.index(after: place)...])] = text
        }
        // An empty list is one text. An item that another device changed while
        // this one removed them all stays.
        for (key, items) in lists where members[key] == nil || members[key] == "[]" && items.keys.contains(where: { !$0.isEmpty }) {
            var items = items
            let order = try items.removeValue(forKey: "").map { try RecordJSON.value([String].self, from: $0) } ?? []
            // An item without a place was added or kept by another device.
            let all = order.filter { items[$0] != nil } + items.keys.filter { !order.contains($0) }.sorted()
            members[key] = "[" + all.compactMap { items[$0] }.joined(separator: ",") + "]"
        }
        let text = try members.sorted { $0.key < $1.key }.map { try RecordJSON.text(of: $0.key) + ":" + $0.value }
        return try RecordJSON.value(type, from: "{" + text.joined(separator: ",") + "}")
    }

    /// The IDs of a list's items, when each has one of its own.
    private static func ids(of value: JSONValue) -> [String]? {
        guard let items = value.arrayValue, !items.isEmpty else { return nil }
        let ids = items.compactMap { $0["id"]?.stringValue }
        return ids.count == items.count && Set(ids).count == ids.count && !ids.contains("") ? ids : nil
    }
}

enum RecordJSON {
    static func text(of value: some Encodable) throws -> String {
        let encoder = JSONEncoder()
        // The same value is the same text on every device.
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        return String(decoding: try encoder.encode(value), as: UTF8.self)
    }

    static func value<Value: Decodable>(_ type: Value.Type = Value.self, from text: String) throws -> Value {
        try JSONDecoder().decode(type, from: Data(text.utf8))
    }
}
