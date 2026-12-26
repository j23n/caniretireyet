import Foundation

/// What an account was worth on a date: either a `balance`, or `positions`
/// plus optional `cash`. Values carry forward until the next valuation.
///
/// Either part can be absent: a valuation with neither is worth zero.
public struct Valuation: Hashable, Sendable, KeyedRecord, KnownKeysProviding {
    public var account: AccountID
    public var date: CalendarDate
    /// One amount in the account's currency, negative for debts.
    public var balance: Decimal?
    /// Cash held alongside positions, in the account's currency.
    public var cash: Decimal?
    /// Quantities held. Omitted from the file when empty.
    public var positions: [Position]
    /// What was saved: net money added (+) or taken out (−) since the
    /// account's previous valuation, in the account's currency. Stored only
    /// where the value asks for it (``Account/asksForSaved(of:)``: pension
    /// funds, TFR, property and other accounts, and an investment's value
    /// typed by hand); `nil` means unknown there, and worked out from the
    /// records everywhere else.
    public var saved: Decimal?
    /// Money that arrived from outside the tracked accounts since the
    /// account's previous valuation (salary, refunds), in the account's
    /// currency. Transfers between tracked accounts aren't counted. `nil`
    /// means not tracked. Only cash and savings accounts record it.
    public var moneyIn: Decimal?
    /// Money that left the tracked accounts since the account's previous
    /// valuation (spending, credit card payments), in the account's
    /// currency. Transfers between tracked accounts aren't counted, apart
    /// from payments of a debt (a credit card, a loan, a mortgage). `nil`
    /// means not recorded.
    public var moneyOut: Decimal?
    /// Money that arrived from outside the tracked accounts since the
    /// account's previous valuation that is neither income nor paid back,
    /// such as an inheritance or the sale of something you didn't track,
    /// in the account's currency. The savings rate leaves it out of what
    /// was saved, so it's neither came in nor spent. `nil` means none.
    /// Only cash and savings accounts record it, with money in and out.
    public var oneOff: Decimal?
    /// The part of money out that was tax paid since the account's previous
    /// valuation, such as a yearly income tax bill paid from a current
    /// account, in the account's currency; negative for a refund, which
    /// lowers money out. The savings rate takes it off what came in, so tax
    /// isn't spent. `nil` means none. Only cash and savings accounts record
    /// it, with money in and out; a tax pot's tax is what moved into it.
    public var tax: Decimal?
    /// The interest a savings account earned since its previous valuation,
    /// in the account's currency; what it saved is the change minus it. `nil`
    /// means none was recorded. Only savings accounts record it.
    public var interest: Decimal?
    public var note: String?
    /// Whether you brought the account up to date between two check-ins, so
    /// its date isn't one (``Library/checkInDates``). Written only when true.
    public var betweenCheckIns: Bool
    /// Where the values came from, e.g. `import`.
    public var source: DataSource?

    public init(
        account: AccountID, date: CalendarDate, balance: Decimal? = nil, cash: Decimal? = nil,
        positions: [Position] = [], saved: Decimal? = nil, moneyIn: Decimal? = nil, moneyOut: Decimal? = nil,
        oneOff: Decimal? = nil, tax: Decimal? = nil, interest: Decimal? = nil, note: String? = nil,
        source: DataSource? = nil, betweenCheckIns: Bool = false
    ) {
        self.account = account
        self.date = date
        self.balance = balance
        self.cash = cash
        self.positions = positions
        self.saved = saved
        self.moneyIn = moneyIn
        self.moneyOut = moneyOut
        self.oneOff = oneOff
        self.tax = tax
        self.interest = interest
        self.note = note
        self.source = source
        self.betweenCheckIns = betweenCheckIns
    }

    public var key: ValuationKey { ValuationKey(account: account, date: date) }

    /// Whether this valuation has money in or out (either one).
    public var hasMoneyInOut: Bool { moneyIn != nil || moneyOut != nil }

    /// Whether this valuation records a balance. If it also lists positions,
    /// the balance wins.
    public var isBalance: Bool { balance != nil }

    /// Whether this valuation records holdings: no balance, and cash or positions.
    public var isHoldings: Bool { balance == nil && (cash != nil || !positions.isEmpty) }

