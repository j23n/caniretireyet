import Foundation
import Model

/// A file someone adds: its name and what's in it.
public struct AddedFile: Hashable, Sendable {
    public var name: String
    public var data: Data

    public init(name: String, data: Data) {
        self.name = name
        self.data = data
    }

    public var id: ImportID { ImportID(ofFile: data) }
}

/// What came of adding files together (``Model/Records/adding(_:in:reading:addedAt:today:)``).
public struct FilesAdded: Sendable {
    public var batch: ImportMark
    /// The files that are in the library now, those without an account too.
    public var added: [ImportID] = []
    /// The names of those that said nothing new.
    public var known: [String] = []
    public var unread: [UnreadFile] = []
    /// What's known of the files without an account, to ask with.
    public var unknown: [ImportID: UnknownFile] = [:]
    /// The rows that couldn't be read, by file.
    public var leftOut: [ImportID: [ImportCellError]] = [:]
    /// Words for a kind of trade that nothing knows, by file.
    public var unknownTypes: [ImportID: [String: Int]] = [:]

    public init(batch: ImportMark) {
        self.batch = batch
    }
}

extension Records {
    /// Adds files of any bank or broker, in any order (docs/IMPORT.md,
    /// "Adding files"). Each becomes an import of `batch`; one whose account
    /// isn't known waits for it, and one that says nothing new changes nothing.
    /// - Parameter library: the library these records lead to.
    public mutating func add(_ files: [AddedFile], in batch: ImportMark, library: Library, addedAt: Int,
                             today: CalendarDate) -> FilesAdded {
        var result = FilesAdded(batch: batch)
        var seen = Set<ImportID>()
        var new: [AddedFile] = []
        for file in files where seen.insert(file.id).inserted {
            if let here = imports[file.id], here.unfiled == nil { result.known.append(file.name) } else { new.append(file) }
        }
        var reader = FileReader(library: library, earlier: earlierFiles, today: today)
        let readings = reader.read(new.map { ($0.name, $0.data) })
        // The longest first, so that a part of it says nothing new wherever it was given.
        let order = new.indices.sorted { (readings[$1].rowCount, $0) < (readings[$0].rowCount, $1) }
        for (file, reading) in order.map({ (new[$0], readings[$0]) }) {
            switch reading {
            case .read(let read):
                take(read, file.id, library: library, reader: reader, addedAt: addedAt, into: &result)
            case .unknown(let unknown):
                add([unknown.record(file.id, in: batch, addedAt: addedAt)])
                result.added.append(file.id)
                result.unknown[file.id] = unknown
            case .unread(let unread):
                result.unread.append(UnreadFile(id: file.id, name: unread.name, reason: unread.reason))
            }
        }
        return result
    }

    /// Adds a file to `account`, chosen for it, or with the columns in
    /// `session`, set by hand.
    public mutating func add(_ file: AddedFile, to account: AccountID?, session: ImportSession? = nil, in batch: ImportMark,
                             library: Library, addedAt: Int, today: CalendarDate) -> FilesAdded {
        var result = FilesAdded(batch: batch)
        var reader = FileReader(library: library, earlier: earlierFiles, today: today)
        let reading = session.map { reader.read(file.name, $0, account: account) }
            ?? reader.read(file.name, file.data, account: account)
        switch reading {
        case .read(let read):
            take(read, file.id, library: library, reader: reader, addedAt: addedAt, into: &result)
        case .unknown(let unknown):
            add([unknown.record(file.id, in: batch, addedAt: addedAt)])
            result.added.append(file.id)
            result.unknown[file.id] = unknown
        case .unread(let unread):
            result.unread.append(UnreadFile(id: file.id, name: unread.name, reason: unread.reason))
        }
        return result
    }

    /// What can be read of a file that waits for its account, such as after
    /// the app opened again; `nil` when it can't be read.
    public func unknownFile(_ file: AddedFile, library: Library, today: CalendarDate) -> UnknownFile? {
        var reader = FileReader(library: library, earlier: [], today: today)
        guard case .unknown(let unknown) = reader.read(file.name, file.data, account: nil) else { return nil }
        return unknown
    }

    private mutating func take(_ file: ReadFile, _ id: ImportID, library: Library, reader: FileReader, addedAt: Int,
                               into result: inout FilesAdded) {
        let record = file.record(id, in: result.batch, addedAt: addedAt)
        guard saysSomethingNew(record, id, library: library) else {
            result.known.append(file.name)
            imports[id] = nil
            return
        }
        learn(from: file, profile: reader.profile(for: file))
        add([record])
        result.added.append(id)
        if !file.problems.isEmpty { result.leftOut[id] = file.problems }
        if !file.unknownTypes.isEmpty { result.unknownTypes[id] = file.unknownTypes }
    }

    /// Whether a file has a line, a trade, a day, a balance or a price that
    /// isn't here: part of a file that's here already, or that was added
    /// just before it, doesn't.
    private func saysSomethingNew(_ file: ImportRecord, _ id: ImportID, library: Library) -> Bool {
        // `library` is from before the batch.
        let others = imports.filter { $0.key != id && $0.value.batch == file.batch }.values
        let lines = Set(others.flatMap { $0.lines.map(\.key) }), trades = Set(others.flatMap { $0.trades.map(\.key) })
        let values = Set(others.flatMap { $0.values.map(\.key) })
        return file.covers.contains { days in
            !coverage(of: days.account).contains { $0.first <= days.first && days.last <= $0.last }
        } || file.lines.contains { library.line($0.key) == nil && !lines.contains($0.key) }
            || file.trades.contains { library.trade($0.key) == nil && !trades.contains($0.key) }
            || file.values.contains { value in
                // A bank's file says what was there before its first line too, which is no news on its own.
                (file.lines.isEmpty || value.date == file.lines.last?.date) && !values.contains(value.key)
                    && !library.valuations(for: value.account).contains { $0.date == value.date }
            }
            || file.lines.isEmpty && file.trades.isEmpty && !(file.prices.isEmpty && file.fx.isEmpty)
    }

    /// The names of the files that were added, the earliest first, each with its account.
    private var earlierFiles: [EarlierFile] {
        imports().reversed().flatMap { file in
            file.file.map { name in file.accounts.map { EarlierFile(name: name, account: $0) } } ?? []
        }
    }
}

extension Library {
    /// How many transactions and trades each account has that it didn't have
    /// in `before`, where there are some.
    public func countsOfNew(since before: Library) -> [AccountID: Int] {
        func counts(_ library: Library) -> [AccountID: Int] {
            var counts: [AccountID: Int] = [:]
            for month in library.months.values {
                for line in month.lines where !line.isRemoved && !line.isCorrection { counts[line.account, default: 0] += 1 }
                for trade in month.trades where trade.source != .onItsWay { counts[trade.account, default: 0] += 1 }
            }
            return counts
        }
        let old = counts(before)
        return counts(self).reduce(into: [:]) { new, entry in
            let count = entry.value - (old[entry.key] ?? 0)
            if count > 0 { new[entry.key] = count }
        }
    }
}
