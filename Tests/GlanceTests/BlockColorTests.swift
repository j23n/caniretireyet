import Foundation
import Testing

/// The new design's colors (UI.md, "The new design"), read from the app's
/// asset catalog: they can be told from what's behind them.
struct BlockColorTests {
    private struct ColorSet: Decodable {
        struct Entry: Decodable {
            struct Value: Decodable { var components: [String: String] }
            var color: Value
        }

        /// Light, then dark.
        var colors: [Entry]
    }

    /// The luminance of the color set `name`, in light and in dark (WCAG 2).
    static func luminance(_ name: String) throws -> [Double] {
        let file = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("App/Resources/Assets.xcassets/\(name).colorset/Contents.json")
        let set = try JSONDecoder().decode(ColorSet.self, from: Data(contentsOf: file))
        try #require(set.colors.count == 2, "\(name) needs a light and a dark color")
        return try set.colors.map { entry in
            func part(_ key: String) throws -> Double {
                let hex = try #require(entry.color.components[key], "\(name) \(key)")
                let value = Double(try #require(Int(hex.dropFirst(2), radix: 16))) / 255
                return value <= 0.03928 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
            }
            return try 0.2126 * part("red") + 0.7152 * part("green") + 0.0722 * part("blue")
        }
    }

    /// Whether `front` has a contrast of at least `least` on `back`, in light and in dark.
    static func expect(_ front: [Double], on back: [Double], least: Double, _ name: String) {
        for (mode, (one, two)) in zip(["light", "dark"], zip(front, back)) {
            let contrast = (max(one, two) + 0.05) / (min(one, two) + 0.05)
            #expect(contrast >= least, "\(name), \(mode): \(contrast)")
        }
    }

    static let names = ["Blue", "Green", "Orange", "Violet", "Teal", "Pink", "Yellow", "Red", "Magenta", "Grey"]

    @Test(arguments: names) func aBlocksColors(name: String) throws {
        try Self.expect(Self.luminance("Block\(name)Ink"), on: Self.luminance("Block\(name)"), least: 4.5, "text")
        for back in ["SurfaceCard", "SurfacePage"] {
            try Self.expect(Self.luminance("Block\(name)Solid"), on: Self.luminance(back), least: 3, "solid on \(back)")
        }
    }

    @Test func theAccentsColors() throws {
        let white = [1.0, 1.0]
        try Self.expect(white, on: Self.luminance("CalmAccent"), least: 4.5, "accent")
        try Self.expect(Self.luminance("CalmQuietInk"), on: Self.luminance("CalmQuiet"), least: 4.5, "quiet")
        for back in ["SurfaceCard", "SurfacePage"] {
            for name in ["CalmLink", "CalmOver", "InkPrimary", "InkSecondary"] {
                try Self.expect(Self.luminance(name), on: Self.luminance(back), least: 4.5, "\(name) on \(back)")
            }
        }
    }
}
