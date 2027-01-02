import Foundation

/// What you decided about one imported transaction. The rest is as the file
/// and the importer say. Once you say or confirm what it is, its class, other
/// account and category are all set, because the app may have found them. It
/// stays when the file's import is removed, and counts again when the file
/// comes back.
public struct LineChoice: Codable, Hashable, Sendable {
    public var statementClass: StatementClass?
    /// Empty for none.
    public var otherAccount: AccountID?
    /// Empty for none.
    public var category: CategoryID?
    /// Empty for none.
    public var parts: [LinePart]?
    /// Empty for none.
    public var note: String?
    public var removed: Bool?
    public var confirmed: Bool?
    public var separate: Bool?

    enum CodingKeys: String, CodingKey {
        case statementClass = "class"
        case otherAccount, category, parts, note, removed, confirmed, separate
    }

    public init() {}

    /// Whether nothing was changed.
    public var isEmpty: Bool { self == LineChoice() }

    /// Sets what `after` has and `before` doesn't.
    mutating func note(from before: BankLine, to after: BankLine) {
        if after.parts ?? [] != before.parts ?? [] { parts = after.parts ?? [] }
        if after.note ?? "" != before.note ?? "" { note = after.note ?? "" }
        if after.isRemoved != before.isRemoved { removed = after.isRemoved }
        if after.isConfirmed != before.isConfirmed { confirmed = after.isConfirmed }
        if after.isSeparate != before.isSeparate { separate = after.isSeparate }
        if saysWhatItIs || after.statementClass != before.statementClass || after.otherAccount != before.otherAccount
            || after.category != before.category {
            statementClass = after.statementClass
            otherAccount = after.otherAccount ?? ""
            category = after.category ?? ""
        }
    }

    func apply(to line: inout BankLine) {
        if let statementClass { line.statementClass = statementClass }
        if let otherAccount { line.otherAccount = otherAccount.rawValue.isEmpty ? nil : otherAccount }
        if let category { line.category = category.rawValue.isEmpty ? nil : category }
        if let parts { line.parts = parts.isEmpty ? nil : parts }
        if let note { line.note = note.isEmpty ? nil : note }
        if let removed { line.removed = removed ? true : nil }
        if let confirmed { line.confirmed = confirmed ? true : nil }
        if let separate { line.separate = separate ? true : nil }
    }

    /// Whether it says what the transaction is, so nothing else may.
    var saysWhatItIs: Bool {
        statementClass != nil || otherAccount != nil || category != nil || parts != nil || confirmed == true
    }
}

/// A value of an account that you typed, or that an earlier version of the
/// app had: what it's worth on a day, and where known what moved since the
/// value before.
public struct TypedValue: Codable, Hashable, Sendable {
    public var value: Valuation
    /// The day of the value that ``value``'s money in and out count from.
    public var from: CalendarDate?
    /// What it was typed together with, so it can be undone.
    public var batch: ImportMark?
    /// Whether it takes the account's value on that day away, such as a
    /// balance of a file that you deleted.
    public var isHidden: Bool
    /// Whether the account's transactions have to lead to it: what they're
    /// off by becomes a transaction of its own (``DataSource/correction``),
    /// until files bring what was missing. One that's hidden too was set over
    /// a value taken away, which stays away when the balance is removed.
    public var isCorrection: Bool

    /// Whether it says what the account was worth, not only that another
    /// value doesn't count.
    public var hasValue: Bool { isCorrection || !isHidden }

    public init(_ value: Valuation, from: CalendarDate? = nil, batch: ImportMark? = nil, isHidden: Bool = false,
                isCorrection: Bool = false) {
        self.value = value
        self.from = from
        self.batch = batch
        self.isHidden = isHidden
        self.isCorrection = isCorrection
    }

    enum CodingKeys: String, CodingKey {
        case value, from, batch
        case isHidden = "hidden"
        case isCorrection = "correction"
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        value = try c.decode(Valuation.self, forKey: .value)
        from = try c.decodeIfPresent(CalendarDate.self, forKey: .from)
        batch = try c.decodeIfPresent(ImportMark.self, forKey: .batch)
        isHidden = try c.decodeIfPresent(Bool.self, forKey: .isHidden) ?? false
        isCorrection = try c.decodeIfPresent(Bool.self, forKey: .isCorrection) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(value, forKey: .value)
        try c.encodeIfPresent(from, forKey: .from)
        try c.encodeIfPresent(batch, forKey: .batch)
        if isHidden { try c.encode(true, forKey: .isHidden) }
        if isCorrection { try c.encode(true, forKey: .isCorrection) }
    }
}

