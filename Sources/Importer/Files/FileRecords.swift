import Foundation
import Model

// What was read, as the library keeps it (docs/RECORDS.md, "Imports").

extension ImportID {
    /// The ID of a file with `data` in it, the same on every device.
    public init(ofFile data: Data) {
        self.init(rawValue: "file-" + FNV1a.hexHash(data))
    }
}

extension ReadFile {
    public func record(_ id: ImportID, in batch: ImportMark, addedAt: Int) -> ImportRecord {
        ImportRecord(
            id: id, batch: batch, addedAt: addedAt, file: name,
            covers: covers.map { CoveredDays(account: $0.key, first: $0.value.lowerBound, last: $0.value.upperBound) }
                .sorted { $0.account < $1.account },
            lines: lines, settled: settled, trades: trades, values: values, prices: prices, fx: rates)
    }
}

extension UnknownFile {
    /// The file while nobody has said which account it is for.
    public func record(_ id: ImportID, in batch: ImportMark, addedAt: Int) -> ImportRecord {
        ImportRecord(id: id, batch: batch, addedAt: addedAt, file: name,
                     unfiled: UnfiledContents(first: days.lowerBound, last: days.upperBound, count: count))
    }
}

extension Records {
    /// What a file brings beside what's in it: the accounts and instruments
    /// it names, and the format it was read with.
    public mutating func learn(from file: ReadFile, profile: ImportProfile?) {
        for account in file.newAccounts where accounts[account.id] == nil { accounts[account.id] = account }
        for instrument in file.newInstruments where instruments[instrument.id] == nil {
            instruments[instrument.id] = instrument
        }
        for account in file.startsTrades { accounts[account]?.valuation = .trades }
        for account in file.needsValues { accounts[account]?.valuation = .balance }
        if let profile { importProfiles[profile.id] = profile }
    }
}
