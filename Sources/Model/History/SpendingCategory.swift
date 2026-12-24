import Foundation

/// The ID of a spending category (``SpendingCategory``): a slug, such as
/// `groceries` or `eating-out`.
public struct CategoryID: SlugID {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// A category that spending lines are sorted into, to show where the money
/// went (docs/PROGRESS.md, "Where your money went"): its name, its emoji and
/// its color. A category is a group, such as Groceries, or belongs to one
/// (``parent``), as Bakery does to Groceries. The app has a set of its own
/// (``builtIn``); `library.json` adds your own and can rename, recolor or
/// hide one of the app's (``LibrarySettings/categories``).
public struct SpendingCategory: Codable, Hashable, Sendable, Identifiable, KnownKeysProviding {
    public var id: CategoryID
    /// What it's called: "Groceries".
    public var name: String
    /// One emoji that stands for it: "🛒".
    public var emoji: String?
    /// The color of its badge and its bars; without it, one is picked from
    /// the ID (``effectiveColor``).
    public var color: CategoryColor?
    /// Hides one of the app's categories from the lists to choose from.
    /// Lines that have it keep it. Stored only when true.
    public var hidden: Bool?
    /// The group it belongs to; `nil` for a group. Read it with
    /// ``LibrarySettings/group(of:)``, which knows whether the group exists.
    public var parent: CategoryID?
    /// The first month whose unspent budget is kept for later, for a group
    /// that saves up, such as Travel for a big trip (docs/PROGRESS.md,
    /// "Filling up"). `nil` for one that starts over every month.
    public var fillsUpSince: YearMonth?
    /// What a group that saves up keeps at most, in the base currency; what
    /// its budget leaves beyond that is left over. `nil` for no limit.
    public var fullAt: Decimal?

    public init(id: CategoryID, name: String, emoji: String? = nil, color: CategoryColor? = nil,
                hidden: Bool? = nil, parent: CategoryID? = nil, fillsUpSince: YearMonth? = nil,
                fullAt: Decimal? = nil) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.color = color
        self.hidden = hidden
        self.parent = parent
        self.fillsUpSince = fillsUpSince
        self.fullAt = fullAt
    }

    /// Whether what its budget leaves is kept for later (``fillsUpSince``).
    public var fillsUp: Bool { fillsUpSince != nil }

    /// Whether it's hidden from the lists to choose from (``hidden``).
    public var isHidden: Bool { hidden ?? false }

    /// The emoji, or a label's 🏷️ without one.
    public var effectiveEmoji: String {
        guard let emoji, !emoji.isEmpty else { return "🏷️" }
        return emoji
    }

    /// The color: ``color``, else one of the known colors picked from the
    /// ID, so a category keeps its color on every device.
    public var effectiveColor: CategoryColor {
        if let color, color.isKnown { return color }
        let colors = CategoryColor.pickedFromID
        let hash = FNV1a.hash(Data(id.rawValue.utf8))
        return colors[Int(hash % UInt64(colors.count))]
    }

    /// The app's own groups, in the order they're listed, each followed by
    /// its categories. A group's color is its categories' too.
    public static let builtIn: [SpendingCategory] = [
        group("home", "Home", "🏠", .blue, [
            ("rent", "Rent or mortgage", "🔑"), ("home-repairs", "Repairs", "🔧"), ("furniture", "Furniture", "🛋️"),
        ]),
        group("groceries", "Groceries", "🛒", .green, [
            ("supermarket", "Supermarket", "🏪"), ("market", "Market", "🥕"), ("bakery", "Bakery", "🥖"),
            ("household", "Household", "🧽"),
        ]),
        group("eating-out", "Eating out", "🍝", .orange, [
            ("restaurants", "Restaurants", "🍽️"), ("lunches", "Lunches", "🥪"), ("coffee", "Coffee", "☕️"),
        ]),
        group("transport", "Transport", "🚆", .violet, [
            ("fuel", "Fuel", "⛽️"), ("public-transport", "Public transport", "🚌"),
            ("car-repairs", "Car repairs", "🛠️"), ("parking", "Parking", "🅿️"),
            ("car-insurance", "Car insurance", "🚗"),
        ]),
        group("travel", "Travel", "✈️", .teal, [
            ("places-to-stay", "Places to stay", "🛏️"), ("flights", "Flights", "🛫"), ("trains", "Trains", "🚄"),
        ]),
        group("shopping", "Shopping", "🛍️", .magenta, [
            ("clothes", "Clothes", "👕"), ("gifts", "Gifts", "🎁"), ("books", "Books", "📚"),
            ("electronics", "Electronics", "🔌"),
        ]),
        group("bills", "Bills", "🧾", .yellow, [
            ("energy", "Power and heating", "💡"), ("insurance", "Insurance", "☂️"),
            ("phone", "Phone and internet", "📱"), ("streaming", "Streaming", "📺"),
        ]),
        group("health", "Health", "🩺", .red, [
            ("drugstore", "Drugstore", "💊"), ("doctors", "Doctors", "👩‍⚕️"), ("sports", "Sports", "🏃"),
        ]),
        group("children", "Children & family", "🧸", .pink, [
            ("childcare", "Childcare", "👶"), ("activities", "Activities", "🎨"),
            ("kids-clothes", "Kids’ clothes", "🧦"), ("toys", "Toys", "🧩"),
        ]),
    ].flatMap { $0 }

