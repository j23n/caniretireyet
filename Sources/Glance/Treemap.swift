import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Lays amounts out as tiles whose areas are the amounts (UI.md, "Blocks"):
/// a squarified treemap, the largest at the top left. The app and the
/// widgets draw it.
public enum Treemap {
    /// One tile: an amount, or the small ones that share a tile.
    public struct Tile: Equatable, Sendable {
        /// The amounts it stands for, by their place in the list, the
        /// largest first.
        public var indices: [Int]
        public var frame: CGRect

        public init(indices: [Int], frame: CGRect) {
            self.indices = indices
            self.frame = frame
        }
    }

    /// A tile inside a group's part of the map.
    public struct NestedTile: Equatable, Sendable {
        /// The groups it stands for: one, or the small ones that share a tile.
        public var groups: [Int]
        /// The amounts of that one group it stands for; empty for several groups.
        public var indices: [Int]
        public var frame: CGRect

        public init(groups: [Int], indices: [Int], frame: CGRect) {
            self.groups = groups
            self.indices = indices
            self.frame = frame
        }
    }

    /// The tiles of `amounts` in a map of `size`, `spacing` apart. Amounts
    /// of zero and below have none. When a tile would be narrower or lower
    /// than `smallest`, the smallest amounts share one, as few as it takes.
    /// Where even that one would be too small, it's as large as it has to be
    /// and the others give up the room, so a large amount keeps its own tile
    /// beside small ones.
    public static func tiles(_ amounts: [Double], in size: CGSize, spacing: Double, smallest: Double) -> [Tile] {
        let order = amounts.indices.filter { amounts[$0] > 0 && amounts[$0].isFinite }
            .sorted { (amounts[$1], $0) < (amounts[$0], $1) }
        guard !order.isEmpty, size.width > 0, size.height > 0 else { return [] }
        // The smallest amounts share a tile, as few as it takes, at the size
        // of what's in it. One amount alone has nothing to share with.
        func atTrueSize(sharing isSmall: (Double) -> Bool) -> [Tile]? {
            for own in stride(from: order.count, through: 1, by: -1) where own != order.count - 1 {
                guard own == order.count || isSmall(amounts[order[own]]) else { return nil }
                let shared = order.dropFirst(own).reduce(0) { $0 + amounts[$1] }
                if let tiles = tiles(order, own: own, shared: shared, amounts, in: size, spacing: spacing,
                                     smallest: smallest) { return tiles }
            }
            return nil
        }
        // An amount with room for three of the smallest tiles isn't small.
        let total = order.reduce(0) { $0 + amounts[$1] }
        let map = Double((size.width + spacing) * (size.height + spacing))
        let large = 3 * total * (smallest + spacing) * (smallest + spacing) / map
        if let tiles = atTrueSize(sharing: { $0 < large }) { return tiles }
        // All of the small ones are too little for a tile, so theirs is drawn
        // larger than it is, never larger than the smallest amount beside it.
        for own in stride(from: order.count - 1, through: 1, by: -1) {
            let sums = (shared: order.dropFirst(own).reduce(0) { $0 + amounts[$1] },
                        others: order.prefix(own).reduce(0) { $0 + amounts[$1] })
            for shared in Self.sizes(above: sums.shared, beside: sums.others, in: size, spacing: spacing,
                                     smallest: smallest) where shared <= amounts[order[own - 1]] {
                if let tiles = tiles(order, own: own, shared: shared, amounts, in: size, spacing: spacing,
                                     smallest: smallest) { return tiles }
            }
        }
        return atTrueSize { _ in true } ?? [Tile(indices: order, frame: CGRect(origin: .zero, size: size))]
    }

    /// The tiles of the first `own` amounts of `order` and one of the rest,
    /// drawn as `shared`; `nil` when one is narrower or lower than `smallest`.
    private static func tiles(_ order: [Int], own: Int, shared: Double, _ amounts: [Double], in size: CGSize,
                              spacing: Double, smallest: Double) -> [Tile]? {
        var parts = order.prefix(own).map { [$0] }
        var sums = order.prefix(own).map { amounts[$0] }
        if own < order.count {
            parts.append(Array(order.dropFirst(own)))
            sums.append(shared)
        }
        // The shared tile can be larger than some of the others.
        let sorted = parts.indices.sorted { (sums[$1], $0) < (sums[$0], $1) }
        let frames = frames(sorted.map { sums[$0] }, in: size, spacing: spacing)
        guard frames.allSatisfy({ min($0.width, $0.height) >= smallest }) else { return nil }
        return zip(sorted, frames).map { Tile(indices: parts[$0], frame: $1) }
    }

