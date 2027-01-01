import Foundation
import Model

/// The records behind the library: what each added file says, what was
/// typed, and what was answered (docs/RECORDS.md).
struct KnownRecords {
    var revision: Int
    var records: Records
    var reading: RecordsReading
    /// The files that were added, by the record of each.
    var files: [ImportID: Data] = [:]
}

/// A change of the records that ``LibraryStore/undo(_:)`` takes back.
struct LibraryChange: Hashable, Sendable {
    var before: Records
    var after: Records
}

extension LibraryStore {
    var records: Records { follow().records }

    /// What the records lead to, with the questions they leave open.
    var reading: RecordsReading { follow().reading }

    /// Changes the records, and the library with them. `files` are the
    /// files that the records in `edit` were read from, kept with them.
    /// `nil` when nothing changed.
    @discardableResult
    func updateRecords(files: [ImportID: Data] = [:], _ edit: (inout Records) throws -> Void) async throws -> LibraryChange? {
        let before = follow()
        var records = before.records
        try edit(&records)
        guard records != before.records else { return nil }
        let reading = records.reading()
        try update { $0 = reading.library }
        knownRecords = KnownRecords(revision: revision, records: records, reading: reading,
                                    files: before.files.merging(files) { $1 })
        return LibraryChange(before: before.records, after: records)
    }

    /// Takes back what nobody changed since.
    func undo(_ change: LibraryChange) async throws {
        try await updateRecords { $0.takeBack(change.after, to: change.before) }
    }

    /// The file as it was added; `nil` when it isn't there.
    func originalFile(of id: ImportID) async throws -> Data? { follow().files[id] }

    /// The records as of this revision of the library: with what other
    /// edits of the library changed since.
    private func follow() -> KnownRecords {
        let now = revision
        if let knownRecords, knownRecords.revision == now { return knownRecords }
        var records: Records
        if let before = knownRecords {
            records = before.records
            records.record(library, over: before.reading.library)
        } else {
            records = Records(converting: library)
        }
        let known = KnownRecords(revision: now, records: records, reading: records.reading(), files: knownRecords?.files ?? [:])
        knownRecords = known
        return known
    }
}
