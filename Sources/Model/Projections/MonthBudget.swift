import Foundation

/// A closed month's budget, kept with the answer recorded at its check-in
/// (``Headline/budget``; PROGRESS.md, "The budget month"), so changing the
/// plan or an account later doesn't change what the month was measured
/// against.
public struct MonthBudget: Hashable, Sendable, KnownKeysProviding {
    /// The month it's the budget of. A check-in in the first days of a
    /// month closes the one before, so the headline's date doesn't say.
    public var month: YearMonth
    /// What each group of categories got for the month, in the base
    /// currency.
    public var amounts: [CategoryID: Decimal]
    /// What was planned for no group in particular ("Everything else").
    /// `nil` when the groups had it all.
    public var rest: Decimal?
    /// The accounts that were on budget (``Account/isOnBudget``), sorted.
    public var accounts: [AccountID]

    public init(month: YearMonth, amounts: [CategoryID: Decimal], rest: Decimal? = nil, accounts: [AccountID]) {
        self.month = month
        self.amounts = amounts
        self.rest = rest
        self.accounts = accounts.sorted()
    }

    /// What the month had to spend: all the groups' and ``rest``.
    public var total: Decimal { amounts.values.reduce(rest ?? 0, +) }
}

extension MonthBudget: Codable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case month, amounts, rest, accounts
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        month = try c.decode(YearMonth.self, forKey: .month)
        accounts = try c.decodeArray([AccountID].self, forKey: .accounts).sorted()
        rest = try c.decodeDecimalIfPresent(forKey: .rest)
        let groups = try c.nestedContainer(keyedBy: AnyCodingKey.self, forKey: .amounts)
        amounts = [:]
        for key in groups.allKeys {
            amounts[CategoryID(rawValue: key.stringValue)] = try groups.decodeDecimal(forKey: key)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(month, forKey: .month)
        try c.encode(accounts, forKey: .accounts)
        try c.encodeDecimalIfPresent(rest, forKey: .rest)
        var groups = c.nestedContainer(keyedBy: AnyCodingKey.self, forKey: .amounts)
        for (group, amount) in amounts {
            try groups.encodeDecimal(amount, forKey: AnyCodingKey(group.rawValue))
        }
    }
}

extension Library {
    /// The budget `month` was closed with, from the latest check-in that
    /// recorded one: the main plan's, else any other plan's, such as one
    /// that was the main plan then. `nil` for a month that isn't closed,
    /// or was closed before budgets.
    public func closedBudget(for month: YearMonth) -> MonthBudget? {
        func latest(_ plans: [PlanID]) -> MonthBudget? {
            plans.sorted().flatMap { headlines(for: $0) }.filter { $0.budget?.month == month }
                .max { $0.date < $1.date }?.budget
        }
        return settings.mainPlan.flatMap { latest([$0]) } ?? latest(Array(projections.keys))
    }

    /// Records a plan's answer at a check-in, in place of one on the same
    /// date. A budget that one kept stays unless `headline` has its own: an
    /// answer worked out again doesn't open a closed month.
    public mutating func record(_ headline: Headline, for plan: PlanID) {
        updateProjections(of: plan) { projections in
            var file = projections.headlines[headline.date.year] ?? HeadlineFile()
            var headline = headline
            headline.budget = headline.budget ?? file.headlines.first { $0.date == headline.date }?.budget
            file.headlines.removeAll { $0.date == headline.date }
            file.headlines = (file.headlines + [headline]).sortedByKey()
            projections.headlines[headline.date.year] = file
        }
    }
}