    /// What to draw the shared tile as when its own `amount` is too little:
    /// from a square of `smallest` up to as much as the `others` have.
    private static func sizes(above amount: Double, beside others: Double, in size: CGSize, spacing: Double,
                              smallest: Double) -> [Double] {
        let map = Double((size.width + spacing) * (size.height + spacing))
        let least = max((smallest + spacing) * (smallest + spacing) / map, 0.001)
        return sequence(first: least) { $0 * 1.1 }
            .prefix { $0 <= 0.5 }
            .map { share in others * share / (1 - share) }
            .filter { $0 > amount }
    }

    /// The tiles of each group's amounts inside the group's own tile:
    /// groups are `spacing` apart and at least `smallest`, and the tiles of
    /// one group `innerSpacing` and `innerSmallest`.
    public static func nested(_ groups: [[Double]], in size: CGSize, spacing: Double, smallest: Double,
                              innerSpacing: Double, innerSmallest: Double) -> [NestedTile] {
        let totals = groups.map { $0.reduce(0) { $0 + max(0, $1) } }
        return tiles(totals, in: size, spacing: spacing, smallest: smallest).flatMap { outer -> [NestedTile] in
            guard outer.indices.count == 1, let group = outer.indices.first else {
                return [NestedTile(groups: outer.indices, indices: [], frame: outer.frame)]
            }
            return tiles(groups[group], in: outer.frame.size, spacing: innerSpacing, smallest: innerSmallest).map {
                NestedTile(groups: [group], indices: $0.indices,
                           frame: CGRect(x: outer.frame.minX + $0.frame.minX, y: outer.frame.minY + $0.frame.minY,
                                         width: $0.frame.width, height: $0.frame.height))
            }
        }
    }

    /// The frames of `amounts`, the largest first: rows along the shorter
    /// side of what's left, each with as many as keep its tiles nearest to
    /// squares.
    private static func frames(_ amounts: [Double], in size: CGSize, spacing: Double) -> [CGRect] {
        // Each tile is laid out with the gap after it, and drawn without.
        var left = CGRect(x: 0, y: 0, width: size.width + spacing, height: size.height + spacing)
        let scale = Double(left.width * left.height) / amounts.reduce(0, +)
        var frames: [CGRect] = []
        var next = 0
        while next < amounts.count {
            let side = Double(min(left.width, left.height))
            var row = [amounts[next] * scale]
            while next + row.count < amounts.count {
                let longer = row + [amounts[next + row.count] * scale]
                guard worst(longer, along: side) <= worst(row, along: side) else { break }
                row = longer
            }
            next += row.count
            let isLast = next == amounts.count
            let depth = isLast ? Double(max(left.width, left.height)) : row.reduce(0, +) / side
            var offset = 0.0
            for area in row {
                let length = area / row.reduce(0, +) * side
                frames.append(left.width > left.height
                    ? CGRect(x: left.minX, y: left.minY + offset, width: depth - spacing, height: length - spacing)
                    : CGRect(x: left.minX + offset, y: left.minY, width: length - spacing, height: depth - spacing))
                offset += length
            }
            left = left.width > left.height
                ? CGRect(x: left.minX + depth, y: left.minY, width: left.width - depth, height: left.height)
                : CGRect(x: left.minX, y: left.minY + depth, width: left.width, height: left.height - depth)
        }
        return frames
    }

    /// How far the tile furthest from a square is from one, in a row of
    /// `areas` along `side`: the longer side over the shorter.
    private static func worst(_ areas: [Double], along side: Double) -> Double {
        let depth = areas.reduce(0, +) / side
        return areas.map { max(depth * depth / $0, $0 / (depth * depth)) }.max() ?? 1
    }
}
