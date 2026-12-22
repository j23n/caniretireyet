import Foundation

/// The ID of a spending category (``SpendingCategory``): a slug, such as
/// `groceries` or `eating-out`.
public struct CategoryID: SlugID {
    public let rawValue: String
    public init(rawValue: String) { self.rawValue = rawValue }
}

/// A category that spending lines are sorted into, to show where the money
/// went (docs/PROGRESS.md, "Where your money went"): its name, its emoji and
/// its color. The app has a set of its own (``builtIn``); `library.json`
/// adds your own and can rename, recolor or hide one of the app's
/// (``LibrarySettings/categories``).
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

    public init(id: CategoryID, name: String, emoji: String? = nil, color: CategoryColor? = nil,
                hidden: Bool? = nil) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.color = color
        self.hidden = hidden
    }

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
        let colors = CategoryColor.knownValues.filter { $0 != .grey }
        let hash = FNV1a.hash(Data(id.rawValue.utf8))
        return colors[Int(hash % UInt64(colors.count))]
    }

    /// The app's own categories, in the order they're listed.
    public static let builtIn: [SpendingCategory] = [
        SpendingCategory(id: "home", name: "Home", emoji: "🏠", color: .blue),
        SpendingCategory(id: "groceries", name: "Groceries", emoji: "🛒", color: .green),
        SpendingCategory(id: "eating-out", name: "Eating out", emoji: "🍝", color: .orange),
        SpendingCategory(id: "transport", name: "Transport", emoji: "🚆", color: .violet),
        SpendingCategory(id: "travel", name: "Travel", emoji: "✈️", color: .teal),
        SpendingCategory(id: "shopping", name: "Shopping", emoji: "🛍️", color: .pink),
        SpendingCategory(id: "bills", name: "Bills", emoji: "🧾", color: .yellow),
        SpendingCategory(id: "health", name: "Health", emoji: "🩺", color: .red),
    ]

    /// A category a line names that the library doesn't list, such as one
    /// removed from `library.json`: named after its ID, with a label's emoji.
    public static func unlisted(_ id: CategoryID) -> SpendingCategory {
        let words = id.rawValue.split(separator: "-").joined(separator: " ")
        let name = words.prefix(1).uppercased() + words.dropFirst()
        return SpendingCategory(id: id, name: name.isEmpty ? id.rawValue : name, color: .grey)
    }

    enum CodingKeys: String, CodingKey, CaseIterable {
        case id, name, emoji, color, hidden
    }

    public static var knownKeys: Set<String> { Set(CodingKeys.allCases.map(\.stringValue)) }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(CategoryID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji)
        color = try c.decodeIfPresent(CategoryColor.self, forKey: .color)
        hidden = try c.decodeIfPresent(Bool.self, forKey: .hidden)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(name, forKey: .name)
        try c.encodeIfPresent(emoji, forKey: .emoji)
        try c.encodeIfPresent(color, forKey: .color)
        if isHidden { try c.encode(true, forKey: .hidden) }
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
    /// Neutral: also what a category the library doesn't list is drawn in.
    public static let grey: CategoryColor = "grey"

    public static let knownValues: [CategoryColor] = [
        .blue, .green, .orange, .violet, .teal, .pink, .yellow, .red, .grey,
    ]
}

extension LibrarySettings {
    /// The categories to sort spending into, in the order they're listed:
    /// the app's own (``SpendingCategory/builtIn``), each replaced by an
    /// entry of ``categories`` with its ID, then the library's own, in the
    /// order `library.json` lists them. Hidden ones are in it too.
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

    /// The categories to choose from: ``allCategories`` without the hidden ones.
    public var visibleCategories: [SpendingCategory] {
        allCategories.filter { !$0.isHidden }
    }

    /// The category with `id`: one of ``allCategories``, else
    /// ``SpendingCategory/unlisted(_:)``.
    public func category(_ id: CategoryID) -> SpendingCategory {
        allCategories.first { $0.id == id } ?? .unlisted(id)
    }

    /// Adds a category of your own named `name`, with an ID made from it, and
    /// returns its ID.
    @discardableResult
    public mutating func addCategory(name: String, emoji: String?, color: CategoryColor?) -> CategoryID {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let id = CategoryID.make(from: trimmed.isEmpty ? "category" : trimmed, existing: allCategories.map(\.id))
        let emoji = emoji?.trimmingCharacters(in: .whitespacesAndNewlines)
        var own = categories ?? []
        own.append(SpendingCategory(id: id, name: trimmed.isEmpty ? id.rawValue : trimmed,
                                    emoji: emoji?.isEmpty == false ? emoji : nil, color: color))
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
