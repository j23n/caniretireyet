import Foundation

/// One line of the statement of a cash account, a savings account, a tax pot
/// or a credit card, or one thing paid from a wallet, kept so you can check and change it later (docs/IMPORT.md, "Lines"): a payment, a
/// salary, money moved to another of your accounts. Lines are records in
/// the monthly history files, next to valuations and trades, keyed by
/// account + date + ``id``; each keeps its own date, whatever check-ins
/// the account has.
///
/// What a line is (``statementClass``) is suggested by the import until
/// you confirm it (``isConfirmed``). A removed line (``isRemoved``) stays
/// in the file, so importing the same statement again doesn't bring it
/// back, but counts in nothing.
public struct BankLine: Hashable, Sendable, KeyedRecord, KnownKeysProviding {
    public var account: AccountID
    /// The day the bank booked it.
    public var date: CalendarDate
    /// Unique among the account's lines on its date. An imported line's is
    /// made from the line (``BankLineID/stable(account:date:amount:text:ordinal:)``),
    /// so importing the file again finds it and keeps your changes.
    public var id: BankLineID
    /// Money in positive, money out negative, in the account's currency. On
    /// a credit card a purchase is negative and paying the card positive.
    public var amount: Decimal
    /// The bank's text for the line: its description and counterparty, as
    /// the file writes them. Empty for a line typed by hand without one.
    public var text: String
    /// What the line is: income, spending, tax, interest, a one-off, money
    /// moved between your accounts, or not counted (``StatementClass/ignore``).
    public var statementClass: StatementClass
    /// For money moved between your accounts (``StatementClass/transfer``):
    /// the other account, when it's known. For spending that pays a debt:
    /// the credit card, loan or mortgage paid.
    public var otherAccount: AccountID?
    /// For spending (``StatementClass/spending``): the category it's sorted
    /// into (``SpendingCategory``), suggested by the import until the line
    /// is confirmed. Without one, it's spending not sorted.
    public var category: CategoryID?
    /// How the line divides over categories, when you split it: at least
    /// two parts, which add up to ``amount``. ``category`` is then the
    /// largest part's, so an app that doesn't know parts counts the line
    /// there. Read them with ``countedParts``.
    public var parts: [LinePart]?
    /// Your note.
    public var note: String?
    /// Whether you removed it, such as a duplicate: it counts in nothing.
    /// Stored only when true.
    public var removed: Bool?
    /// Whether you confirmed what it is; otherwise it's the import's
    /// suggestion. Stored only when true.
    public var confirmed: Bool?
    /// Where the line came from: `import`, or `manual` for one typed in.
    public var source: DataSource?
    /// Which import added it. `nil` for one typed in, and for lines imported
    /// before this was kept.
    public var importMark: ImportMark?
    /// Whether you said that it's a payment of its own, and not another line
    /// that's in twice. Stored only when true.
    public var separate: Bool?

    public init(
        account: AccountID, date: CalendarDate, id: BankLineID, amount: Decimal, text: String = "",
        statementClass: StatementClass, otherAccount: AccountID? = nil, category: CategoryID? = nil,
        note: String? = nil, removed: Bool? = nil, confirmed: Bool? = nil, source: DataSource? = nil,
        importMark: ImportMark? = nil, separate: Bool? = nil, parts: [LinePart]? = nil
    ) {
        self.account = account
        self.date = date
        self.id = id
        self.amount = amount
        self.text = text
        self.statementClass = statementClass
        self.otherAccount = otherAccount
        self.category = category
        self.note = note
        self.removed = removed
        self.confirmed = confirmed
        self.source = source
        self.importMark = importMark
        self.separate = separate
        self.parts = parts
    }

    public var key: BankLineKey { BankLineKey(account: account, date: date, id: id) }

    /// Whether you removed the line (``removed``).
    public var isRemoved: Bool { removed ?? false }

    /// Whether you confirmed what the line is (``confirmed``).
    public var isConfirmed: Bool { confirmed ?? false }

    /// Whether you said it's a payment of its own (``separate``).
    public var isSeparate: Bool { separate ?? false }

    /// The category the line's spending counts in: ``category`` while the
    /// line is spending and not removed; `nil` otherwise, and for spending
    /// not sorted.
    public var spendingCategory: CategoryID? {
        statementClass == .spending && !isRemoved ? category : nil
    }

