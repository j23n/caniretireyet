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
///
/// Deleting an object marks it instead of taking it out, so an edit that
/// another device made to it at the same time isn't lost: the mark holds a
/// hash of what was deleted, and an object that holds something else is there.
struct LibraryDocument {
    let path: String
    let document: Document
    let shape: DocumentShape

    static let kind = "file"
    static let fileKey = "file"
    /// Changed when a deleted file comes back, so that it does even with the
    /// contents it had.
    static let restoredKey = "restored"
    /// In a deleted object: the hash of its contents when it was deleted.
    static let deletedKey = "sync:deleted"
    /// Beside a list that isn't in the file: this and the list's key. The list
    /// is there again once another device adds something to it.
    static let absentPrefix = "sync:absent:"

    private static func isMark(_ key: String) -> Bool { key == deletedKey || key.hasPrefix(absentPrefix) }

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

    /// An object, unless it's deleted.
    private func renderObject(_ object: ObjId, records: [String: RecordRule]) -> [String: JSONValue]? {
        let members = renderMap(object, records: records)
        return isDeleted(object, members) ? nil : members
    }

    private func isDeleted(_ object: ObjId, _ members: [String: JSONValue]) -> Bool {
        let marks = (try? document.getAll(obj: object, key: Self.deletedKey)) ?? []
        return !marks.isEmpty && marks.contains(.Scalar(.String(Self.hash(.object(members)))))
    }

    private func renderMap(_ object: ObjId, records: [String: RecordRule]) -> [String: JSONValue] {
        var result: [String: JSONValue] = [:]
        let entries = (try? document.mapEntries(obj: object)) ?? []
        for (key, value) in entries where !Self.isMark(key) {
            switch value {
            case .Object(let map, .Map):
                if let rule = records[key] {
                    let rendered = renderRecords(map, rule: rule)
                    if !rendered.isEmpty { result[key] = .array(rendered) }
                } else if let members = renderObject(map, records: [:]) {
                    result[key] = .object(members)
                }
            case .Object(let list, .List):
                let items = renderList(list).map(\.value)
                if items.isEmpty, entries.contains(where: { $0.0 == Self.absentPrefix + key }) { continue }
                result[key] = .array(items)
            default:
                result[key] = render(value)
            }
        }
        return result
    }

    /// A list's elements that aren't deleted, and where they are in it.
    private func renderList(_ list: ObjId) -> [(index: UInt64, value: JSONValue)] {
        ((try? document.values(obj: list)) ?? []).enumerated().compactMap { index, value in
            guard case .Object(let element, .Map) = value else { return (UInt64(index), render(value)) }
            return renderObject(element, records: [:]).map { (UInt64(index), .object($0)) }
        }
    }

