import Automerge
import Crypto
import Foundation
import Model
import SyncKit

/// One library file in its Automerge document, the entity `file:<path>`
/// (docs/SYNC.md, "What syncs").
///
/// The root holds the file's JSON object under `file`. Objects are maps,
/// lists are lists, strings, booleans and null are themselves, and numbers
/// are `F64`. Money and dates are strings in the files already, so they stay
/// exact. Lists of keyed records are maps (``DocumentShape``).
struct LibraryDocument {
    let path: String
    let document: Document
    let shape: DocumentShape

    static let kind = "file"
    static let fileKey = "file"
    /// Changed when a deleted file comes back, so that it does even with the
    /// contents it had.
    static let restoredKey = "restored"

    init(path: String, document: Document) {
        self.path = path
        self.document = document
        shape = .of(path)
    }

    /// The file's entity. `nil` for a path that isn't a library file.
    static func entity(_ path: String) -> EntityID? {
        LibraryFile(path: path) == nil ? nil : EntityID(kind: kind, name: path)
    }

    /// The change every copy of a file's document starts from, so that every
    /// copy shares the containers it makes.
    static func genesis(_ id: EntityID) -> Genesis? {
        guard id.kind == kind else { return nil }
        let shape = DocumentShape.of(id.name)
        return Genesis(shape.genesisName) { document in
            let file = try document.putObject(obj: .ROOT, key: fileKey, ty: .Map)
            for name in shape.genesis { _ = try document.putObject(obj: file, key: name, ty: .Map) }
        }
    }

    /// `json` as a document would give it back: records sorted and without
    /// doubles, empty record lists left out.
    static func normalized(_ json: JSONValue?, path: String) throws -> JSONValue? {
        guard let json else { return nil }
        guard let genesis = entity(path).flatMap(genesis) else { return json }
        let scratch = LibraryDocument(path: path, document: try genesis.document())
        try scratch.update(to: json)
        return scratch.json()
    }

    // MARK: Reading

    /// The file's JSON.
    func json() -> JSONValue? {
        guard case .Object(let file, .Map)? = try? document.get(obj: .ROOT, key: Self.fileKey) else { return nil }
        return Self.withoutDuplicateIDs(.object(renderMap(file, records: shape.records)))
    }

    private func renderMap(_ object: ObjId, records: [String: RecordRule]) -> [String: JSONValue] {
        var result: [String: JSONValue] = [:]
        for (key, value) in (try? document.mapEntries(obj: object)) ?? [] {
            if let rule = records[key], case .Object(let map, .Map) = value {
                let rendered = renderRecords(map, rule: rule)
                if !rendered.isEmpty { result[key] = .array(rendered) }
            } else {
                result[key] = render(value)
            }
        }
        return result
    }

    private func renderRecords(_ map: ObjId, rule: RecordRule) -> [JSONValue] {
        let entries = ((try? document.mapEntries(obj: map)) ?? []).compactMap { key, value -> (String, JSONValue)? in
            guard case .Object(let record, .Map) = value else { return nil }
            return (key, .object(renderMap(record, records: rule.nested)))
        }
        return entries.sorted { Self.sortKey($0.0, $0.1, rule).lexicographicallyPrecedes(Self.sortKey($1.0, $1.1, rule)) }.map(\.1)
    }

    /// Records sort by their key fields in order (date first), like the
    /// files; records without a key come last.
    private static func sortKey(_ key: String, _ record: JSONValue, _ rule: RecordRule) -> [String] {
        guard !key.hasPrefix("~") else { return ["\u{10FFFF}", key] }
        return rule.keyFields.map { record[$0].flatMap(keyText) ?? "" }
    }

    private func render(_ value: Value) -> JSONValue {
        switch value {
        case .Object(let object, .Map): .object(renderMap(object, records: [:]))
        case .Object(let object, .List): .array(((try? document.values(obj: object)) ?? []).map(render))
        case .Object(let object, .Text): .string((try? document.text(obj: object)) ?? "")
        case .Scalar(let scalar): Self.render(scalar)
        }
    }

