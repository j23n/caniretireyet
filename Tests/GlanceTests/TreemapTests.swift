import Foundation
import Glance
import Testing

/// Amounts as tiles (UI.md, "Blocks").
struct TreemapTests {
    static let size = CGSize(width: 414, height: 380)
    static let groups: [Double] = [565, 780, 276, 249, 401, 181, 159, 145, 48]

    static func area(_ frame: CGRect, spacing: Double) -> Double {
        (frame.width + spacing) * (frame.height + spacing)
    }

    @Test func areasAreTheAmountsAndNothingOverlaps() {
        let tiles = Treemap.tiles(Self.groups, in: Self.size, spacing: 6, smallest: 1)
        #expect(tiles.map(\.indices) == [[1], [0], [4], [2], [3], [5], [6], [7], [8]])
        let each = 420.0 * 386 / Self.groups.reduce(0, +)
        for tile in tiles {
            #expect(abs(Self.area(tile.frame, spacing: 6) - Self.groups[tile.indices[0]] * each) < 0.01)
            #expect(tile.frame.minX >= 0 && tile.frame.minY >= 0)
            #expect(tile.frame.maxX < 414.001 && tile.frame.maxY < 380.001)
            for other in tiles where other != tile {
                #expect(tile.frame.maxX + 5.99 < other.frame.minX || other.frame.maxX + 5.99 < tile.frame.minX
                    || tile.frame.maxY + 5.99 < other.frame.minY || other.frame.maxY + 5.99 < tile.frame.minY)
            }
        }
    }

    @Test func equalAmountsMakeASquareOfSquares() {
        let tiles = Treemap.tiles([5, 5, 5, 5], in: CGSize(width: 206, height: 206), spacing: 6, smallest: 44)
        #expect(tiles.allSatisfy { $0.frame.width == 100 && $0.frame.height == 100 })
        #expect(tiles.map(\.indices) == [[0], [1], [2], [3]])
    }

    /// A small amount alone would be a sliver, so the last ones share a tile.
    @Test func smallAmountsShareATile() throws {
        let amounts: [Double] = [1_000, 4, 900, 3, 2]
        let tiles = Treemap.tiles(amounts, in: CGSize(width: 300, height: 300), spacing: 6, smallest: 10)
        #expect(tiles.flatMap(\.indices).sorted() == [0, 1, 2, 3, 4])
        #expect(tiles.allSatisfy { min($0.frame.width, $0.frame.height) >= 10 })
        #expect(tiles.contains { $0.indices.count > 1 })
        // Together they can be the largest.
        let many = Treemap.tiles([10] + Array(repeating: 1.0, count: 40), in: CGSize(width: 200, height: 200),
                                 spacing: 4, smallest: 44)
        #expect(try #require(many.first).indices.count > 1)
        for smallest in stride(from: 0.0, through: 200, by: 12) {
            let tiles = Treemap.tiles(Self.groups, in: Self.size, spacing: 6, smallest: smallest)
            #expect(tiles.flatMap(\.indices).sorted() == Array(0..<9))
            #expect(tiles.count == 1 || tiles.allSatisfy { min($0.frame.width, $0.frame.height) >= smallest })
        }
    }

    /// Rent beside small bills: the rent keeps its tile, and the bills share
    /// one that's as large as it has to be.
    @Test func aLargeAmountKeepsItsTileBesideSmallOnes() throws {
        let sizes = [CGSize(width: 361, height: 220), CGSize(width: 220, height: 361), CGSize(width: 120, height: 96)]
        for size in sizes {
            let tiles = Treemap.tiles([12, 2_300, 9, 15], in: size, spacing: 6, smallest: 44)
            #expect(tiles.map(\.indices) == [[1], [3, 0, 2]])
            #expect(tiles.allSatisfy { min($0.frame.width, $0.frame.height) >= 44 })
            let (large, shared) = (tiles[0].frame, tiles[1].frame)
            #expect(Self.area(shared, spacing: 6) <= Self.area(large, spacing: 6) * 1.001)
        }
        // One small amount gets a tile of its own.
        let two = Treemap.tiles([2_300, 12], in: Self.size, spacing: 6, smallest: 44)
        #expect(two.map(\.indices) == [[0], [1]])
        // Two large ones both keep theirs.
        let three = Treemap.tiles([1_000, 4, 900, 3, 2], in: Self.size, spacing: 6, smallest: 44)
        #expect(three.map(\.indices) == [[0], [2], [1, 3, 4]])
        // Too small a map for two tiles is one.
        #expect(Treemap.tiles([2_300, 12], in: CGSize(width: 80, height: 80), spacing: 6, smallest: 44).count == 1)
    }

    /// A tile drawn larger than its amount never passes a larger amount's:
    /// the small payments share one at its true size before any grows.
    @Test func aSmallerAmountNeverHasALargerTile() {
        let many: [[Double]] = [[1_850, 116, 95, 80, 40, 14], [2_300, 15, 12, 9], [900, 850, 30, 20, 1],
                                [500, 60, 50, 40, 30, 20, 10, 5, 2, 1], [1_000, 3], [400, 390, 380, 2]]
        let widths: [Double] = [160, 220, 361, 520, 700]
        for amounts in many {
            for (width, height) in widths.flatMap({ width in [110.0, 160, 220, 300].map { (width, $0) } }) {
                let size = CGSize(width: width, height: height)
                let tiles = Treemap.tiles(amounts, in: size, spacing: 6, smallest: 44)
                #expect(tiles.flatMap(\.indices).sorted() == Array(amounts.indices))
                let alone = tiles.filter { $0.indices.count == 1 }
                    .map { (amount: amounts[$0.indices[0]], area: Self.area($0.frame, spacing: 6)) }
                for small in alone {
                    for large in alone where large.amount > small.amount {
                        #expect(small.area <= large.area * 1.001, "\(amounts) in \(width) × \(height)")
                    }
                }
                #expect(tiles.count > 1)
            }
        }
    }

    @Test func nothingToShow() {
        #expect(Treemap.tiles([], in: Self.size, spacing: 6, smallest: 44).isEmpty)
        #expect(Treemap.tiles([0, -5, .nan], in: Self.size, spacing: 6, smallest: 44).isEmpty)
        #expect(Treemap.tiles([5], in: .zero, spacing: 6, smallest: 44).isEmpty)
        #expect(Treemap.tiles([0, 5], in: CGSize(width: 9, height: 9), spacing: 6, smallest: 44)
            == [Treemap.Tile(indices: [1], frame: CGRect(x: 0, y: 0, width: 9, height: 9))])
    }

    @Test func aGroupsTilesStayInsideIt() {
        let groups: [[Double]] = [[780], [287, 278, 0], [290, 69, 42], [1], [1, 2]]
        let outer = Treemap.tiles([780, 565, 401, 1, 3], in: Self.size, spacing: 7, smallest: 44)
        let tiles = Treemap.nested(groups, in: Self.size, spacing: 7, smallest: 44, innerSpacing: 3, innerSmallest: 24)
        // The two tiny groups share a tile, without a look inside.
        #expect(tiles.filter { $0.groups.count > 1 }.allSatisfy { $0.indices.isEmpty })
        #expect(Set(tiles.flatMap(\.groups)) == [0, 1, 2, 3, 4])
        for tile in tiles {
            let frame = outer.first { $0.indices == tile.groups }?.frame ?? .zero
            #expect(tile.frame.minX >= frame.minX - 0.001 && tile.frame.maxX <= frame.maxX + 0.001)
            #expect(tile.frame.minY >= frame.minY - 0.001 && tile.frame.maxY <= frame.maxY + 0.001)
        }
        #expect(tiles.filter { $0.groups == [1] }.map(\.indices) == [[0], [1]])
    }
}
