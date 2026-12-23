import Crypto
import Foundation
import Model
import Storage
import Tracker

/// Two devices that import or change the same month each write its balance and
/// its money in and out, and those merge field by field like everything else.
/// The lines are what's true, so what follows from them is worked out again
/// before the app shows the merged files (docs/SYNC.md, "Imported on two
/// devices").
extension EncryptedLibrary {
    /// Notes what the months of the accounts here are counted from, before the
    /// month files that came in are written.
    func rememberLines() throws {
        guard state.uncounted == nil, state.unwritten.contains(where: { LibraryFile(path: $0)?.holdsLines == true }) else { return }
        var bases: [String: String] = [:]
        if files.fileExists(at: library) {
            let before = try LibraryFolder(root: library, files: files).load().library, others = otherBalances()
            let accounts = before.months.values.flatMap { $0.lines.map(\.account) + $0.valuations.map(\.account) }
            for account in Set(accounts) {
                bases[account.rawValue] = Self.basis(of: account, in: before, others[account] ?? [:])
            }
        }
        state.uncounted = bases
        try save()
    }

    /// Counts the months again of accounts whose lines or balances changed with
    /// what came in. One that wasn't on this device is as another device
    /// counted it. The next sync sends the result, which other devices reach
    /// on their own from the same lines.
    func countMergedLines(_ report: inout LibrarySyncReport) throws {
        guard let bases = state.uncounted else { return }
        // Forgotten only once it's all written, so what fails is counted again.
        var counted = state.counted
        func finish() throws {
            (state.counted, state.uncounted) = (counted, nil)
            try save()
        }
        let folder = LibraryFolder(root: library, files: files)
        let loaded = try folder.load()
        // One that a newer version of the app wrote is that version's to count.
        guard loaded.report.readOnlyReason == nil else { return try finish() }
        let before = loaded.library, others = otherBalances()
        var library = before
        for account in Set(library.months.values.flatMap { $0.lines.map(\.account) }).sorted() {
            // Only once for the same lines and balances: another version of the
            // app may count them otherwise, and two would never stop.
            let basis = Self.basis(of: account, in: library, others[account] ?? [:])
            guard let known = bases[account.rawValue], known != basis, counted[account.rawValue] != basis else { continue }
            counted[account.rawValue] = basis
            library.countMergedLines(of: account, otherBalances: others[account] ?? [:])
        }
        if library != before { report.changedPaths.formUnion(try folder.save(library, previous: before).written) }
        try finish()
    }

    /// The balances that conflicts hide.
    private func otherBalances() -> [AccountID: [CalendarDate: [Decimal]]] {
        var result: [AccountID: [CalendarDate: [Decimal]]] = [:]
        for conflict in state.conflicts.values.joined() {
            guard let (key, field) = conflict.valuation, ["balance", "cash"].contains(field) else { continue }
            let amounts = conflict.hidden.compactMap { $0.stringValue.flatMap { Decimal(string: $0, locale: Locale(identifier: "en_US_POSIX")) } }
            result[key.account, default: [:]][key.date, default: []] += amounts
        }
        return result
    }

    /// A hash of what an account's months are counted from.
    private static func basis(of account: AccountID, in library: Library, _ others: [CalendarDate: [Decimal]]) -> String {
        var hash = SHA256()
        func add(_ fields: Any...) { hash.update(data: Data((fields.map { "\($0)" }.joined(separator: "|") + "\n").utf8)) }
        add(library.accounts[account]?.kind.rawValue ?? "")
        for line in library.lines(for: account) { add(line.date, line.id, line.amount, line.statementClass, line.isRemoved) }
        for value in library.valuations(for: account) {
            add(value.date, value.balance ?? value.cash ?? "", others[value.date, default: []].sorted())
        }
        return hash.finalize().map { String(format: "%02x", $0) }.joined()
    }
}

extension LibraryFile {
    var holdsLines: Bool { if case .month = self { true } else { false } }
}

extension SyncConflict {
    /// The value and its field that the conflict is in, for one in an
    /// account's value.
    var valuation: (key: ValuationKey, field: String)? {
        guard location.count >= 3, location[0] == "valuations" else { return nil }
        let parts = location[1].split(separator: "|").map(String.init)
        guard parts.count == 2, let date = CalendarDate(parts[0]) else { return nil }
        return (ValuationKey(account: AccountID(parts[1]), date: date), location[2])
    }
}