    private static func group(_ id: CategoryID, _ name: String, _ emoji: String, _ color: CategoryColor,
                              _ categories: [(id: CategoryID, name: String, emoji: String)]) -> [SpendingCategory] {
        [SpendingCategory(id: id, name: name, emoji: emoji, color: color)]
            + categories.map {
                SpendingCategory(id: $0.id, name: $0.name, emoji: $0.emoji, color: color, parent: id)
            }
    }

    /// A category a line names that the library doesn't list, such as one
    /// removed from `library.json`: named after its ID, with a label's emoji.
    public static func unlisted(_ id: CategoryID) -> SpendingCategory {
        let words = id.rawValue.split(separator: "-").joined(separator: " ")
        let name = words.prefix(1).uppercased() + words.dropFirst()
        return SpendingCategory(id: id, name: name.isEmpty ? id.rawValue : name, color: .grey)
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, name, emoji, color, hidden, parent, fillsUpSince, fullAt
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(CategoryID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji)
        color = try c.decodeIfPresent(CategoryColor.self, forKey: .color)
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden)
        parent = try c.decodeIfPresent(CategoryID.self, forKey: .parent)
        fillsUpSince = try c.decodeIfPresent(YearMonth.self, forKey: .fillsUpSince)
        fullAt = try c.decodeDecimalIfPresent(forKey: .fullAt)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(emoji, forKey: .emoji)
        try c.encodeIfPresent(color, forKey: .color)
        if isHidden { try c.encode(true, forKey: .hidden) }
        try c.encodeIfPresent(parent, forKey: .parent)
        try c.encodeIfPresent(fillsUpSince, forKey: .fillsUpSince)
        try c.encodeDecimalIfPresent(fullAt, forKey: .fullAt)
    }
}

/// The color of a spending category's badge and bars. The app draws each
/// as a pastel tint with its own ink and a stronger accent for bars.
public struct CategoryColor: OpenEnum {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }

    public static let blue: CategoryColor = "blue"
    public static let green: CategoryColor = "green"
    public static let orange: CategoryColor = "orange"
    public static let violet: CategoryColor = "violet"
    public static let teal: CategoryColor = "teal"
    public static let pink: CategoryColor = "pink"
    public static let yellow: CategoryColor = "yellow"
    public static let red: CategoryColor = "red"
    public static let magenta: CategoryColor = "magenta"
    /// Neutral: also what a category the library doesn't list is drawn in.
    public static let grey: CategoryColor = "grey"

    public static let knownValues: [CategoryColor] = [
        .blue, .green, .orange, .violet, .teal, .pink, .yellow, .red, .magenta, .grey,
    ]

    /// The colors a category without one gets from its ID. Fixed: another
    /// color in this list would recolor people's categories.
    static let pickedFromID: [CategoryColor] = [.blue, .green, .orange, .violet, .teal, .pink, .yellow, .red]
}

