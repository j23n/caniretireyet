/// The ID of an import: made from what its file holds, so the same file
/// added on two devices is one import.
public struct ImportID: StringValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// The days of one account that a file covers, both included.
public struct CoveredDays: Codable, Hashable, Sendable {
    public var account: AccountID
    public var first: CalendarDate
    public var last: CalendarDate

    public init(account: AccountID, first: CalendarDate, last: CalendarDate) {
        self.account = account
        self.first = first
        self.last = last
    }

    public func contains(_ date: CalendarDate) -> Bool { first <= date && date <= last }
}

/// What a file holds while nobody has said which account it is for. It
/// counts in nothing.
public struct UnfiledContents: Codable, Hashable, Sendable {
    public var first: CalendarDate?
    public var last: CalendarDate?
    /// How many transactions it has.
    public var count: Int

    public init(first: CalendarDate? = nil, last: CalendarDate? = nil, count: Int = 0) {
        self.first = first
        self.last = last
        self.count = count
    }
}

/// What one added file says (docs/RECORDS.md, "What is in it"). It changes only
/// when the file is read again or its account is corrected. What you decide
/// about its transactions is a ``LineChoice``, kept apart from it.
public struct ImportRecord: Hashable, Sendable, Identifiable {
    public var id: ImportID
    /// The day and the device, and an ID that all files added together share,
    /// so they are undone together.
    public var batch: ImportMark
    /// When it was added, in seconds since 1970. Where files say different
    /// things about one day, the one added last counts.
    public var addedAt: Int
    /// The file's name.
    public var file: String?
    /// The days it covers: from its first transaction to its last, or the
    /// range the file itself states.
    public var covers: [CoveredDays]
    /// Its transactions, with what the importer suggests they are.
    public var lines: [BankLine]
    /// The transactions whose suggestion is sure, such as by a rule of yours.
    /// The others can turn out to be a transfer once the other account's file
    /// is there.
    public var settled: Set<BankLineID>
    public var trades: [Trade]
    /// The balances and holdings it gives, without money in or out.
    public var values: [Valuation]
    public var prices: [PriceRecord]
    public var fx: [FXRecord]
    public var indices: [IndexRecord]
    /// Set while its account isn't known.
    public var unfiled: UnfiledContents?
    /// Whether it was made from the library of an earlier version of the app,
    /// whose transfers and deposits were matched already.
    public var isConverted: Bool

    public init(
        id: ImportID, batch: ImportMark, addedAt: Int = 0, file: String? = nil, covers: [CoveredDays] = [],
        lines: [BankLine] = [], settled: Set<BankLineID> = [], trades: [Trade] = [], values: [Valuation] = [],
        prices: [PriceRecord] = [], fx: [FXRecord] = [], indices: [IndexRecord] = [],
        unfiled: UnfiledContents? = nil, isConverted: Bool = false
    ) {
        self.id = id
        self.batch = batch
        self.addedAt = addedAt
        self.file = file
        self.covers = covers
        self.lines = lines
        self.settled = settled
        self.trades = trades
        self.values = values
        self.prices = prices
        self.fx = fx
        self.indices = indices
        self.unfiled = unfiled
        self.isConverted = isConverted
    }

    /// The accounts it says something about, sorted.
    public var accounts: [AccountID] {
        Set(covers.map(\.account) + lines.map(\.account) + trades.map(\.account) + values.map(\.account)).sorted()
    }

    /// The days of `account` that it covers.
    public func days(of account: AccountID) -> [CoveredDays] {
        covers.filter { $0.account == account }
    }

    func covers(_ date: CalendarDate, of account: AccountID) -> Bool {
        covers.contains { $0.account == account && $0.contains(date) }
    }
}

extension ImportRecord: Codable {
    enum CodingKeys: String, CodingKey {
        case id, batch, addedAt, file, covers, lines, settled, trades, values, prices, fx, indices, unfiled
        case isConverted = "converted"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(ImportID.self, forKey: .id)
        batch = try c.decode(ImportMark.self, forKey: .batch)
        addedAt = try c.decodeIfPresent(Int.self, forKey: .addedAt) ?? 0
        file = try c.decodeIfPresent(String.self, forKey: .file)
        covers = try c.decodeArray([CoveredDays].self, forKey: .covers)
        lines = try c.decodeArray([BankLine].self, forKey: .lines)
        settled = Set(try c.decodeArray([BankLineID].self, forKey: .settled))
        trades = try c.decodeArray([Trade].self, forKey: .trades)
        values = try c.decodeArray([Valuation].self, forKey: .values)
        prices = try c.decodeArray([PriceRecord].self, forKey: .prices)
        fx = try c.decodeArray([FXRecord].self, forKey: .fx)
        indices = try c.decodeArray([IndexRecord].self, forKey: .indices)
        unfiled = try c.decodeIfPresent(UnfiledContents.self, forKey: .unfiled)
        isConverted = try c.decodeIfPresent(Bool.self, forKey: .isConverted) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(batch, forKey: .batch)
        try c.encode(addedAt, forKey: .addedAt)
        try c.encodeIfPresent(file, forKey: .file)
        try c.encodeIfNotEmpty(covers, forKey: .covers)
        try c.encodeIfNotEmpty(lines, forKey: .lines)
        // Sorted, so the same import is the same bytes on every device.
        try c.encodeIfNotEmpty(settled.sorted(), forKey: .settled)
        try c.encodeIfNotEmpty(trades, forKey: .trades)
        try c.encodeIfNotEmpty(values, forKey: .values)
        try c.encodeIfNotEmpty(prices, forKey: .prices)
        try c.encodeIfNotEmpty(fx, forKey: .fx)
        try c.encodeIfNotEmpty(indices, forKey: .indices)
        try c.encodeIfPresent(unfiled, forKey: .unfiled)
        if isConverted { try c.encode(true, forKey: .isConverted) }
    }
}
