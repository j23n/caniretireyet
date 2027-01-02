import Foundation
import Model

/// What a file added to the library says (docs/IMPORT.md, "Adding files").
/// Only what's in the file: no money in and out, no month ends, and a
/// balance only where its balance column gives one.
public struct ReadFile: Sendable {
    /// How the file's account was found.
    public enum AccountSource: Hashable, Sendable {
        /// The file has the account's lines or trades that are here already.
        case overlap
        /// Its balance follows on from the account's.
        case balance
        /// Every earlier file with a name like this was the account's.
        case fileName
        /// The file, or its name, names the account.
        case named
        /// The saved format names the account, and nothing else could be it.
        case profile
        /// Nothing was there yet, so the file started it.
        case started
        case chosen
    }

    public var name: String
    /// How it was read: its columns, formats and account.
    public var session: ImportSession
    public var source: AccountSource
    /// The days the file covers in each of its accounts: its first line's to its last one's.
    public var covers: [AccountID: ClosedRange<CalendarDate>] = [:]
    public var lines: [BankLine] = []
    /// The lines whose suggestion is sure: a rule of yours has their words,
    /// or they name the account the money went to.
    public var settled: Set<BankLineID> = []
    public var trades: [Trade] = []
    /// What the accounts were worth or held, where the file says. A bank's
    /// file gives two: before its first line, on the day before, and after its last.
    public var values: [Valuation] = []
    public var prices: [PriceRecord] = []
    public var rates: [FXRecord] = []
    /// Accounts and instruments that the file names and the library doesn't have.
    public var newAccounts: [Account] = []
    public var newInstruments: [Instrument] = []
    /// Accounts of the library that have trades now and didn't record any.
    public var startsTrades: [AccountID] = []
    /// Accounts whose trades start after their history did, so what's in
    /// them has to be said (`Library.tradesTellAll(about:with:)`).
    public var needsValues: [AccountID] = []
    /// The cells that couldn't be read; their rows are left out.
    public var problems: [ImportCellError] = []
    /// Words for a kind of trade that nothing knows, with how many rows
    /// have each; those rows are left out.
    public var unknownTypes: [String: Int] = [:]

    /// How many lines, trades and values it has.
    public var count: Int { lines.count + trades.count + (lines.isEmpty && trades.isEmpty ? values.count : 0) }
}

/// A file that reads well, and that could be of more than one account.
public struct UnknownFile: Sendable {
    public var name: String
    public var session: ImportSession
    public var hasTrades: Bool
    public var days: ClosedRange<CalendarDate>
    public var count: Int
    /// A few of its rows, the newest last, to know it by: lines for a
    /// bank's file, trades for a broker's. Their account is made up.
    public var lines: [BankLine] = []
    public var trades: [Trade] = []
    /// The accounts it could be of, the likeliest first.
    public var accounts: [AccountID]
    /// What to start with when it's an account that isn't here yet.
    public var suggestion: Account
}

/// A file that can't be read, and why.
public struct UnreadFile: Hashable, Sendable {
    public enum Reason: Hashable, Sendable {
        /// It isn't text, or it's empty.
        case file(ImportError)
        /// It's text without columns.
        case noTable
        /// It's a table, but nothing in it says what a row is.
        case columns
        /// Its columns are known, and no row could be read.
        case rows
    }

    /// The file, once it was read: two can have the same name.
    public var id: ImportID?
    public var name: String
    public var reason: Reason

    public init(id: ImportID? = nil, name: String, reason: Reason) {
        self.id = id
        self.name = name
        self.reason = reason
    }
}

/// What came of reading a file.
public enum FileReading: Sendable {
    case read(ReadFile)
    case unknown(UnknownFile)
    case unread(UnreadFile)

    /// How many transactions or trades it has.
    var rowCount: Int {
        if case .read(let file) = self { file.lines.count + file.trades.count } else { 0 }
    }

    public var name: String {
        switch self {
        case .read(let file): file.name
        case .unknown(let file): file.name
        case .unread(let file): file.name
        }
    }
}

/// The name of a file added before, and its account.
public struct EarlierFile: Hashable, Sendable {
    public var name: String
    public var account: AccountID

    public init(name: String, account: AccountID) {
        self.name = name
        self.account = account
    }
}
