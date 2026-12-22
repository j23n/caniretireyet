import Model

/// How a library file's JSON is laid out in its Automerge document
/// (docs/SYNC.md, "Library files as documents").
///
/// Lists of keyed records are maps from the record's key to the record, so
/// two devices that add the same record share one entry, and edits to
/// different fields of one record merge. Every other list stays a list.
struct RecordRule: Sendable, Equatable {
    /// The record fields that make up its key, in the order records sort by.
    var keyFields: [String]
    /// Lists of keyed records inside each record.
    var nested: [String: RecordRule] = [:]
}

struct DocumentShape: Sendable, Equatable {
    /// The file's top-level lists of keyed records.
    var records: [String: RecordRule]
    /// The record maps that the genesis change creates. Frozen: changing it
    /// would give existing documents another genesis, so a record list added
    /// later is created by the first device that needs it.
    var genesis: [String]
    /// Which genesis change: `file/<n>`, whose actor is derived from it.
    var genesisName: String

    static let plain = DocumentShape(records: [:], genesis: [], genesisName: "file/1")

    /// The shape of the file at `path` (relative to the library folder).
    static func of(_ path: String) -> DocumentShape {
        switch LibraryFile(path: path) {
        case .month?:
            let positions = RecordRule(keyFields: ["instrument"])
            var records: [String: RecordRule] = [:]
            for list in MonthFile.recordLists {
                records[list.name] = RecordRule(keyFields: list.keyFields, nested: list.name == "valuations" ? ["positions": positions] : [:])
            }
            return DocumentShape(records: records, genesis: ["fx", "indices", "lines", "prices", "trades", "valuations"], genesisName: "file/2")
        case .headlines?:
            var records: [String: RecordRule] = [:]
            for list in HeadlineFile.recordLists { records[list.name] = RecordRule(keyFields: list.keyFields) }
            return DocumentShape(records: records, genesis: ["headlines"], genesisName: "file/3")
        default:
            return .plain
        }
    }
}
