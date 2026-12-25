import Model
import SwiftUI

/// A spending category's colors (UI.md, "Spending categories"): a pastel
/// surface with its own ink and accent, like a tile's (``TileTint``), each
/// with a light and a dark variant (`App/Resources/Assets.xcassets`). Ink
/// reaches 10:1 on its surface and the accent 3:1, so the accent can draw
/// bars and the cash flow's nodes. The widgets have them too.
struct CategoryTint: Hashable {
    let surface: Color
    let ink: Color
    /// Bars, nodes and dots.
    let accent: Color

    /// What isn't one category: everything else, and what isn't sorted.
    static let neutral = CategoryTint(.grey)

    init(_ color: CategoryColor) {
        let name = color.assetName
        surface = Color("Category\(name)")
        ink = Color("Category\(name)Ink")
        accent = Color("Category\(name)Accent")
    }

    init(_ category: SpendingCategory) {
        self.init(category.effectiveColor)
    }

    /// The colors Settings offers for a category, in order.
    static let choices: [CategoryColor] = [.blue, .green, .orange, .violet, .teal, .pink, .yellow, .red, .magenta, .grey]

    /// "Blue", the name Settings shows for `color`.
    static func name(_ color: CategoryColor) -> String {
        color.assetName
    }
}

extension CategoryColor {
    /// The color's name in the assets: "Blue" for blue; grey for a color
    /// this version doesn't know.
    var assetName: String {
        switch self {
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
}
