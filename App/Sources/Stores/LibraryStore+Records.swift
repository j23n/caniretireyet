import Foundation
import Model

/// The records behind the library: what each added file says, what was
/// typed, and what was answered (docs/RECORDS.md).
struct KnownRecords {
    var revision: Int
    var records: Records
    var reading: RecordsReading
}

extension LibraryStore {
    var records: Records { follow().records }

    /// What the records lead to, with the questions they leave open.
    var reading: RecordsReading { follow().reading }

    /// Changes the records, and the library with them.
    func updateRecords(_ edit: (inout Records) throws -> Void) throws {
        var records = records
        try edit(&records)
        let reading = records.reading()
        try update { $0 = reading.library }
        knownRecords = KnownRecords(revision: revision, records: records, reading: reading)
    }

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
        let known = KnownRecords(revision: now, records: records, reading: records.reading())
        knownRecords = known
        return known
    }
}