/// Money paid into an account whose values are typed; below zero for money
/// taken out. It counts for the first value on or after its day.
public struct PaidIn: Codable, Hashable, Sendable, Identifiable {
    public var id: String
    public var account: AccountID
    public var date: CalendarDate
    /// In the account's currency.
    public var amount: Decimal
    public var batch: ImportMark?

    public init(id: String = TradeID.random().rawValue, account: AccountID, date: CalendarDate, amount: Decimal,
                batch: ImportMark? = nil) {
        self.id = id
        self.account = account
        self.date = date
        self.amount = amount
        self.batch = batch
    }

    enum CodingKeys: String, CodingKey {
        case id, account, date, amount, batch
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        account = try c.decode(AccountID.self, forKey: .account)
        date = try c.decode(CalendarDate.self, forKey: .date)
        amount = try c.decodeDecimal(forKey: .amount)
        batch = try c.decodeIfPresent(ImportMark.self, forKey: .batch)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(account, forKey: .account)
        try c.encode(date, forKey: .date)
        try c.encodeDecimal(amount, forKey: .amount)
        try c.encodeIfPresent(batch, forKey: .batch)
    }
}

/// A trade of a file as you corrected it.
public struct TradeChange: Codable, Hashable, Sendable {
    /// The corrected trade; `nil` when you deleted it.
    public var trade: Trade?

    public init(_ trade: Trade?) { self.trade = trade }
}

/// What you said about money that no file explains (``Gap``).
public struct GapAnswer: Codable, Hashable, Sendable {
    public struct Kind: OpenEnum {
        public let rawValue: String
        public init(rawValue: String) { self.rawValue = rawValue }

        /// It was spent.
        public static let spent: Kind = "spent"
        /// It came in, such as pay.
        public static let cameIn: Kind = "cameIn"
        /// It moved to or from another account of yours.
        public static let moved: Kind = "moved"

        public static let knownValues: [Kind] = [.spent, .cameIn, .moved]
    }

    public var kind: Kind
    /// The amount it was about; `nil` for a gap between unknown balances.
    /// Once a file changes what's missing, the answer doesn't count anymore.
    public var difference: Decimal?

    public init(_ kind: Kind, difference: Decimal?) {
        self.kind = kind
        self.difference = difference
    }

    enum CodingKeys: String, CodingKey {
        case kind, difference
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.decode(Kind.self, forKey: .kind)
        difference = try c.decodeDecimalIfPresent(forKey: .difference)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(kind, forKey: .kind)
        try c.encodeDecimalIfPresent(difference, forKey: .difference)
    }
}

/// The days of an account that an answer is about, from the last known
/// balance to the next one.
public struct GapKey: Codable, Hashable, Comparable, Sendable {
    public var account: AccountID
    public var from: CalendarDate
    public var through: CalendarDate

    public init(account: AccountID, from: CalendarDate, through: CalendarDate) {
        self.account = account
        self.from = from
        self.through = through
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.account, lhs.from, lhs.through) < (rhs.account, rhs.from, rhs.through)
    }
}

/// Two transactions of different files that may be one payment.
public struct PaymentKey: Codable, Hashable, Comparable, Sendable {
    /// The earlier one.
    public let first: BankLineKey
    public let second: BankLineKey

    public init(_ one: BankLineKey, _ other: BankLineKey) {
        first = min(one, other)
        second = max(one, other)
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { (lhs.first, lhs.second) < (rhs.first, rhs.second) }
}

/// Your answer to "One payment or two?".
public struct PaymentAnswer: OpenEnum {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let onePayment: PaymentAnswer = "one"
    public static let twoPayments: PaymentAnswer = "two"

    public static let knownValues: [PaymentAnswer] = [.onePayment, .twoPayments]
}

extension BankLineKey: Codable {
    enum CodingKeys: String, CodingKey {
        case account, date, id
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(account: try c.decode(AccountID.self, forKey: .account),
                  date: try c.decode(CalendarDate.self, forKey: .date), id: try c.decode(BankLineID.self, forKey: .id))
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(account, forKey: .account)
        try c.encode(date, forKey: .date)
        try c.encode(id, forKey: .id)
    }
}
