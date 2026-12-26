import Foundation

/// What money can be for, when pay gets a job (``PayJobs``).
public enum JobTarget: Hashable, Sendable {
    /// Spending on a group of categories.
    case group(CategoryID)
    /// Spending on no group in particular ("Everything else").
    case everythingElse
    /// Money on its way to an account off budget, such as a brokerage account.
    case account(AccountID)
    /// A one-off the main plan has, by its name (``PlanEvent/name``).
    case event(String)
    /// Tax still to pay or to set aside.
    case tax
    /// Money for whatever comes.
    case cushion
}

/// An amount for each of several ``JobTarget``s, in the base currency. What
/// isn't in it has none.
public struct JobAmounts: Hashable, Sendable, KnownKeysProviding {
    /// The amounts, none of them zero.
    public private(set) var amounts: [JobTarget: Decimal]

    public init(_ amounts: [JobTarget: Decimal] = [:]) {
        self.amounts = amounts.filter { $0.value != 0 }
    }

    public subscript(target: JobTarget) -> Decimal {
        get { amounts[target] ?? 0 }
        set { amounts[target] = newValue == 0 ? nil : newValue }
    }

    public var total: Decimal { amounts.values.reduce(0, +) }
    public var isEmpty: Bool { amounts.isEmpty }
}

extension JobAmounts: Codable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case groups, rest, accounts, events, tax, cushion
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        var amounts: [JobTarget: Decimal] = [:]
        func read(_ key: CodingKeys, _ target: (String) -> JobTarget) throws {
            guard c.contains(key) else { return }
            let named = try c.nestedContainer(keyedBy: AnyCodingKey.self, forKey: key)
            for name in named.allKeys { amounts[target(name.stringValue)] = try named.decodeDecimal(forKey: name) }
        }
        try read(.groups) { .group(CategoryID(rawValue: $0)) }
        try read(.accounts) { .account(AccountID(rawValue: $0)) }
        try read(.events) { .event($0) }
        amounts[.everythingElse] = try c.decodeDecimalIfPresent(forKey: .rest)
        amounts[.tax] = try c.decodeDecimalIfPresent(forKey: .tax)
        amounts[.cushion] = try c.decodeDecimalIfPresent(forKey: .cushion)
        self.init(amounts)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        var named: [CodingKeys: [String: Decimal]] = [:]
        for (target, amount) in amounts {
            switch target {
            case .group(let id): named[.groups, default: [:]][id.rawValue] = amount
            case .account(let id): named[.accounts, default: [:]][id.rawValue] = amount
            case .event(let name): named[.events, default: [:]][name] = amount
            case .everythingElse: try c.encodeDecimal(amount, forKey: .rest)
            case .tax: try c.encodeDecimal(amount, forKey: .tax)
            case .cushion: try c.encodeDecimal(amount, forKey: .cushion)
            }
        }
        for (key, amounts) in named {
            var names = c.nestedContainer(keyedBy: AnyCodingKey.self, forKey: key)
            for (name, amount) in amounts { try names.encodeDecimal(amount, forKey: AnyCodingKey(name)) }
        }
    }
}

/// Giving pay a job (docs/PROGRESS.md, "Giving pay a job"): what each
/// month's pay is for, once it's in. Off without it
/// (``LibrarySettings/payJobs``). What's left for each job isn't stored: it
/// follows from these amounts and the bank lines (Tracker, `PayPlan`).
public struct PayJobs: Hashable, Sendable, KnownKeysProviding {
    /// The first month whose pay gets a job.
    public var since: YearMonth
    /// What each target had when ``since`` began. The cushion isn't in it:
    /// it's whatever has no other job.
    public var start: JobAmounts
    /// What was given in each month, less what was taken back. Money moved
    /// from one job to another is in both, once below zero, so a month's
    /// amounts add up to the pay it gave a job.
    public var months: [YearMonth: JobAmounts]

    public init(since: YearMonth, start: JobAmounts = JobAmounts(), months: [YearMonth: JobAmounts] = [:]) {
        self.since = since
        self.start = start
        self.months = months.filter { !$0.value.isEmpty }
    }

    /// What `month` gave each target.
    public subscript(month: YearMonth) -> JobAmounts {
        get { months[month] ?? JobAmounts() }
        set { months[month] = newValue.isEmpty ? nil : newValue }
    }

    /// Moves `amount` from one job to another in `month`.
    public mutating func move(_ amount: Decimal, from source: JobTarget, to target: JobTarget, in month: YearMonth) {
        var amounts = self[month]
        amounts[source] -= amount
        amounts[target] += amount
        self[month] = amounts
    }
}

extension PayJobs: Codable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case since, start, months
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        since = try c.decode(YearMonth.self, forKey: .since)
        start = try c.decodeIfPresent(JobAmounts.self, forKey: .start) ?? JobAmounts()
        months = [:]
        guard c.contains(.months) else { return }
        let named = try c.nestedContainer(keyedBy: AnyCodingKey.self, forKey: .months)
        for key in named.allKeys {
            guard let month = YearMonth(key.stringValue) else {
                throw DecodingError.dataCorruptedError(forKey: key, in: named,
                                                       debugDescription: "\"\(key.stringValue)\" isn't a month.")
            }
            self[month] = try named.decode(JobAmounts.self, forKey: key)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(since, forKey: .since)
        if !start.isEmpty { try c.encode(start, forKey: .start) }
        guard !months.isEmpty else { return }
        var named = c.nestedContainer(keyedBy: AnyCodingKey.self, forKey: .months)
        for (month, amounts) in months { try named.encode(amounts, forKey: AnyCodingKey(month.description)) }
    }
}
