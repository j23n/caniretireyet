import Foundation
import Model
import Storage
import Tracker

/// The library of an earlier version of the app, a folder of JSON files, as
/// records, and what isn't the same in them (docs/RECORDS.md, "From the folder
/// of files").
public struct LibraryConversion: Sendable {
    /// Something that the library worked out from the records has differently.
    public enum Difference: Hashable, Sendable {
        /// Files that couldn't be read, by path.
        case unreadable([String])
        /// Settings, accounts, plans, formats or what the plan said.
        case setup
        /// An account's transactions or trades.
        case transactions(AccountID)
        case prices
        /// What an account was worth, in the base currency.
        case worth(AccountID, CalendarDate, before: Decimal, after: Decimal)
        /// What an account held.
        case holdings(AccountID, CalendarDate)
        /// An account's money in, out, one-offs, tax or interest over all time.
        case moneyInOut(AccountID, before: Decimal, after: Decimal)
    }

    public var records: Records
    /// The library as it was.
    public var before: Library
    /// Empty when everything is the same.
    public var differences: [Difference]

    /// Whether an earlier version kept a library in `folder`.
    public static func isLibrary(_ folder: URL) -> Bool { LibraryFolder(root: folder).containsLibrary }

    /// Reads the library in `folder` and converts it. It works on a copy, so
    /// the folder is never changed.
    public init(folder: URL) throws {
        let copy = FileManager.default.temporaryDirectory.appendingPathComponent("conversion-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.copyItem(at: folder, to: copy)
        defer { try? FileManager.default.removeItem(at: copy) }
        let result = try LibraryFolder(root: copy).loadMigrating().result
        self.init(result.library)
        let unreadable = result.report.issues.filter { $0.severity == .error }.map(\.path)
        if result.report.readOnlyReason != nil || !unreadable.isEmpty { differences.insert(.unreadable(Set(unreadable).sorted()), at: 0) }
    }

    public init(_ library: Library) {
        before = library
        records = Records(converting: library)
        differences = Self.differences(from: library, to: records.library())
    }

    static func differences(from old: Library, to new: Library) -> [Difference] {
        var found: [Difference] = []
        if new.settings != old.settings || new.accounts != old.accounts || new.instruments != old.instruments || new.plans != old.plans
            || new.importProfiles != old.importProfiles || new.projections != old.projections { found.append(.setup) }
        let oldMonths = old.months.values, newMonths = new.months.values
        if Set(oldMonths.flatMap(\.prices)) != Set(newMonths.flatMap(\.prices)) || Set(oldMonths.flatMap(\.fx)) != Set(newMonths.flatMap(\.fx))
            || Set(oldMonths.flatMap(\.indices)) != Set(newMonths.flatMap(\.indices)) { found.append(.prices) }

        let before = Valuator(library: old), after = Valuator(library: new)
        for account in old.accounts.keys.sorted() {
            if old.lines(for: account) != new.lines(for: account) || old.trades(for: account) != new.trades(for: account) {
                found.append(.transactions(account))
            }
            // On the days it had a value or traded. Between them, it can have
            // more values now, worked out from its transactions.
            let values = old.valuations(for: account)
            for date in Set(values.map(\.date) + old.trades(for: account).map(\.date)).sorted() {
                func worth(_ valuator: Valuator) -> Decimal { valuator.total(on: date) { $0.id == account }.total }
                let (was, now) = (worth(before), worth(after))
                if was != now { found.append(.worth(account, date, before: was, after: now)) }
                if before.holdings(of: account, on: date) != after.holdings(of: account, on: date) { found.append(.holdings(account, date)) }
            }
            for field in [\Valuation.moneyIn, \.moneyOut, \.oneOff, \.tax, \.interest] {
                func sum(_ values: [Valuation]) -> Decimal { values.reduce(0) { $0 + ($1[keyPath: field] ?? 0) } }
                let (was, now) = (sum(values), sum(new.valuations(for: account)))
                if was != now { found.append(.moneyInOut(account, before: was, after: now)) }
            }
        }
        return found
    }
}
