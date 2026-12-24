import Foundation

/// The ID of a spending line of a plan: a group of categories' ID, or its
/// own for something apart, such as a mortgage that ends.
public struct SpendingLineID: SlugID {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// What a plan spends on one thing, usually a group of categories
/// (``PlanSpending/lines``; PLANNER.md, "Spending lines"). Amounts are
/// yearly, in today's money.
public struct PlanSpendingLine: Hashable, Sendable, Identifiable, KnownKeysProviding {
    public var id: SpendingLineID
    /// Its own name. `nil`: the group's.
    public var name: String?
    /// The emoji it's shown with. `nil`: its group's.
    public var emoji: String?
    /// The group of categories it's part of. `nil`: the one with its ID.
    public var group: CategoryID?
    /// A year's amount while working.
    public var working: Decimal
    /// A year's amount once retired.
    public var retired: Decimal
    /// The first day it's spent. `nil`: it's spent already.
    public var from: CalendarDate?
    /// The last day it's spent. `nil`: to the plan's end.
    public var until: CalendarDate?
    /// How ``working`` divides between the group's categories, a year.
    public var categories: [CategoryID: Decimal]

    public init(id: SpendingLineID, name: String? = nil, emoji: String? = nil, group: CategoryID? = nil,
                working: Decimal, retired: Decimal, from: CalendarDate? = nil, until: CalendarDate? = nil,
                categories: [CategoryID: Decimal] = [:]) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.group = group
        self.working = working
        self.retired = retired
        self.from = from
        self.until = until
        self.categories = categories
    }

    /// ``group``, or the group with the line's ID.
    public var effectiveGroup: CategoryID { group ?? CategoryID(rawValue: id.rawValue) }

    /// Whether it starts or ends on a day, so it's on top of the plan's
    /// totals instead of a part of them.
    public var isDated: Bool { from != nil || until != nil }

    /// Whether it's spent on `date`.
    public func isInForce(on date: CalendarDate) -> Bool {
        (from.map { $0 <= date } ?? true) && (until.map { $0 >= date } ?? true)
    }
}

extension PlanSpendingLine: Codable {
    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, name, emoji, group, working, retired, from, until, categories
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(SpendingLineID.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name)
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji)
        group = try c.decodeIfPresent(CategoryID.self, forKey: .group)
        working = try c.decodeDecimal(forKey: .working)
        retired = try c.decodeDecimal(forKey: .retired)
        from = try c.decodeIfPresent(CalendarDate.self, forKey: .from)
        until = try c.decodeIfPresent(CalendarDate.self, forKey: .until)
        categories = [:]
        guard c.contains(.categories) else { return }
        let amounts = try c.nestedContainer(keyedBy: AnyCodingKey.self, forKey: .categories)
        for key in amounts.allKeys {
            categories[CategoryID(rawValue: key.stringValue)] = try amounts.decodeDecimal(forKey: key)
        }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encodeIfPresent(name, forKey: .name)
        try c.encodeIfPresent(emoji, forKey: .emoji)
        try c.encodeIfPresent(group, forKey: .group)
        try c.encodeDecimal(working, forKey: .working)
        try c.encodeDecimal(retired, forKey: .retired)
        try c.encodeIfPresent(from, forKey: .from)
        try c.encodeIfPresent(until, forKey: .until)
        guard !categories.isEmpty else { return }
        var amounts = c.nestedContainer(keyedBy: AnyCodingKey.self, forKey: .categories)
        for (category, amount) in categories {
            try amounts.encodeDecimal(amount, forKey: AnyCodingKey(category.rawValue))
        }
    }
}

extension PlanSpending {
    /// Which of a plan's amounts: while working, or once retired.
    public enum Stage: Hashable, Sendable, CaseIterable {
        case working, retired
    }

    /// The plan's total for `stage`, without the lines that have dates.
    public subscript(stage: Stage) -> Decimal {
        get { stage == .working ? working : retired }
        set { if stage == .working { working = newValue } else { retired = newValue } }
    }

    /// What `stage` spends a year on `date`: the total, and the lines with
    /// dates in force then. In retirement before phase factors.
    public func total(_ stage: Stage, on date: CalendarDate) -> Decimal {
        lines.filter { $0.isDated && $0.isInForce(on: date) }.reduce(self[stage]) { $0 + $1[stage] }
    }

    /// What no line says it's for ("Everything else"): the total less the
    /// lines without dates. Zero when they add up to more.
    public func rest(_ stage: Stage) -> Decimal {
        max(0, lines.filter { !$0.isDated }.reduce(self[stage]) { $0 - $1[stage] })
    }

    /// Adds `line`, or replaces the one with its ID, and moves the totals by
    /// as much as the lines without dates change, so ``rest(_:)`` stays as it
    /// is. To say what a part of the totals is for without changing them,
    /// append to ``lines`` instead.
    public mutating func set(_ line: PlanSpendingLine) {
        let before = lines
        if let index = lines.firstIndex(where: { $0.id == line.id }) {
            lines[index] = line
            lines = lines.enumerated().filter { $0.offset <= index || $0.element.id != line.id }.map(\.element)
        } else {
            lines.append(line)
        }
        moveTotals(from: before)
    }

    /// Removes the line with `id`, and its amount from the totals.
    public mutating func removeLine(_ id: SpendingLineID) {
        let before = lines
        lines.removeAll { $0.id == id }
        moveTotals(from: before)
    }

    private mutating func moveTotals(from before: [PlanSpendingLine]) {
        for stage in Stage.allCases {
            func sum(_ lines: [PlanSpendingLine]) -> Decimal {
                lines.filter { !$0.isDated }.reduce(0) { $0 + $1[stage] }
            }
            self[stage] = max(0, self[stage] + sum(lines) - sum(before))
        }
    }
}

extension PlanSpendingLine {
    /// A year's amount in `stage`.
    public subscript(stage: PlanSpending.Stage) -> Decimal {
        get { stage == .working ? working : retired }
        set { if stage == .working { working = newValue } else { retired = newValue } }
    }
}
