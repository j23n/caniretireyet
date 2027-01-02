import Foundation

/// `accounts/<id>.json`: an account, open or closed. Its history lives in the
/// monthly files and refers to it by ID.
public struct Account: Hashable, Sendable, Identifiable, KnownKeysProviding {
    /// The slug; same as the file name.
    public var id: AccountID
    /// Display name. Change it whenever you like.
    public var name: String
    public var kind: AccountKind
    /// The currency of this account's balances and cash.
    public var currency: CurrencyCode
    /// The first day the account counts toward net worth.
    public var opened: CalendarDate
    /// The last day it counts. `nil` while the account is active.
    public var closed: CalendarDate?
    /// The bank or broker.
    public var institution: String?
    /// The institution's country.
    public var country: CountryCode?
    /// `valuation` as written in the file. See ``valuationMode`` for the effective value.
    public var valuation: ValuationMode?
    /// The asset mix of a balance account, as written. See ``effectiveAssetClasses``.
    public var assetClasses: AssetMix?
    /// The age from which plans can draw on the account, e.g. 60 for a
    /// pension fund; `nil` when it can be drawn at any age.
    public var availableFromAge: Int?
    /// `includeIn` as written. See ``includedInNetWorth`` and ``includedInPlan``.
    public var includeIn: IncludeIn?
    /// The account that replaced this one, so charts stay continuous.
    public var successor: AccountID?
    /// Free-form tags. Omitted from the file when empty.
    public var tags: [String]
    /// Free-form notes.
    public var notes: String?
    /// The share of its value a belongings account is estimated to lose a
    /// year, such as `0.15` for a car, above 0 and below 1: after each
    /// value, its value on a later day is estimated from it until the next
    /// value is typed. `nil` means it keeps its value until then. Other
    /// kinds ignore it.
    public var depreciation: Decimal?
    /// `values` as written in the file: where a balance account's values
    /// come from. See ``effectiveValues`` and ``acceptsTypedValues``.
    public var values: ValueEntry?
    /// The share of every amount plans take from the account that goes to
    /// tax, from 0 to 1, set by hand, such as `0.2` for money taxed as income
    /// when it comes out. Set, the account is pre-tax money: plans tax what
    /// they take from it at this rate in place of the plan's rate on
    /// investments. `nil` means it's taxed like any other investment.
    public var withdrawalTaxRate: Decimal?
    /// The last day you said there was nothing to record in an account that
    /// records trades: nothing bought, sold, paid in or taken out since its
    /// latest trade. `nil` when you never did. Other accounts ignore it: the
    /// same balance is a value of theirs.
    public var noTradesThrough: CalendarDate?
    /// The day from which the account asks for a new value again, once you
    /// said there's none yet, such as before a pension's next statement. Its
    /// latest value stays as old as it is. `nil` when it asks as usual.
    public var asksAgain: CalendarDate?

    public init(
        id: AccountID, name: String, kind: AccountKind, currency: CurrencyCode, opened: CalendarDate,
        closed: CalendarDate? = nil, institution: String? = nil, country: CountryCode? = nil,
        valuation: ValuationMode? = nil, assetClasses: AssetMix? = nil, availableFromAge: Int? = nil,
        includeIn: IncludeIn? = nil, successor: AccountID? = nil, tags: [String] = [],
        notes: String? = nil, depreciation: Decimal? = nil, values: ValueEntry? = nil,
        withdrawalTaxRate: Decimal? = nil, noTradesThrough: CalendarDate? = nil, asksAgain: CalendarDate? = nil
    ) {
        self.id = id
        self.name = name
        self.kind = kind
        self.currency = currency
        self.opened = opened
        self.closed = closed
        self.institution = institution
        self.country = country
        self.valuation = valuation
        self.assetClasses = assetClasses
        self.availableFromAge = availableFromAge
        self.includeIn = includeIn
        self.successor = successor
        self.tags = tags
        self.notes = notes
        self.depreciation = depreciation
        self.values = values
        self.withdrawalTaxRate = withdrawalTaxRate
        self.noTradesThrough = noTradesThrough
        self.asksAgain = asksAgain
    }
}

// MARK: - Defaults and lifecycle

extension Account {
    /// How valuations are recorded: `valuation` if set, otherwise the
    /// default for the kind (brokerage, crypto and metals record trades).
    public var valuationMode: ValuationMode {
        valuation ?? kind.defaultValuationMode
    }

    /// Whether the account's holdings come from its trades
    /// (``ValuationMode/trades``) rather than from its valuations.
    public var recordsTrades: Bool {
        valuationMode == .trades
    }

    /// Whether a valuation's `saved` is information the account's records
    /// can't give: a balance whose kind asks for it (``SavedRule/ask``:
    /// pension funds, TFR, property, other). Only then is it stored.
    /// Every other account's is worked out from its records (its balances,
    /// interest or trades), so a missing one means "computed".
    public var asksForSaved: Bool {
        !recordsTrades && kind.savedRule == .ask
    }

