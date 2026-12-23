import Automerge
import Crypto
import Foundation
import Model
import SyncKit

/// One library file in its Automerge document, the entity `file:<path>`
/// (docs/SYNC.md, "What syncs").
///
/// The root holds the file's JSON object under `file`. Objects are maps,
/// lists are lists, and strings, booleans and null are themselves. Whole
/// numbers are `Int`, and other numbers strings (``numberPrefix``), so they
/// stay exact. Lists of keyed records are maps (``DocumentShape``).
///
/// Deleting an object marks it instead of taking it out, so an edit that
/// another device made to it at the same time isn't lost: the mark holds a
/// hash of what was deleted, and an object that holds something else is there.
struct LibraryDocument {
    let path: String
    let document: Document
    let shape: DocumentShape
    private let history = History()

    static let kind = "file"
    static let fileKey = "file"
    /// In a deleted object: the hash of its contents when it was deleted.
    static let deletedKey = "sync:deleted"
    /// Beside a list that isn't in the file: this and the list's key. The list
    /// is there again once another device adds something to it.
    static let absentPrefix = "sync:absent:"

    /// Beside a value that was written again to settle a conflict with another
    /// copy of its object: this and the value's key, with something new each
    /// time. The history doesn't show writing the same value again.
    static let chosenPrefix = "sync:chosen:"

    /// Before a number that isn't whole, written as a string.
    static let numberPrefix = "sync:number:"
    /// Before a string that starts like one of sync's own.
    static let textPrefix = "sync:text:"

    private static func isMark(_ key: String) -> Bool { key == deletedKey || key.hasPrefix(absentPrefix) || key.hasPrefix(chosenPrefix) }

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

    /// The file's JSON. Not for a document with changes that aren't committed:
    /// reading its history would commit them without their time.
    func json() -> JSONValue? {
        guard let file else { return nil }
        history.changes = nil
        return Self.withoutDuplicateIDs(.object(renderMap([file], shape.root)))
    }

    private var file: ObjId? {
        guard case .Object(let file, .Map)? = try? document.get(obj: .ROOT, key: Self.fileKey) else { return nil }
        return file
    }

    /// An object that may be several: two devices that add the same thing at
    /// once each make one. They count as one whose fields merge, and a change
    /// is made in all of them.
    private typealias Place = [ObjId]

    /// A value at a key of a place, and the object that holds it.
    private struct Candidate {
        var object: ObjId
        var value: Value
    }

    /// What's at a key.
    private enum Slot {
        case map(Place)
        case list(ObjId)
        case scalar(ScalarValue)
    }

    private func candidates(_ place: Place, _ key: String) -> [Candidate] {
        place.flatMap { object in ((try? document.getAll(obj: object, key: key)) ?? []).map { Candidate(object: object, value: $0) } }
    }

    private func keys(_ place: Place) -> [String] {
        let all = place.count == 1 ? document.keys(obj: place[0]) : Array(Set(place.flatMap { document.keys(obj: $0) })).sorted()
        return all.filter { !Self.isMark($0) }
    }

    /// What every device shows at a key, whatever order the changes came in:
    /// objects made at once together, and otherwise the value that counts
    /// (``ranked(_:_:_:)``). `nil` when it's deleted.
    private func slot(_ place: Place, _ key: String, _ rule: RecordRule) -> Slot? {
        var found = candidates(place, key)
        if found.count > 1 {
            found = found.filter { candidate in
                switch candidate.value {
                case .Object(let list, .List): !isAbsent(list, key, in: candidate.object)
                case .Object(let map, .Map): rule.nested[key] != nil || !isDeleted(map, .plain)
                default: true
                }
            }
        }
        guard let first = found.count > 1 ? ranked(found, key, rule).first : found.first else { return nil }
        switch first.value {
        case .Object(_, .Map):
            let maps = found.compactMap { candidate -> ObjId? in
                if case .Object(let map, .Map) = candidate.value { map } else { nil }
            }
            return .map(maps)
        case .Object(let list, _): return .list(list)
        case .Scalar(let scalar): return .scalar(scalar)
        }
    }