    private static func render(_ scalar: ScalarValue) -> JSONValue {
        switch scalar {
        case .String(let text): .string(text)
        case .Int(let number): .number(Decimal(number))
        case .Uint(let number): .number(Decimal(number))
        case .Counter(let number): .number(Decimal(number))
        case .F64(let number):
            if number == number.rounded(), abs(number) < 9_007_199_254_740_992 { .number(Decimal(Int64(number))) }
            else { Decimal(string: "\(number)", locale: Locale(identifier: "en_US_POSIX")).map(JSONValue.number) ?? .null }
        case .Boolean(let flag): .bool(flag)
        case .Null, .Bytes, .Timestamp, .Unknown: .null
        }
    }

    static func keyText(_ value: JSONValue) -> String? {
        switch value {
        case .string(let text): text
        case .number(let number): "\(number)"
        default: nil
        }
    }

    /// The key a record is filed under: its key fields joined by `|`, or for
    /// a record without them, `~` and a hash of its contents.
    static func recordKey(_ record: JSONValue, _ rule: RecordRule) -> String {
        var parts: [String] = []
        for field in rule.keyFields {
            guard let text = record[field].flatMap(keyText) else {
                let digest = SHA256.hash(data: Data(String(describing: canonical(record)).utf8))
                return "~" + digest.prefix(12).map { String(format: "%02x", $0) }.joined()
            }
            parts.append(text)
        }
        return parts.joined(separator: "|")
    }

    /// A stable text of a value, for hashing a record without a key.
    private static func canonical(_ value: JSONValue) -> String {
        switch value {
        case .null: "null"
        case .bool(let flag): flag ? "true" : "false"
        case .number(let number): "\(number)"
        case .string(let text): "\"\(text)\""
        case .array(let items): "[" + items.map(canonical).joined(separator: ",") + "]"
        case .object(let members): "{" + members.keys.sorted().map { "\"\($0)\":" + canonical(members[$0]!) }.joined(separator: ",") + "}"
        }
    }

    // MARK: Writing

    /// Makes the document hold `json`, changing only what differs.
    func update(to json: JSONValue) throws {
        guard case .object(let members) = json else { throw LibraryFormatError(path: path) }
        let file: ObjId
        if case .Object(let existing, .Map)? = try document.get(obj: .ROOT, key: Self.fileKey) {
            file = existing
        } else {
            file = try document.putObject(obj: .ROOT, key: Self.fileKey, ty: .Map)
        }
        try reconcileMap(file, members, records: shape.records)
    }

    private func reconcileMap(_ object: ObjId, _ members: [String: JSONValue], records: [String: RecordRule]) throws {
        for key in document.keys(obj: object) where members[key] == nil {
            // An empty record list is left out of the file, so keep its map.
            if records[key] != nil, case .Object(_, .Map)? = try document.get(obj: object, key: key) { try clearMap(object, key); continue }
            try document.delete(obj: object, key: key)
        }
        for (key, value) in members.sorted(by: { $0.key < $1.key }) {
            if let rule = records[key], case .array(let items) = value {
                let map = try container(object, key, .Map)
                try reconcileRecords(map, items, rule: rule)
            } else {
                try reconcile(object, key, value, records: [:])
            }
        }
    }

    private func clearMap(_ object: ObjId, _ key: String) throws {
        guard case .Object(let map, .Map)? = try document.get(obj: object, key: key) else { return }
        for inner in document.keys(obj: map) { try document.delete(obj: map, key: inner) }
    }

