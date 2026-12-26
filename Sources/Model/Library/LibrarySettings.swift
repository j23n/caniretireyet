/// `library.json`: the library's settings and schema version.
///
/// Settings that belong to one device (reminders, UI state) are stored on
/// that device, not here.
public struct LibrarySettings: Codable, Hashable, Sendable, KnownKeysProviding {
    /// The schema version this app writes. An app that finds a newer version
    /// opens the library read-only.
    ///
    /// - 1 to 3: test versions' formats, which this app can't upgrade
    ///   (Storage, `StorageError.missingMigration(from:)`).
    /// - 4: each account kind records its money one way (docs/ACCOUNTS.md):
    ///   brokerage, crypto and metals accounts record trades, cash and
    ///   savings values record money in and out, and savings values can
    ///   record their `interest`.
    /// - 5: a valuation stores what it saved, as `saved` (4's `flow`), only
    ///   where its account asks for it (``Account/asksForSaved``); account
    ///   kind `vehicle` is `belongings` and statement class `paidBack` is
    ///   `spending`; a return gives `real` or `medianReal`, not both; crypto
    ///   is priced from Yahoo Finance. Storage's migration upgrades version 4.
    public static let currentSchemaVersion = 5

    /// The library's schema version. Adding optional fields doesn't change it.
    public var schemaVersion: Int
    /// The currency net worth is reported in.
    public var baseCurrency: CurrencyCode
    /// The person the library belongs to.
    public var person: Person?
    /// The country you live in. It picks the default inflation index
    /// (``Library/effectiveInflationIndex``).
    public var taxResidence: CountryCode?
    /// The plan shown on the Overview, re-run at each check-in and saved as a
    /// baseline automatically at the first check-in of each year.
    public var mainPlan: PlanID?
    /// The consumer price index amounts are adjusted for inflation with,
    /// e.g. `hicp-ea`, when it isn't the default. As written; see
    /// ``Library/effectiveInflationIndex``.
    public var inflationIndex: IndexID?
    /// Spending categories of your own, and the app's own as you renamed,
    /// recolored or hid them (``SpendingCategory``); see
    /// ``allCategories``. Left out when there are none.
    public var categories: [SpendingCategory]?
    /// What each month's pay is for. `nil` while giving pay a job is off.
    public var payJobs: PayJobs?

    public init(
        schemaVersion: Int = LibrarySettings.currentSchemaVersion,
        baseCurrency: CurrencyCode = .eur,
        person: Person? = nil,
        taxResidence: CountryCode? = nil,
        mainPlan: PlanID? = nil,
        inflationIndex: IndexID? = nil,
        categories: [SpendingCategory]? = nil,
        payJobs: PayJobs? = nil
    ) {
        self.schemaVersion = schemaVersion
        self.baseCurrency = baseCurrency
        self.person = person
        self.taxResidence = taxResidence
        self.mainPlan = mainPlan
        self.inflationIndex = inflationIndex
        self.categories = categories
        self.payJobs = payJobs
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case schemaVersion, baseCurrency, person, taxResidence, mainPlan, inflationIndex, categories, payJobs
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try c.decode(Int.self, forKey: .schemaVersion)
        baseCurrency = try c.decode(CurrencyCode.self, forKey: .baseCurrency)
        person = try c.decodeIfPresent(Person.self, forKey: .person)
        taxResidence = try c.decodeIfPresent(CountryCode.self, forKey: .taxResidence)
        mainPlan = try c.decodeIfPresent(PlanID.self, forKey: .mainPlan)
        inflationIndex = try c.decodeIfPresent(IndexID.self, forKey: .inflationIndex)
        categories = try c.decodeIfPresent([SpendingCategory].self, forKey: .categories)
        payJobs = try c.decodeIfPresent(PayJobs.self, forKey: .payJobs)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(schemaVersion, forKey: .schemaVersion)
        try c.encode(baseCurrency, forKey: .baseCurrency)
        try c.encodeIfPresent(person, forKey: .person)
        try c.encodeIfPresent(taxResidence, forKey: .taxResidence)
        try c.encodeIfPresent(mainPlan, forKey: .mainPlan)
        try c.encodeIfPresent(inflationIndex, forKey: .inflationIndex)
        if let categories, !categories.isEmpty { try c.encode(categories, forKey: .categories) }
        try c.encodeIfPresent(payJobs, forKey: .payJobs)
    }
}

/// The person the library belongs to. Plans use the birth date for ages.
public struct Person: Codable, Hashable, Sendable, KnownKeysProviding {
    public var name: String?
    public var birthDate: CalendarDate?

    public init(name: String? = nil, birthDate: CalendarDate? = nil) {
        self.name = name
        self.birthDate = birthDate
    }

    /// Age in whole years on `date`, if the birth date is known.
    public func age(on date: CalendarDate) -> Int? {
        birthDate?.wholeYears(to: date)
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case name, birthDate
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }
}