    /// The objects of a place that aren't deleted.
    private func live(_ place: Place, _ rule: RecordRule) -> Place { place.filter { !isDeleted($0, rule) } }

    private func isDeleted(_ object: ObjId, _ rule: RecordRule) -> Bool {
        let marks = (try? document.getAll(obj: object, key: Self.deletedKey)) ?? []
        return !marks.isEmpty && marks.contains(.Scalar(.String(Self.hash(.object(renderMap([object], rule))))))
    }

    private func isAbsent(_ list: ObjId, _ key: String, in object: ObjId) -> Bool {
        guard (try? document.get(obj: object, key: Self.absentPrefix + key)) != nil else { return false }
        return renderList(list).isEmpty
    }

    private func renderMap(_ place: Place, _ rule: RecordRule) -> [String: JSONValue] {
        var result: [String: JSONValue] = [:]
        for key in keys(place) { result[key] = render(place, key, rule) }
        return result
    }

    /// What's at a key. `nil` when it's deleted or an empty record list.
    private func render(_ place: Place, _ key: String, _ rule: RecordRule) -> JSONValue? {
        switch slot(place, key, rule) {
        case .map(let maps)?:
            if let records = rule.nested[key] {
                let rendered = renderRecords(maps, records)
                return rendered.isEmpty ? nil : .array(rendered)
            }
            let live = live(maps, .plain)
            return live.isEmpty ? nil : .object(renderMap(live, .plain))
        case .list(let list)?:
            if place.contains(where: { isAbsent(list, key, in: $0) }) { return nil }
            return .array(renderList(list).map(\.value))
        case .scalar(let scalar)?: return Self.render(scalar)
        case nil: return nil
        }
    }

    /// A list's elements that aren't deleted, and where they are in it.
    private func renderList(_ list: ObjId) -> [(index: UInt64, value: JSONValue)] {
        ((try? document.values(obj: list)) ?? []).enumerated().compactMap { index, value in
            if case .Object(let element, .Map) = value, isDeleted(element, .plain) { return nil }
            return (UInt64(index), render(value))
        }
    }

    /// The objects of a record that aren't deleted.
    private func record(_ maps: Place, _ key: String, _ rule: RecordRule) -> Place {
        live(candidates(maps, key).compactMap { if case .Object(let record, .Map) = $0.value { record } else { nil } }, rule)
    }

    private func renderRecords(_ maps: Place, _ rule: RecordRule) -> [JSONValue] {
        let entries = keys(maps).compactMap { key -> (String, JSONValue)? in
            let record = record(maps, key, rule)
            return record.isEmpty ? nil : (key, .object(renderMap(record, rule)))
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
        case .Object(let object, .Map): .object(renderMap([object], .plain))
        case .Object(let object, .List): .array(renderList(object).map(\.value))
        case .Object(let object, .Text): .string((try? document.text(obj: object)) ?? "")
        case .Scalar(let scalar): Self.render(scalar)
        }
    }