    private func renderRecords(_ map: ObjId, rule: RecordRule) -> [JSONValue] {
        let entries = ((try? document.mapEntries(obj: map)) ?? []).compactMap { key, value -> (String, JSONValue)? in
            guard case .Object(let record, .Map) = value, let members = renderObject(record, records: rule.nested) else { return nil }
            return (key, .object(members))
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
        case .Object(let object, .List): .array(renderList(object).map(\.value))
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
                return "~" + hash(record).prefix(24)
            }
            parts.append(text)
        }
        return parts.joined(separator: "|")
    }

    /// The same on every device for the same value.
    private static func hash(_ value: JSONValue) -> String {
        SHA256.hash(data: Data(canonical(value).utf8)).map { String(format: "%02x", $0) }.joined()
    }

    /// A stable text of a value, for hashing it.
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
        for key in document.keys(obj: object) where members[key] == nil && !Self.isMark(key) {
            switch try document.get(obj: object, key: key) {
            case .Object(let map, .Map)?:
                if let rule = records[key] { try reconcileRecords(map, [], rule: rule) } else { try markDeleted(map, records: [:]) }
            case .Object(let list, .List)?:
                try reconcileList(list, [])
                let mark = Self.absentPrefix + key
                if try document.get(obj: object, key: mark) == nil { try document.put(obj: object, key: mark, value: .Boolean(true)) }
            default:
                try document.delete(obj: object, key: key)
            }
        }
        for (key, value) in members.sorted(by: { $0.key < $1.key }) {
            if let rule = records[key], case .array(let items) = value {
                try reconcileRecords(try container(object, key, .Map), items, rule: rule)
            } else {
                try reconcile(object, key, value, records: [:])
            }
        }
    }

    private func reconcileRecords(_ map: ObjId, _ items: [JSONValue], rule: RecordRule) throws {
        var desired: [String: JSONValue] = [:]
        // When two records have the same key, the later one counts, as when
        // the library loads.
        for item in items { desired[Self.recordKey(item, rule)] = item }
        for key in document.keys(obj: map) where desired[key] == nil {
            if case .Object(let record, .Map)? = try document.get(obj: map, key: key) {
                try markDeleted(record, records: rule.nested)
            } else {
                try document.delete(obj: map, key: key)
            }
        }
        for (key, record) in desired.sorted(by: { $0.key < $1.key }) {
            try reconcile(map, key, record, records: rule.nested)
        }
    }

    private func markDeleted(_ object: ObjId, records: [String: RecordRule]) throws {
        let members = renderMap(object, records: records)
        guard !isDeleted(object, members) else { return }
        try document.put(obj: object, key: Self.deletedKey, value: .String(Self.hash(.object(members))))
    }

    /// Makes an object hold `members`. Writing something else to an object that
    /// another device deleted settles that it stays.
    private func reconcileObject(_ object: ObjId, _ members: [String: JSONValue], records: [String: RecordRule]) throws {
        if try document.get(obj: object, key: Self.deletedKey) != nil, renderObject(object, records: records) != members {
            try document.delete(obj: object, key: Self.deletedKey)
        }
        try reconcileMap(object, members, records: records)
    }

    /// The map or list at `key`, made new if something else is there. When
    /// two devices made one at once, the one every device shows.
    private func container(_ object: ObjId, _ key: String, _ type: ObjType) throws -> ObjId {
        if case .Object(let existing, let existingType)? = try document.get(obj: object, key: key), existingType == type { return existing }
        return try document.putObject(obj: object, key: key, ty: type)
    }

    /// A value that already shows isn't written again, so a conflict in it
    /// stays listed.
    private func reconcile(_ object: ObjId, _ key: String, _ value: JSONValue, records: [String: RecordRule]) throws {
        switch value {
        case .object(let members):
            try reconcileObject(try container(object, key, .Map), members, records: records)
        case .array(let items):
            let mark = Self.absentPrefix + key
            if try document.get(obj: object, key: mark) != nil { try document.delete(obj: object, key: mark) }
            try reconcileList(try container(object, key, .List), items)
        default:
            if case .Scalar(let current)? = try document.get(obj: object, key: key), Self.render(current) == value { return }
            try document.put(obj: object, key: key, value: Self.scalar(value))
        }
    }

    /// Changes the elements that stay in place (``ListAlignment``), so edits
    /// to their fields on two devices merge, and adds and deletes the others.
    private func reconcileList(_ list: ObjId, _ items: [JSONValue]) throws {
        let current = renderList(list)
        guard current.map(\.value) != items else { return }
        // How far elements have moved, and where the next new one goes.
        var shift = 0, next = 0
        var oldIndex = 0, newIndex = 0
        for match in ListAlignment.pairs(current.map(\.value), items) + [(old: current.count, new: items.count)] {
            while oldIndex < match.old {
                let index = Int(current[oldIndex].index) + shift
                if case .Object(let element, .Map)? = try document.get(obj: list, index: UInt64(index)) {
                    try markDeleted(element, records: [:])
                    next = index + 1
                } else {
                    try document.delete(obj: list, index: UInt64(index))
                    shift -= 1
                    next = index
                }
                oldIndex += 1
            }
            while newIndex < match.new {
                try insert(items[newIndex], into: list, at: UInt64(next))
                shift += 1
                next += 1
                newIndex += 1
            }
            guard match.old < current.count else { continue }
            let index = Int(current[match.old].index) + shift
            if current[match.old].value != items[match.new], case .object(let members) = items[match.new],
               case .Object(let element, .Map)? = try document.get(obj: list, index: UInt64(index)) {
                try reconcileObject(element, members, records: [:])
            }
            next = index + 1
            oldIndex += 1
            newIndex += 1
        }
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
    /// two devices, one field edited on both, or an object edited on one and
    /// deleted on another. Every device shows the same value;
    /// ``SyncConflict/hidden`` is the other.
    func conflicts() -> [SyncConflict] {
        guard case .Object(let file, .Map)? = try? document.get(obj: .ROOT, key: Self.fileKey) else { return [] }
        var found: [SyncConflict] = []
        collectConflicts(file, at: [], records: shape.records, into: &found)
        return found
    }

    /// Notes the other values at `key`. Two devices that wrote the same value
    /// agree, so that's no conflict.
    private func noteOthers(_ object: ObjId, _ key: String, at location: [String], into found: inout [SyncConflict]) {
        guard let all = try? document.getAll(obj: object, key: key), all.count > 1,
              let shown = try? document.get(obj: object, key: key) else { return }
        let visible = render(shown)
        let hidden = all.filter { $0 != shown }.map(render).filter { $0 != visible }
        if !hidden.isEmpty { found.append(SyncConflict(path: path, location: location, shown: visible, hidden: hidden)) }
    }

    /// The conflicts in an object, unless it's deleted.
    private func collectObject(_ object: ObjId, at location: [String], records: [String: RecordRule], into found: inout [SyncConflict]) {
        guard let members = renderObject(object, records: records) else { return }
        // Deleted on another device, but there: it was edited meanwhile.
        if (try? document.get(obj: object, key: Self.deletedKey)) != nil {
            found.append(SyncConflict(path: path, location: location, shown: .object(members), hidden: [], wasDeleted: true))
        }
        collectConflicts(object, at: location, records: records, into: &found)
    }

    private func collectConflicts(_ object: ObjId, at location: [String], records: [String: RecordRule], into found: inout [SyncConflict]) {
        for key in document.keys(obj: object) where !Self.isMark(key) {
            let here = location + [key]
            switch try? document.get(obj: object, key: key) {
            case .Object(let map, .Map)?:
                if let rule = records[key] {
                    for record in document.keys(obj: map) {
                        guard case .Object(let fields, .Map)? = try? document.get(obj: map, key: record),
                              renderObject(fields, records: rule.nested) != nil else { continue }
                        noteOthers(map, record, at: here + [record], into: &found)
                        collectObject(fields, at: here + [record], records: rule.nested, into: &found)
                    }
                } else if renderObject(map, records: [:]) != nil {
                    noteOthers(object, key, at: here, into: &found)
                    collectObject(map, at: here, records: [:], into: &found)
                }
            case .Object(let list, .List)?:
                noteOthers(object, key, at: here, into: &found)
                for (position, item) in renderList(list).enumerated() {
                    guard case .Object(let element, .Map)? = try? document.get(obj: list, index: item.index) else { continue }
                    collectObject(element, at: here + [item.value["id"]?.stringValue ?? "\(position)"], records: [:], into: &found)
                }
            default:
                noteOthers(object, key, at: here, into: &found)
            }
        }
    }
}

/// Values two devices wrote at once, of which every device shows the same
/// one. The Sync screen lists them, so nothing changes unseen.
public struct SyncConflict: Sendable, Hashable, Codable {
    /// The library file, relative to the library folder.
    public var path: String
    /// Where in the file: keys, a record's key inside a record list, and in
    /// any other list an object's `id`, or its position when it has none.
    public var location: [String]
    /// The value every device shows.
    public var shown: JSONValue
    /// The values it hides.
    public var hidden: [JSONValue]
    /// Whether another device deleted this record while it was edited here or
    /// elsewhere. It stays, with the edit.
    public var wasDeleted = false
}

/// A library file whose JSON isn't an object.
struct LibraryFormatError: Error {
    var path: String
}