    /// The parts the line counts as: ``parts``, while there are at least
    /// two, all on the line's side of zero, that add up to its amount, and
    /// ``category`` is the largest one's. Empty otherwise, and the line
    /// counts whole in its category: an app that doesn't know parts may
    /// have changed that and left them.
    public var countedParts: [LinePart] {
        guard let parts, parts.count > 1, statementClass == .spending || statementClass == .transfer, !isRemoved,
              parts.allSatisfy({ $0.amount != 0 && ($0.amount > 0) == (amount > 0) }),
              parts.reduce(Decimal(0), { $0 + $1.amount }) == amount,
              LinePart.largest(of: parts)?.category == category else { return [] }
        return parts
    }

    /// Divides the line into `parts`, and sorts it into the largest one's
    /// category.
    public mutating func split(into parts: [LinePart]) {
        self.parts = parts
        category = LinePart.largest(of: parts)?.category
    }
}

/// A part of a bank line that counts in a category of its own
/// (``BankLine/parts``).
public struct LinePart: Hashable, Sendable, KnownKeysProviding {
    /// In the account's currency, with the line's sign: money out negative.
    public var amount: Decimal
    public var category: CategoryID

    public init(amount: Decimal, category: CategoryID) {
        self.amount = amount
        self.category = category
    }

    /// The part with the most money, the first of several.
    public static func largest(of parts: [LinePart]) -> LinePart? {
        parts.reduce(nil) { largest, part in
            guard let largest, abs(part.amount) <= abs(largest.amount) else { return part }
            return largest
        }
    }
}

extension LinePart: Codable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case amount, category
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        amount = try c.decodeDecimal(forKey: .amount)
        category = try c.decode(CategoryID.self, forKey: .category)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encodeDecimal(amount, forKey: .amount)
        try c.encode(category, forKey: .category)
    }
}

extension BankLine: Codable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case account, date, id, amount, text
        case statementClass = "class"
        case otherAccount, category, note, removed, confirmed, source
        case importMark = "import"
        case separate, parts
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        account = try c.decode(AccountID.self, forKey: .account)
        date = try c.decode(CalendarDate.self, forKey: .date)
        id = try c.decode(BankLineID.self, forKey: .id)
        amount = try c.decodeDecimal(forKey: .amount)
        text = try c.decodeIfPresent(String.self, forKey: .text) ?? ""
        statementClass = try c.decode(StatementClass.self, forKey: .statementClass)
        otherAccount = try c.decodeIfPresent(AccountID.self, forKey: .otherAccount)
        category = try c.decodeIfPresent(CategoryID.self, forKey: .category)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        removed = try c.decodeIfPresent(Bool.self, forKey: .removed)
        confirmed = try c.decodeIfPresent(Bool.self, forKey: .confirmed)
        source = try c.decodeIfPresent(DataSource.self, forKey: .source)
        importMark = try c.decodeIfPresent(ImportMark.self, forKey: .importMark)
        separate = try c.decodeIfPresent(Bool.self, forKey: .separate)
        parts = try c.decodeIfPresent([LinePart].self, forKey: .parts)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(account, forKey: .account)
        try c.encode(date, forKey: .date)
        try c.encode(id, forKey: .id)
        try c.encodeDecimal(amount, forKey: .amount)
        if !text.isEmpty { try c.encode(text, forKey: .text) }
        try c.encode(statementClass, forKey: .statementClass)
        try c.encodeIfPresent(otherAccount, forKey: .otherAccount)
        try c.encodeIfPresent(category, forKey: .category)
        try c.encodeIfPresent(note, forKey: .note)
        if isRemoved { try c.encode(true, forKey: .removed) }
        if isConfirmed { try c.encode(true, forKey: .confirmed) }
        try c.encodeIfPresent(source, forKey: .source)
        try c.encodeIfPresent(importMark, forKey: .importMark)
        if isSeparate { try c.encode(true, forKey: .separate) }
        if let parts, !parts.isEmpty { try c.encode(parts, forKey: .parts) }
    }
}