    private static func render(_ scalar: ScalarValue) -> JSONValue {
        switch scalar {
        case .String(let text):
            if text.hasPrefix(textPrefix) {
                .string(String(text.dropFirst(textPrefix.count)))
            } else if text.hasPrefix(numberPrefix) {
                Decimal(string: String(text.dropFirst(numberPrefix.count)), locale: Locale(identifier: "en_US_POSIX")).map(JSONValue.number) ?? .null
            } else {
                .string(text)
            }
        case .Int(let number): .number(Decimal(number))
        case .Uint(let number): .number(Decimal(number))
        case .Counter(let number): .number(Decimal(number))
        case .Boolean(let flag): .bool(flag)
        // This app writes none of these.
        case .Null, .F64, .Bytes, .Timestamp, .Unknown: .null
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
        let file = try self.file ?? document.putObject(obj: .ROOT, key: Self.fileKey, ty: .Map)
        // Reads the history now if anything needs it, before the first write.
        _ = self.json()
        try reconcileMap([file], members, shape.root)
    }

    private func reconcileMap(_ place: Place, _ members: [String: JSONValue], _ rule: RecordRule) throws {
        for key in keys(place) where members[key] == nil {
            for object in place {
                for value in try document.getAll(obj: object, key: key) {
                    switch value {
                    case .Object(let map, .Map):
                        if let records = rule.nested[key] { try reconcileRecords([map], [], records) } else { try markDeleted(map, .plain) }
                    case .Object(let list, .List):
                        try reconcileList(list, [])
                        let mark = Self.absentPrefix + key
                        if try document.get(obj: object, key: mark) == nil { try document.put(obj: object, key: mark, value: .Boolean(true)) }
                    default:
                        try document.delete(obj: object, key: key)
                    }
                }
            }
        }
        for (key, value) in members.sorted(by: { $0.key < $1.key }) {
            if let records = rule.nested[key], case .array(let items) = value {
                try reconcileRecords(try maps(place, key, rule), items, records)
            } else {
                try reconcile(place, key, value, rule)
            }
        }
    }

    private func reconcileRecords(_ maps: Place, _ items: [JSONValue], _ rule: RecordRule) throws {
        var desired: [String: JSONValue] = [:]
        // When two records have the same key, the later one counts, as when
        // the library loads.
        for item in items { desired[Self.recordKey(item, rule)] = item }
        for key in keys(maps) where desired[key] == nil {
            for candidate in candidates(maps, key) {
                if case .Object(let record, .Map) = candidate.value {
                    try markDeleted(record, rule)
                } else {
                    try document.delete(obj: candidate.object, key: key)
                }
            }
        }
        for (key, record) in desired.sorted(by: { $0.key < $1.key }) {
            guard case .object(let members) = record else { continue }
            let there = self.record(maps, key, rule)
            try reconcileObject(there.isEmpty ? [try container(maps[0], key, .Map)] : there, members, rule)
        }
    }

    private func markDeleted(_ object: ObjId, _ rule: RecordRule) throws {
        guard !isDeleted(object, rule) else { return }
        try document.put(obj: object, key: Self.deletedKey, value: .String(Self.hash(.object(renderMap([object], rule)))))
    }

    /// Makes an object hold `members`. Writing something else to an object that
    /// another device deleted settles that it stays.
    private func reconcileObject(_ place: Place, _ members: [String: JSONValue], _ rule: RecordRule) throws {
        let isDeleted = live(place, rule).isEmpty
        if isDeleted || renderMap(place, rule) != members {
            for object in place where try document.get(obj: object, key: Self.deletedKey) != nil {
                try document.delete(obj: object, key: Self.deletedKey)
            }
        }
        try reconcileMap(place, members, rule)
    }

    /// The map or list at `key`, made new if something else is there.
    private func container(_ object: ObjId, _ key: String, _ type: ObjType) throws -> ObjId {
        if case .Object(let existing, let existingType)? = try document.get(obj: object, key: key), existingType == type { return existing }
        return try document.putObject(obj: object, key: key, ty: type)
    }

    /// The maps at `key` that count, or else the one to write to.
    private func maps(_ place: Place, _ key: String, _ rule: RecordRule) throws -> Place {
        if case .map(let maps)? = slot(place, key, rule) {
            let live = rule.nested[key] == nil ? live(maps, .plain) : maps
            if !live.isEmpty { return live }
        }
        return [try container(place[0], key, .Map)]
    }

    /// A value that already shows isn't written again, so a conflict in it
    /// stays listed.
    private func reconcile(_ place: Place, _ key: String, _ value: JSONValue, _ rule: RecordRule) throws {
        switch value {
        case .object(let members):
            try reconcileObject(try maps(place, key, rule), members, .plain)
        case .array(let items):
            let list: ObjId
            if case .list(let shown)? = slot(place, key, rule) { list = shown } else { list = try container(place[0], key, .List) }
            let mark = Self.absentPrefix + key
            for object in place where try document.get(obj: object, key: mark) != nil { try document.delete(obj: object, key: mark) }
            try reconcileList(list, items)
        default:
            if case .scalar(let current)? = slot(place, key, rule), Self.render(current) == value { return }
            try put(value, place, key)
        }
    }

    /// Writes a value in every object of a place.
    private func put(_ value: JSONValue, _ place: Place, _ key: String) throws {
        for object in place {
            if place.count > 1, try document.getAll(obj: object, key: key) == [.Scalar(Self.scalar(value))] {
                try document.put(obj: object, key: Self.chosenPrefix + key, value: .String(UUID().uuidString))
            }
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
                    try markDeleted(element, .plain)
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
                try reconcileObject([element], members, .plain)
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
            try reconcileMap([try document.insertObject(obj: list, index: index, ty: .Map)], members, .plain)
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
        case .string(let text): return .String(text.hasPrefix("sync:") ? textPrefix + text : text)
        case .number(let number):
            // `description` is exact, unlike anything that goes through `Double`.
            return Int64("\(number)").map(ScalarValue.Int) ?? .String(numberPrefix + "\(number)")
        case .array, .object: return .Null
        }
    }

    // MARK: Which value counts

    /// The change that wrote a value.
    private struct Origin {
        var hash: ChangeHash
        var time: Date
        var actor: ActorId
        /// The ID of the device that made it.
        var writer: String? { SyncEngine.writer(of: actor) }
        /// Orders changes made in the same second, the same on every device.
        var name: String { hash.debugDescription }

        func isLater(than other: Origin) -> Bool { time == other.time ? name < other.name : time > other.time }
    }

    /// The document's changes, the latest first, read once per reading and
    /// only when there's a conflict.
    private final class History {
        var changes: [(origin: Origin, deps: Set<ChangeHash>)]?
    }

    /// The latest change that wrote a candidate. `nil` for one being written
    /// now.
    private func origin(of candidate: Candidate, _ key: String) -> Origin? {
        if history.changes == nil {
            history.changes = document.getHistory().compactMap { document.change(hash: $0) }
                .map { (Origin(hash: $0.hash, time: $0.timestamp, actor: $0.actorId), Set($0.deps)) }
                .sorted { $0.origin.isLater(than: $1.origin) }
        }
        func values(_ key: String, _ heads: Set<ChangeHash>) -> Set<Value> {
            heads.isEmpty ? [] : (try? document.getAllAt(obj: candidate.object, key: key, heads: heads)) ?? []
        }
        let mark = Self.chosenPrefix + key
        let isMarked = (try? document.get(obj: candidate.object, key: mark)) != nil
        return history.changes?.first { change in
            let after = values(key, [change.origin.hash])
            guard after.contains(candidate.value) else { return false }
            return after != values(key, change.deps) || isMarked && values(mark, [change.origin.hash]) != values(mark, change.deps)
        }?.origin
    }

    /// Values that devices wrote at once, the one that counts first: one the
    /// person confirmed before a suggestion, then the later one, by the clocks
    /// of the devices that wrote them. Every device ranks them the same.
    private func ranked(_ found: [Candidate], _ key: String, _ rule: RecordRule) -> [Candidate] {
        let texts = Set(found.map { Self.canonical(render($0.value)) })
        if rule.firstCounts.contains(key) || texts.count == 1 && !found.contains(where: { if case .Object = $0.value { true } else { false } }) {
            return found.sorted { Self.canonical(render($0.value)) < Self.canonical(render($1.value)) }
        }
        let marked = found.map { candidate in
            let origin = origin(of: candidate, key)
            return (candidate: candidate, origin: origin, isConfirmed: rule.confirmed.contains(key) && isConfirmed(candidate, origin, among: found))
        }
        return marked.sorted { a, b in
            if a.isConfirmed != b.isConfirmed { return a.isConfirmed }
            // One without a change is being written now.
            guard let first = a.origin, let second = b.origin else { return a.origin == nil && b.origin != nil }
            return first.isLater(than: second)
        }.map(\.candidate)
    }

    /// Whether the person had confirmed the record when the value was written,
    /// or the copy of the record that has it.
    private func isConfirmed(_ candidate: Candidate, _ origin: Origin?, among found: [Candidate]) -> Bool {
        let yes = Value.Scalar(.Boolean(true))
        if found.contains(where: { $0.object != candidate.object }) {
            return (try? document.getAll(obj: candidate.object, key: RecordRule.confirmedKey))?.contains(yes) == true
        }
        guard let origin else { return false }
        return (try? document.getAllAt(obj: candidate.object, key: RecordRule.confirmedKey, heads: [origin.hash]))?.contains(yes) == true
    }

    // MARK: Conflicts

    /// Places where devices wrote different values at once: a field two
    /// devices wrote, or an object edited on one and deleted on another. Every
    /// device shows the same value.
    func conflicts() -> [SyncConflict] {
        guard let file else { return [] }
        history.changes = nil
        var found: [SyncConflict] = []
        collectConflicts([file], at: [], shape.root, into: &found)
        return found
    }

    /// Notes the values at `key`. Two devices that wrote the same value agree,
    /// so that's no conflict.
    private func noteOthers(_ place: Place, _ key: String, at location: [String], _ rule: RecordRule, into found: inout [SyncConflict]) {
        let all = candidates(place, key)
        guard all.count > 1, !rule.firstCounts.contains(key), Set(all.map { render($0.value) }).count > 1 else { return }
        var versions: [SyncConflict.Version] = []
        for candidate in ranked(all, key, rule) {
            let value = render(candidate.value)
            guard !versions.contains(where: { $0.value == value }) else { continue }
            let origin = origin(of: candidate, key)
            versions.append(.init(value: value, writtenAt: origin?.time, writer: origin?.writer))
        }
        if versions.count > 1 { found.append(SyncConflict(path: path, location: location, versions: versions)) }
    }

    /// The conflicts in an object that's there.
    private func collectObject(_ place: Place, at location: [String], _ rule: RecordRule, into found: inout [SyncConflict]) {
        // Deleted on another device, but there: it was edited meanwhile.
        let marks = place.flatMap { candidates([$0], Self.deletedKey) }
        if !marks.isEmpty {
            let deleted = marks.compactMap { origin(of: $0, Self.deletedKey) }.max { $1.isLater(than: $0) }
            found.append(SyncConflict(
                path: path, location: location,
                versions: [.init(value: .object(renderMap(place, rule)), writtenAt: deleted?.time, writer: deleted?.writer)], wasDeleted: true))
        }
        collectConflicts(place, at: location, rule, into: &found)
    }

    private func collectConflicts(_ place: Place, at location: [String], _ rule: RecordRule, into found: inout [SyncConflict]) {
        for key in keys(place) {
            let here = location + [key]
            switch slot(place, key, rule) {
            case .map(let maps)?:
                if let records = rule.nested[key] {
                    for name in keys(maps) {
                        let record = record(maps, name, records)
                        if !record.isEmpty { collectObject(record, at: here + [name], records, into: &found) }
                    }
                } else {
                    let live = live(maps, .plain)
                    if !live.isEmpty { collectObject(live, at: here, .plain, into: &found) }
                }
            case .list(let list)?:
                noteOthers(place, key, at: here, rule, into: &found)
                for (position, item) in renderList(list).enumerated() {
                    guard case .Object(let element, .Map)? = try? document.get(obj: list, index: item.index) else { continue }
                    collectObject([element], at: here + [Self.name(of: item.value, at: position)], .plain, into: &found)
                }
            case .scalar?:
                noteOthers(place, key, at: here, rule, into: &found)
            case nil: break
            }
        }
    }

    /// How a location names a list's element.
    private static func name(of element: JSONValue, at position: Int) -> String { element["id"]?.stringValue ?? "\(position)" }

    // MARK: Settling

    /// Writes `value` where a conflict is, also when it already shows, so
    /// that it's settled on every device. Does nothing when the place is gone.
    func settle(_ location: [String], to value: JSONValue) throws {
        _ = json()
        guard let key = location.last, let (place, rule) = find(location.dropLast()) else { return }
        switch value {
        case .array, .object:
            for object in place { try document.delete(obj: object, key: key) }
            try reconcile([place[0]], key, value, rule)
        default:
            try put(value, place, key)
        }
    }

    /// Settles that an object stays that another device deleted.
    func settleKept(_ location: [String]) throws {
        _ = json()
        guard let (place, _) = find(location[...]) else { return }
        for object in place where try document.get(obj: object, key: Self.deletedKey) != nil {
            try document.delete(obj: object, key: Self.deletedKey)
        }
    }

    /// Deletes an object that stayed although another device deleted it.
    func settleDeleted(_ location: [String]) throws {
        _ = json()
        guard let (place, rule) = find(location[...]) else { return }
        for object in place { try markDeleted(object, rule) }
    }

    /// The value at a conflict's location. `nil` when it's gone.
    func value(at location: [String]) -> JSONValue? {
        guard let key = location.last, let (place, rule) = find(location.dropLast()) else { return nil }
        return render(place, key, rule)
    }

    /// The object at a conflict's location.
    private func find(_ location: ArraySlice<String>) -> (Place, RecordRule)? {
        guard let file else { return nil }
        var place = [file], rule = shape.root, rest = location
        while let key = rest.popFirst() {
            switch slot(place, key, rule) {
            case .map(let maps)?:
                if let records = rule.nested[key] {
                    guard let name = rest.popFirst() else { return nil }
                    (place, rule) = (record(maps, name, records), records)
                } else {
                    (place, rule) = (live(maps, .plain), .plain)
                }
            case .list(let list)?:
                guard let name = rest.popFirst(),
                      let item = renderList(list).enumerated().first(where: { Self.name(of: $0.element.value, at: $0.offset) == name })?.element,
                      case .Object(let element, .Map)? = try? document.get(obj: list, index: item.index) else { return nil }
                (place, rule) = ([element], .plain)
            default: return nil
            }
            guard !place.isEmpty else { return nil }
        }
        return (place, rule)
    }
}

/// Values two devices wrote at once, of which every device shows the same
/// one. ``SyncReview`` says which ones the app asks about.
public struct SyncConflict: Sendable, Hashable, Codable {
    public struct Version: Sendable, Hashable, Codable {
        public var value: JSONValue
        /// When it was written, by the clock of the device that wrote it.
        public var writtenAt: Date?
        /// The ID in sync of the device that wrote it.
        public var writer: String?
        /// That device's name (``EncryptedLibrary/conflicts()``).
        public var device: String?

        public init(value: JSONValue, writtenAt: Date? = nil, writer: String? = nil, device: String? = nil) {
            self.value = value
            self.writtenAt = writtenAt
            self.writer = writer
            self.device = device
        }
    }

    /// The library file, relative to the library folder.
    public var path: String
    /// Where in the file: keys, a record's key inside a record list, and in
    /// any other list an object's `id`, or its position when it has none.
    /// Empty for the whole file.
    public var location: [String]
    /// The values, the one every device shows first.
    public var versions: [Version]
    /// Whether another device deleted this record while it was edited here or
    /// elsewhere. It stays, with the edit; its version says when it was
    /// deleted. A whole file has no values, and a second version that says
    /// when it was edited. Delete the file to settle it.
    public var wasDeleted: Bool

    public init(path: String, location: [String], versions: [Version], wasDeleted: Bool = false) {
        self.path = path
        self.location = location
        self.versions = versions
        self.wasDeleted = wasDeleted
    }

    /// The value every device shows.
    public var shown: JSONValue { versions[0].value }
    /// The values it hides.
    public var hidden: [JSONValue] { versions.dropFirst().map(\.value) }
}

/// A library file whose JSON isn't an object.
struct LibraryFormatError: Error {
    var path: String
}