extension LibrarySettings {
    /// The groups and categories to sort spending into: the app's own
    /// (``SpendingCategory/builtIn``), each replaced by an entry of
    /// ``categories`` with its ID, then the library's own, in the order
    /// `library.json` lists them. Hidden ones are in it too.
    public var allCategories: [SpendingCategory] {
        let own = categories ?? []
        let byID = Dictionary(own.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let builtInIDs = Set(SpendingCategory.builtIn.map(\.id))
        var seen: Set<CategoryID> = []
        var all: [SpendingCategory] = []
        for category in SpendingCategory.builtIn {
            all.append(byID[category.id] ?? category)
            seen.insert(category.id)
        }
        for category in own where !builtInIDs.contains(category.id) && !seen.contains(category.id) {
            all.append(category)
            seen.insert(category.id)
        }
        return all
    }

    /// The categories to choose from: ``allCategories`` without the hidden
    /// ones and those of a hidden group.
    public var visibleCategories: [SpendingCategory] {
        let groups = categoryGroups
        let hidden = Set(allCategories.filter(\.isHidden).map(\.id))
        return allCategories.filter { !hidden.contains($0.id) && !hidden.contains(groups[$0.id] ?? $0.id) }
    }

    /// Whether `id` isn't offered or suggested: it's hidden, or its group is.
    /// A category the library doesn't list isn't hidden.
    public func isHidden(_ id: CategoryID) -> Bool {
        category(id).isHidden || category(group(of: id)).isHidden
    }

    /// The group of each of ``allCategories``, by ID: its ``SpendingCategory/parent``
    /// when that names a group, else itself. There's one level only, so a
    /// parent that isn't listed, is the category itself or has a parent of
    /// its own doesn't count, and the category is a group.
    public var categoryGroups: [CategoryID: CategoryID] {
        let all = allCategories
        let groups = Set(all.filter { $0.parent == nil }.map(\.id))
        return Dictionary(uniqueKeysWithValues: all.map { category in
            (category.id, category.parent.flatMap { groups.contains($0) ? $0 : nil } ?? category.id)
        })
    }

    /// The group `id` belongs to: itself for a group, and for a category
    /// the library doesn't list.
    public func group(of id: CategoryID) -> CategoryID {
        categoryGroups[id] ?? id
    }

    /// The groups among ``allCategories``, in its order, hidden ones too.
    public var allGroups: [SpendingCategory] {
        let groups = categoryGroups
        return allCategories.filter { groups[$0.id] == $0.id }
    }

    /// The groups to choose from: ``allGroups`` without the hidden ones.
    public var visibleGroups: [SpendingCategory] {
        allGroups.filter { !$0.isHidden }
    }

    /// The categories of `group`, in ``allCategories``' order, without the
    /// group itself; hidden ones too.
    public func categories(in group: CategoryID) -> [SpendingCategory] {
        let groups = categoryGroups
        return allCategories.filter { $0.id != group && groups[$0.id] == group }
    }

    /// The category with `id`: one of ``allCategories``, else
    /// ``SpendingCategory/unlisted(_:)``.
    public func category(_ id: CategoryID) -> SpendingCategory {
        allCategories.first { $0.id == id } ?? .unlisted(id)
    }

    /// The category with `id` as a plan's spending shows it: a line apart
    /// from the library's groups has its own name and emoji.
    public func category(_ id: CategoryID, in spending: PlanSpending) -> SpendingCategory {
        var category = category(id)
        guard !allCategories.contains(where: { $0.id == id }),
              let line = spending.lines.first(where: { $0.effectiveGroup == id && $0.name != nil }) else {
            return category
        }
        if let name = line.name { category.name = name }
        category.emoji = line.emoji ?? category.emoji
        return category
    }

    /// Adds a category of your own named `name`, with an ID made from it, and
    /// returns its ID: one of `parent`'s, or a group without it.
    @discardableResult
    public mutating func addCategory(name: String, emoji: String?, color: CategoryColor?,
                                     parent: CategoryID? = nil) -> CategoryID {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = CategoryID.make(from: trimmed.isEmpty ? "category" : trimmed, existing: allCategories.map(\.id))
        let emoji = emoji?.trimmingCharacters(in: .whitespacesAndNewlines)
        var own = categories ?? []
        own.append(SpendingCategory(id: id, name: trimmed.isEmpty ? id.rawValue : trimmed,
                                    emoji: emoji?.isEmpty == false ? emoji : nil, color: color, parent: parent))
        categories = own
        return id
    }

    /// Replaces the category with `category`'s ID: an entry of your own, or
    /// one of the app's, which `library.json` then keeps as you changed it.
    public mutating func updateCategory(_ category: SpendingCategory) {
        var own = categories ?? []
        if let index = own.firstIndex(where: { $0.id == category.id }) {
            own[index] = category
        } else {
            own.append(category)
        }
        categories = own
    }
}