    /// Whether `valuation`'s `saved` is information its records can't
    /// give: an account that ``asksForSaved``, or a value typed by hand
    /// (`source: manual`) of an investment account recorded as a balance,
    /// whose change is what was added and what markets did. Such a value
    /// records what was added, and without it what it saved is unknown.
    /// An imported balance of an investment account still saves its whole
    /// change.
    public func asksForSaved(of valuation: Valuation) -> Bool {
        asksForSaved || (!recordsTrades && kind.isInvestment && valuation.source == .manual)
    }

    /// Whether a value typed by hand for this account records what was
    /// added since the value before (`saved`, *You added* or *Paid in*):
    /// pension funds, TFR, property, other accounts and investments, all
    /// recorded as a balance (``asksForSaved(of:)``). The rest of the
    /// change is markets.
    public var typedValuesRecordSaved: Bool {
        !recordsTrades && (kind.savedRule == .ask || kind.isInvestment)
    }

    /// The asset mix for a balance account: `assetClasses` if set, otherwise
    /// the default for the kind (cash → cash, property → real estate), or
    /// `nil` when there is none (holdings take their mix from instruments).
    public var effectiveAssetClasses: AssetMix? {
        assetClasses ?? kind.defaultAssetClasses
    }

    /// Whether the account counts toward net worth (default true, false
    /// for a tax pot: ``AccountKind/isIncludedByDefault``).
    public var includedInNetWorth: Bool {
        includeIn?.netWorth ?? kind.isIncludedByDefault
    }

    /// Whether the planner includes the account (default true, false for
    /// a tax pot: ``AccountKind/isIncludedByDefault``).
    public var includedInPlan: Bool {
        includeIn?.plan ?? kind.isIncludedByDefault
    }

    /// Whether it's a spending account: its money in and out counts toward
    /// the month (docs/ACCOUNTS.md, "Counted in Spending"). By default a
    /// current account or a credit card is, and any other isn't
    /// (``AccountKind/isSpendingAccountByDefault``).
    public var isSpendingAccount: Bool {
        includeIn?.spending ?? kind.isSpendingAccountByDefault
    }

    /// Makes it a spending account or not, which its file says only
    /// when that isn't its kind's default.
    public mutating func setSpendingAccount(_ isOn: Bool) {
        var included = includeIn ?? IncludeIn()
        included.spending = isOn == kind.isSpendingAccountByDefault ? nil : isOn
        includeIn = included == IncludeIn() ? nil : included
    }

    /// Where the account's values come from: `values` if set, otherwise
    /// ``ValueEntry/imported``.
    public var effectiveValues: ValueEntry {
        values ?? .imported
    }

    /// Whether its values can be switched to typed by hand: a balance
    /// account of a kind that takes them (``AccountKind/takesTypedValues``).
    /// Current accounts, credit cards, tax pots and accounts that record
    /// trades stay import-only, so their money in and out keep coming from
    /// statements.
    public var offersTypedValues: Bool {
        kind.takesTypedValues && valuationMode == .balance
    }

    /// Whether a typed value of it that lacks what moved turns Trends off
    /// (``Library/typedValuesTurnOffTrends(_:)``): an open savings or
    /// investment account in net worth, set to typed values. Trends stands
    /// on the money in and out and the money invested, which such a value
    /// records only with what moved; an account out of net worth isn't
    /// counted there. A starting estimate doesn't: it's a round amount
    /// until it's replaced.
    public var typedValuesCountInTrends: Bool {
        !isClosed && !isStartingEstimate && includedInNetWorth && offersTypedValues && effectiveValues == .typed
            && (kind == .savings || kind.isInvestment)
    }

    /// Whether a value typed by hand for this account records what came in,
    /// what went out and the interest (`moneyIn`, `moneyOut`, `interest`):
    /// savings recorded as a balance. With them, Trends counts its pay
    /// and its interest as a statement's would.
    public var typedValuesRecordMoneyInOut: Bool {
        !recordsTrades && kind == .savings
    }

    /// Whether `valuation`, typed by hand (`source: manual`), lacks what
    /// moved since the value before, which every typed value after an
    /// account's first records, 0 when nothing did: what was added
    /// (``typedValuesRecordSaved``), or what came in, went out and the
    /// interest (``typedValuesRecordMoneyInOut``). An imported value, and
    /// a value of a kind that records a balance only, lacks nothing.
    public func typedValueLacksWhatMoved(_ valuation: Valuation) -> Bool {
        guard valuation.source == .manual else { return false }
        if typedValuesRecordMoneyInOut {
            return valuation.moneyIn == nil || valuation.moneyOut == nil || valuation.interest == nil
        }
        return typedValuesRecordSaved && valuation.saved == nil
    }

