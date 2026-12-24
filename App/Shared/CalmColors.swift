import Model
import SwiftUI

/// The new design's colors and shapes (UI.md, "The new design"), next to
/// ``Palette``'s page, card and text colors, which it shares. Each color
/// has a light and a dark variant (`App/Resources/Assets.xcassets`;
/// GlanceTests' `BlockColorTests` checks their contrast).
/// The widgets have them too.
enum Calm {
    /// The one accent: the chosen tab, the main button, what you keep.
    /// White text sits on it.
    static let accent = Color("CalmAccent")
    /// Words you can tap, on the page or a card, and lines in charts.
    static let link = Color("CalmLink")
    /// A quiet button's fill, and the chosen item of a list.
    static let quiet = Color("CalmQuiet")
    /// Text on ``quiet``.
    static let quietInk = Color("CalmQuietInk")
    /// An amount over its budget, as text.
    static let over = Color("CalmOver")

    /// The corners of a card, larger on the phone.
    #if os(macOS)
    static let cardRadius: CGFloat = 22
    #else
    static let cardRadius: CGFloat = 26
    #endif
    /// The corners of a block in a ``BlockMap``.
    static let blockRadius: CGFloat = 16
    /// The smallest a thing to tap gets, and so the smallest block.
    static let touchTarget: CGFloat = 44
}

/// A block's colors: its surface, the text on it and a solid step for bars
/// and dots.
struct BlockTint: Hashable {
    let surface: Color
    /// Text on ``surface``, at least 4.5:1.
    let ink: Color
    /// Bars, lines and dots on a card, at least 3:1.
    let solid: Color

    /// The money you keep.
    static let kept = BlockTint(surface: Calm.accent, ink: .white, solid: Calm.accent)
    /// What isn't one group: cash, debts, and small blocks that share one.
    static let neutral = BlockTint(CategoryColor.grey)

    private init(surface: Color, ink: Color, solid: Color) {
        self.surface = surface
        self.ink = ink
        self.solid = solid
    }

    init(_ color: CategoryColor) {
        let name = "Block" + color.assetName
        self.init(surface: Color(name), ink: Color(name + "Ink"), solid: Color(name + "Solid"))
    }

    init(_ category: SpendingCategory) {
        self.init(category.effectiveColor)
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