    private func reconcileRecords(_ map: ObjId, _ items: [JSONValue], rule: RecordRule) throws {
        var desired: [String: JSONValue] = [:]
        // When two records have the same key, the later one counts, as when
        // the library loads.
        for item in items { desired[Self.recordKey(item, rule)] = item }
        for key in document.keys(obj: map) where desired[key] == nil { try document.delete(obj: map, key: key) }
        for (key, record) in desired.sorted(by: { $0.key < $1.key }) {
            try reconcile(map, key, record, records: rule.nested)
        }
    }

    /// The map or list at `key`, made new if something else is there. When
    /// two devices made one at once, the one every device shows.
    private func container(_ object: ObjId, _ key: String, _ type: ObjType) throws -> ObjId {
        if case .Object(let existing, let existingType)? = try document.get(obj: object, key: key), existingType == type { return existing }
        return try document.putObject(obj: object, key: key, ty: type)
    }

    private func reconcile(_ object: ObjId, _ key: String, _ value: JSONValue, records: [String: RecordRule]) throws {
        switch value {
        case .object(let members):
            try reconcileMap(try container(object, key, .Map), members, records: records)
        case .array(let items):
            try reconcileList(try container(object, key, .List), items)
        default:
            let scalar = Self.scalar(value)
            let all = try document.getAll(obj: object, key: key)
            if all.count == 1, case .Scalar(let current)? = all.first, Self.render(current) == value { return }
            try document.put(obj: object, key: key, value: scalar)
        }
    }

    /// Keeps the elements both lists have in the same order and replaces the
    /// rest. An object with an `id`, such as a category in `library.json`,
    /// is the same element whatever else changed in it, and is changed in
    /// place, so edits to its fields on two devices merge.
    private func reconcileList(_ list: ObjId, _ items: [JSONValue]) throws {
        let current = try document.values(obj: list).map(render)
        guard current != items else { return }
        let kept = Self.commonSubsequence(current.map(Self.listIdentity), items.map(Self.listIdentity))
        var index: UInt64 = 0, oldIndex = 0, newIndex = 0
        for (oldMatch, newMatch) in kept + [(current.count, items.count)] {
            while oldIndex < oldMatch {
                try document.delete(obj: list, index: index)
                oldIndex += 1
            }
            while newIndex < newMatch {
                try insert(items[newIndex], into: list, at: index)
                index += 1
                newIndex += 1
            }
            if oldMatch < current.count {
                if current[oldMatch] != items[newMatch], case .object(let members) = items[newMatch],
                   case .Object(let element, .Map)? = try document.get(obj: list, index: index) {
                    try reconcileMap(element, members, records: [:])
                }
                index += 1
                oldIndex += 1
                newIndex += 1
            }
        }
    }

    /// What makes two list elements the same: an object's `id`, otherwise
    /// the whole value.
    static func listIdentity(_ value: JSONValue) -> JSONValue {
        if case .object(let members) = value, let id = members["id"], case .string = id { return .object(["id": id]) }
        return .array([value])
    }

    /// Drops the later of two objects with the same `id` in every list, which
    /// two devices adding the same one at once leave behind. Every device
    /// drops the same one.
    static func withoutDuplicateIDs(_ value: JSONValue) -> JSONValue {
        switch value {
        case .object(let members):
            return .object(members.mapValues(withoutDuplicateIDs))
        case .array(let items):
            var seen = Set<String>()
            return .array(items.compactMap { item in
                if case .object(let members) = item, case .string(let id)? = members["id"] {
                    guard seen.insert(id).inserted else { return nil }
                }
                return withoutDuplicateIDs(item)
            })
        default:
            return value
        }
    }

    private func insert(_ value: JSONValue, into list: ObjId, at index: UInt64) throws {
        switch value {
        case .object(let members):
            try reconcileMap(try document.insertObject(obj: list, index: index, ty: .Map), members, records: [:])
        case .array(let items):
            try reconcileList(try document.insertObject(obj: list, index: index, ty: .List), items)
        default:
            try document.insert(obj: list, index: index, value: Self.scalar(value))
        }
    }