    /// The position in `instrument`, if any.
    public func position(for instrument: InstrumentID) -> Position? {
        positions.first { $0.instrument == instrument }
    }
}

extension Valuation: Codable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case account, date, balance, cash, positions, saved, moneyIn, moneyOut, oneOff, tax, interest, note, source,
             betweenCheckIns
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        account = try c.decode(AccountID.self, forKey: .account)
        date = try c.decode(CalendarDate.self, forKey: .date)
        balance = try c.decodeDecimalIfPresent(forKey: .balance)
        cash = try c.decodeDecimalIfPresent(forKey: .cash)
        positions = try c.decodeArray([Position].self, forKey: .positions)
        saved = try c.decodeDecimalIfPresent(forKey: .saved)
        moneyIn = try c.decodeDecimalIfPresent(forKey: .moneyIn)
        moneyOut = try c.decodeDecimalIfPresent(forKey: .moneyOut)
        oneOff = try c.decodeDecimalIfPresent(forKey: .oneOff)
        tax = try c.decodeDecimalIfPresent(forKey: .tax)
        interest = try c.decodeDecimalIfPresent(forKey: .interest)
        note = try c.decodeIfPresent(String.self, forKey: .note)
        source = try c.decodeIfPresent(DataSource.self, forKey: .source)
        betweenCheckIns = try c.decodeIfPresent(Bool.self, forKey: .betweenCheckIns) ?? false
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(account, forKey: .account)
        try c.encode(date, forKey: .date)
        try c.encodeDecimalIfPresent(balance, forKey: .balance)
        try c.encodeDecimalIfPresent(cash, forKey: .cash)
        try c.encodeIfNotEmpty(positions, forKey: .positions)
        try c.encodeDecimalIfPresent(saved, forKey: .saved)
        try c.encodeDecimalIfPresent(moneyIn, forKey: .moneyIn)
        try c.encodeDecimalIfPresent(moneyOut, forKey: .moneyOut)
        try c.encodeDecimalIfPresent(oneOff, forKey: .oneOff)
        try c.encodeDecimalIfPresent(tax, forKey: .tax)
        try c.encodeDecimalIfPresent(interest, forKey: .interest)
        try c.encodeIfPresent(note, forKey: .note)
        try c.encodeIfPresent(source, forKey: .source)
        if betweenCheckIns { try c.encode(true, forKey: .betweenCheckIns) }
    }
}

/// A quantity of an instrument held in an account.
public struct Position: Hashable, Sendable, KnownKeysProviding {
    public var instrument: InstrumentID
    /// In the instrument's `unit`.
    public var quantity: Decimal
    /// The total purchase cost of the position in the account's currency
    /// (*valore di carico*). `nil` means unknown.
    public var costBasis: Decimal?

    public init(instrument: InstrumentID, quantity: Decimal, costBasis: Decimal? = nil) {
        self.instrument = instrument
        self.quantity = quantity
        self.costBasis = costBasis
    }
}

extension Position: Codable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case instrument, quantity, costBasis
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        instrument = try c.decode(InstrumentID.self, forKey: .instrument)
        quantity = try c.decodeDecimal(forKey: .quantity)
        costBasis = try c.decodeDecimalIfPresent(forKey: .costBasis)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(instrument, forKey: .instrument)
        try c.encodeDecimal(quantity, forKey: .quantity)
        try c.encodeDecimalIfPresent(costBasis, forKey: .costBasis)
    }
}

/// Where a record's values came from.
public struct DataSource: OpenEnum {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    /// Typed in by hand.
    public static let manual: DataSource = "manual"
    /// Written by the importer.
    public static let `import`: DataSource = "import"
    /// European Central Bank reference rates.
    public static let ecb: DataSource = "ecb"
    public static let eurostat: DataSource = "eurostat"
    public static let yahoo: DataSource = "yahoo"
    public static let coingecko: DataSource = "coingecko"
    public static let goldAPI: DataSource = "gold-api"
    /// The US Bureau of Labor Statistics: the United States' consumer price index.
    public static let bls: DataSource = "bls"
    /// The UK Office for National Statistics: the United Kingdom's consumer price index.
    public static let ons: DataSource = "ons"

    public static let knownValues: [DataSource] = [
        .manual, .import, .ecb, .eurostat, .yahoo, .coingecko, .goldAPI, .bls, .ons,
    ]
}
