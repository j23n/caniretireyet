import Model
import SwiftUI

/// A spending category's colors (UI.md, "Spending categories"): a pastel
/// surface with its own ink and accent, like a tile's (``TileTint``), each
/// with a light and a dark variant (`App/Resources/Assets.xcassets`). Ink
/// reaches 10:1 on its surface and the accent 3:1, so the accent can draw
/// bars and the cash flow's nodes.
struct CategoryTint {
    let surface: Color
    let ink: Color
    /// Bars, nodes and dots.
    let accent: Color

    init(_ color: CategoryColor) {
        let name = Self.assetName(color)
        surface = Color("Category\(name)")
        ink = Color("Category\(name)Ink")
        accent = Color("Category\(name)Accent")
    }

    init(_ category: SpendingCategory) {
        self.init(category.effectiveColor)
    }

    /// The asset's name for `color`: "Blue" for blue; grey for a color this
    /// version doesn't know.
    static func assetName(_ color: CategoryColor) -> String {
        switch color {
        case .blue: "Blue"
        case .green: "Green"
        case .orange: "Orange"
        case .violet: "Violet"
        case .teal: "Teal"
        case .pink: "Pink"
        case .yellow: "Yellow"
        case .red: "Red"
        case .magenta: "Magenta"
        default: "Grey"
        }
    }

    /// The colors Settings offers for a category, in order.
    static let choices: [CategoryColor] = [.blue, .green, .orange, .violet, .teal, .pink, .yellow, .red, .magenta, .grey]

    /// "Blue", the name Settings shows for `color`.
    static func name(_ color: CategoryColor) -> String {
        assetName(color)
    }
}

/// A spending category's badge (UI.md, "Spending categories"): its emoji and
/// name on its pastel surface. Dashed, with a question mark, while it's only
/// the import's suggestion. A long name is cut with "…" (``shortName(_:)``).
struct CategoryBadge: View {
    let category: SpendingCategory
    /// Whether the line isn't checked yet, so the category is a suggestion.
    var isSuggestion = false
    /// Whether the badge is the one chosen, in a picker.
    var isChosen = false

    /// The most characters a badge shows of a name before "…".
    nonisolated static let longestName = 16

    var body: some View {
        let tint = CategoryTint(category)
        let shape = Capsule(style: .continuous)
        let name = Self.shortName(category.name)
        HStack(spacing: 4) {
            Text(verbatim: category.effectiveEmoji)
                .accessibilityHidden(true)
            Text(verbatim: isSuggestion ? "\(name)?" : name)
                .lineLimit(1)
        }
        .font(.app(.caption).weight(.semibold))
        .foregroundStyle(tint.ink)
        .padding(.horizontal, Metrics.s)
        .padding(.vertical, 2)
        .background(isSuggestion ? Color.clear : tint.surface, in: shape)
        .overlay {
            if isSuggestion {
                shape.strokeBorder(tint.accent.opacity(0.7), style: StrokeStyle(lineWidth: 1, dash: [3, 2]))
            } else if isChosen {
                shape.strokeBorder(tint.accent, lineWidth: 1.5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: isSuggestion ? "\(category.name), suggested" : category.name))
        .privacySensitiveInFeedback(!category.isBuiltIn)
    }

    /// `name`, cut to ``longestName`` characters with "…" when it's longer.
    nonisolated static func shortName(_ name: String) -> String {
        guard name.count > longestName else { return name }
        let cut = name.prefix(longestName - 1).trimmingCharacters(in: .whitespaces)
        return "\(cut)…"
    }
}

extension SpendingCategory {
    /// Whether it's one of the app's own categories, its name unchanged: the
    /// app's words, which feedback screenshots keep. A category of your
    /// own, or one you renamed, is your data.
    var isBuiltIn: Bool {
        Self.builtIn.contains { $0.id == id && $0.name == name }
    }
}

#Preview("Category badges") {
    VStack(alignment: .leading, spacing: Metrics.s) {
        ForEach(LibrarySettings().allGroups) { category in
            HStack {
                CategoryBadge(category: category)
                CategoryBadge(category: category, isSuggestion: true)
            }
        }
        CategoryBadge(category: SpendingCategory(id: "dog", name: "Everything for the dog", emoji: "🐕"))
    }
    .padding()
    .background(Palette.card)
    .previewEnvironment()
}