    /// The pairs of indexes of a longest common subsequence.
    static func commonSubsequence(_ a: [JSONValue], _ b: [JSONValue]) -> [(Int, Int)] {
        let n = a.count, m = b.count
        guard n > 0, m > 0 else { return [] }
        var lengths = Array(repeating: Array(repeating: 0, count: m + 1), count: n + 1)
        for i in stride(from: n - 1, through: 0, by: -1) {
            for j in stride(from: m - 1, through: 0, by: -1) {
                lengths[i][j] = a[i] == b[j] ? lengths[i + 1][j + 1] + 1 : max(lengths[i + 1][j], lengths[i][j + 1])
            }
        }
        var pairs: [(Int, Int)] = []
        var i = 0, j = 0
        while i < n, j < m {
            if a[i] == b[j] {
                pairs.append((i, j))
                i += 1
                j += 1
            } else if lengths[i + 1][j] >= lengths[i][j + 1] {
                i += 1
            } else {
                j += 1
            }
        }
        return pairs
    }

    static func scalar(_ value: JSONValue) -> ScalarValue {
        switch value {
        case .null: return .Null
        case .bool(let flag): return .Boolean(flag)
        case .string(let text): return .String(text)
        case .number(let number):
            return .F64(Double("\(number)") ?? NSDecimalNumber(decimal: number).doubleValue)
        case .array, .object: return .Null
        }
    }

    // MARK: Conflicts

    /// Places where devices wrote different values at once: a record added on
    /// two devices, or one field edited on both. Every device shows the same
    /// value; ``SyncConflict/hidden`` is the other.
    func conflicts() -> [SyncConflict] {
        guard case .Object(let file, .Map)? = try? document.get(obj: .ROOT, key: Self.fileKey) else { return [] }
        var found: [SyncConflict] = []
        collectConflicts(file, at: [], records: shape.records, into: &found)
        return found
    }

    /// Two devices that wrote the same value agree, so that's no conflict.
    private func note(_ all: Set<Value>, shown: Value, at location: [String], into found: inout [SyncConflict]) {
        let visible = render(shown)
        let hidden = all.filter { $0 != shown }.map(render).filter { $0 != visible }
        if !hidden.isEmpty { found.append(SyncConflict(path: path, location: location, shown: visible, hidden: hidden)) }
    }

    private func collectConflicts(_ object: ObjId, at location: [String], records: [String: RecordRule], into found: inout [SyncConflict]) {
        for key in document.keys(obj: object) {
            let all = (try? document.getAll(obj: object, key: key)) ?? []
            let shown = try? document.get(obj: object, key: key)
            if all.count > 1, let shown {
                note(all, shown: shown, at: location + [key], into: &found)
            }
            guard case .Object(let child, .Map)? = shown else { continue }
            if let rule = records[key] {
                for record in document.keys(obj: child) {
                    let recordValues = (try? document.getAll(obj: child, key: record)) ?? []
                    let shownRecord = try? document.get(obj: child, key: record)
                    if recordValues.count > 1, let shownRecord {
                        note(recordValues, shown: shownRecord, at: location + [key, record], into: &found)
                    }
                    if case .Object(let fields, .Map)? = shownRecord {
                        collectConflicts(fields, at: location + [key, record], records: rule.nested, into: &found)
                    }
                }
            } else {
                collectConflicts(child, at: location + [key], records: [:], into: &found)
            }
        }
    }
}

/// Values two devices wrote at once, of which every device shows the same
/// one. The Sync screen lists them, so nothing changes unseen.
public struct SyncConflict: Sendable, Hashable, Codable {
    /// The library file, relative to the library folder.
    public var path: String
    /// Where in the file: keys, and a record's key inside a record list.
    public var location: [String]
    /// The value every device shows.
    public var shown: JSONValue
    /// The values it hides.
    public var hidden: [JSONValue]
}

/// A library file whose JSON isn't an object.
struct LibraryFormatError: Error {
    var path: String
}