/// A bank line's key: account + date + line ID.
public struct BankLineKey: Hashable, Comparable, Sendable, CustomStringConvertible {
    public var date: CalendarDate
    public var account: AccountID
    public var id: BankLineID

    public init(account: AccountID, date: CalendarDate, id: BankLineID) {
        self.account = account
        self.date = date
        self.id = id
    }

    public static func < (lhs: Self, rhs: Self) -> Bool {
        (lhs.date, lhs.account, lhs.id) < (rhs.date, rhs.account, rhs.id)
    }

    /// `2026-03-12 conto-fineco k3q7vz2m`
    public var description: String { "\(date) \(account) \(id)" }
}

/// The ID of a bank line: a slug, unique among its account's lines on its
/// date. An imported line's is stable (``stable(account:date:amount:text:ordinal:)``);
/// a line typed in gets a random one, like a trade's (``TradeID/random()``).
public struct BankLineID: StringValue {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    /// A new random ID of 8 lowercase base32 characters.
    public static func random() -> BankLineID {
        BankLineID(rawValue: TradeID.random().rawValue)
    }

    /// A stable ID for an imported line: 8 lowercase base32 characters made
    /// from a hash of its account, date, amount (in its exact file form) and
    /// text, and `ordinal`, its position among the file's lines with all of
    /// these equal, from 0, so two identical payments on one day stay two
    /// lines. Importing the same file again gives the same IDs.
    public static func stable(account: AccountID, date: CalendarDate, amount: Decimal, text: String,
                              ordinal: Int = 0) -> BankLineID {
        BankLineID(rawValue: TradeID.hashed([
            "line", account.rawValue, date.description, amount.fileString, text, String(ordinal),
        ]))
    }
}

/// What statement lines add to a value's money in, money out, one-off, tax
/// and interest (docs/IMPORT.md, "Classes"), added up.
public struct LineAmounts: Hashable, Sendable {
    public var moneyIn: Decimal = 0
    /// Lowered by money paid back, so it can be below zero.
    public var moneyOut: Decimal = 0
    public var oneOff: Decimal = 0
    /// Tax paid, lowered by a refund: part of money out.
    public var tax: Decimal = 0
    public var interest: Decimal = 0

    public init(moneyIn: Decimal = 0, moneyOut: Decimal = 0, oneOff: Decimal = 0, tax: Decimal = 0,
                interest: Decimal = 0) {
        self.moneyIn = moneyIn
        self.moneyOut = moneyOut
        self.oneOff = oneOff
        self.tax = tax
        self.interest = interest
    }

    /// What one line of `amount` (money in positive) adds. Income that came
    /// in is money in, and so is interest unless the account records
    /// interest (`recordsInterest`); a one-off that came in is a one-off.
    /// Money in that is spending lowers money out. Any of them that went
    /// out is money out. Tax is money out and tax both ways: paid, it adds
    /// to them; refunded, it lowers them. A transfer, a line not counted and
    /// a class this version doesn't know add nothing.
    public init(_ statementClass: StatementClass, amount: Decimal, recordsInterest: Bool) {
        switch statementClass {
        case .interest where recordsInterest: interest = amount
        case .income, .interest, .oneOff:
            if amount < 0 {
                moneyOut = -amount
            } else if statementClass == .oneOff {
                oneOff = amount
            } else {
                moneyIn = amount
            }
        case .spending: moneyOut = -amount
        case .tax:
            moneyOut = -amount
            tax = -amount
        default: break
        }
    }

    /// Both added up.
    public static func + (lhs: Self, rhs: Self) -> Self {
        LineAmounts(moneyIn: lhs.moneyIn + rhs.moneyIn, moneyOut: lhs.moneyOut + rhs.moneyOut,
                    oneOff: lhs.oneOff + rhs.oneOff, tax: lhs.tax + rhs.tax, interest: lhs.interest + rhs.interest)
    }

    /// What was spent: money out less the tax in it.
    public var spent: Decimal { moneyOut - tax }
}

extension BankLine {
    /// What the line adds to its value's amounts (``LineAmounts``): nothing
    /// once it's removed.
    public func amounts(recordsInterest: Bool) -> LineAmounts {
        isRemoved ? LineAmounts() : LineAmounts(statementClass, amount: amount, recordsInterest: recordsInterest)
    }
}