    /// Whether a balance can be typed for it by hand: an account that
    /// ``offersTypedValues`` and has `values` set to ``ValueEntry/typed``,
    /// or an open starting estimate of any kind (``isStartingEstimate``),
    /// so its round amount can be corrected.
    public var acceptsTypedValues: Bool {
        (offersTypedValues && effectiveValues == .typed) || (isStartingEstimate && !isClosed)
    }

    /// The tag that marks an account as a starting estimate: an account
    /// first launch made from a round amount.
    public static let startingEstimateTag = "estimate"

    /// Whether first launch made it from a round amount
    /// (``startingEstimateTag``).
    public var isStartingEstimate: Bool {
        tags.contains(Self.startingEstimateTag)
    }

    /// Whether the account has been closed.
    public var isClosed: Bool {
        closed != nil
    }

    /// Whether the account is open on at least one day from `start`
    /// through `end`: opened by `end` and not closed before `start`.
    public func isOpen(onAnyDayFrom start: CalendarDate, through end: CalendarDate) -> Bool {
        opened <= end && (closed.map { $0 >= start } ?? true)
    }

    /// Whether the account counts on `date`: between `opened` and `closed`,
    /// both inclusive.
    public func isOpen(on date: CalendarDate) -> Bool {
        date >= opened && (closed.map { date <= $0 } ?? true)
    }
}

// MARK: - Codable

extension Account: Codable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, name, kind, currency, opened, closed, institution, country, valuation, assetClasses,
             availableFromAge, includeIn, successor, tags, notes, depreciation, values, withdrawalTaxRate,
             noTradesThrough, asksAgain
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(AccountID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        kind = try c.decode(AccountKind.self, forKey: .kind)
        currency = try c.decode(CurrencyCode.self, forKey: .currency)
        opened = try c.decode(CalendarDate.self, forKey: .opened)
        closed = try c.decodeIfPresent(CalendarDate.self, forKey: .closed)
        institution = try c.decodeIfPresent(String.self, forKey: .institution)
        country = try c.decodeIfPresent(CountryCode.self, forKey: .country)
        valuation = try c.decodeIfPresent(ValuationMode.self, forKey: .valuation)
        assetClasses = try c.decodeIfPresent(AssetMix.self, forKey: .assetClasses)
        availableFromAge = try c.decodeIfPresent(Int.self, forKey: .availableFromAge)
        includeIn = try c.decodeIfPresent(IncludeIn.self, forKey: .includeIn)
        successor = try c.decodeIfPresent(AccountID.self, forKey: .successor)
        tags = try c.decodeArray([String].self, forKey: .tags)
        notes = try c.decodeIfPresent(String.self, forKey: .notes)
        depreciation = try c.decodeDecimalIfPresent(forKey: .depreciation)
        values = try c.decodeIfPresent(ValueEntry.self, forKey: .values)
        withdrawalTaxRate = try c.decodeDecimalIfPresent(forKey: .withdrawalTaxRate)
        noTradesThrough = try c.decodeIfPresent(CalendarDate.self, forKey: .noTradesThrough)
        asksAgain = try c.decodeIfPresent(CalendarDate.self, forKey: .asksAgain)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encode(kind, forKey: .kind)
        try c.encode(currency, forKey: .currency)
        try c.encode(opened, forKey: .opened)
        try c.encodeIfPresent(closed, forKey: .closed)
        try c.encodeIfPresent(institution, forKey: .institution)
        try c.encodeIfPresent(country, forKey: .country)
        try c.encodeIfPresent(valuation, forKey: .valuation)
        try c.encodeIfPresent(assetClasses, forKey: .assetClasses)
        try c.encodeIfPresent(availableFromAge, forKey: .availableFromAge)
        try c.encodeIfPresent(includeIn, forKey: .includeIn)
        try c.encodeIfPresent(successor, forKey: .successor)
        try c.encodeIfNotEmpty(tags, forKey: .tags)
        try c.encodeIfPresent(notes, forKey: .notes)
        try c.encodeDecimalIfPresent(depreciation, forKey: .depreciation)
        try c.encodeIfPresent(values, forKey: .values)
        try c.encodeDecimalIfPresent(withdrawalTaxRate, forKey: .withdrawalTaxRate)
        try c.encodeIfPresent(noTradesThrough, forKey: .noTradesThrough)
        try c.encodeIfPresent(asksAgain, forKey: .asksAgain)
    }
}

/// An account's `includeIn` object: `{ "netWorth": true, "plan": false }`.
/// An absent flag follows the account's kind (``Account/includedInNetWorth``,
/// ``Account/includedInPlan``, ``Account/isSpendingAccount``).
public struct IncludeIn: Codable, Hashable, Sendable, KnownKeysProviding {
    public var netWorth: Bool?
    public var plan: Bool?
    /// Whether its money in and out counts in Spending; `budget` in the file.
    public var spending: Bool?

    public init(netWorth: Bool? = nil, plan: Bool? = nil, spending: Bool? = nil) {
        self.netWorth = netWorth
        self.plan = plan
        self.spending = spending
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case netWorth, plan
        case spending = "budget"
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }
}
