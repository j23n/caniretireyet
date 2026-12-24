import Glance
import Model
import SwiftUI

/// One block of a ``BlockMap``: something with an amount, such as a group
/// of spending.
struct Block: Identifiable, Hashable {
    /// What a block says under its name.
    enum Value: Hashable {
        /// An amount of money, hidden by the eye.
        case amount(Decimal, CurrencyCode? = nil)
        /// Words, short on the block and in full in a list and for
        /// VoiceOver: "4.8 yr" and "4.8 years".
        case words(short: String, full: String)
    }

    let id: String
    var name: String
    var emoji: String
    var tint: BlockTint
    /// The block's share of the map.
    var area: Double
    var value: Value
    /// What VoiceOver says after the value, such as "of 520 €, over by
    /// 45 €". Left out while amounts are hidden.
    var spokenDetail: String?
    /// Whether the name is the person's own, which a feedback screenshot hides.
    var isPersonal = false

    init(id: String, name: String, emoji: String, tint: BlockTint, area: Double, value: Value,
         spokenDetail: String? = nil, isPersonal: Bool = false) {
        self.id = id
        self.name = name
        self.emoji = emoji
        self.tint = tint
        self.area = area
        self.value = value
        self.spokenDetail = spokenDetail
        self.isPersonal = isPersonal
    }

    /// A category's or a group's block.
    init(_ category: SpendingCategory, area: Double, value: Value, spokenDetail: String? = nil) {
        self.init(id: category.id.rawValue, name: category.name, emoji: category.effectiveEmoji,
                  tint: BlockTint(category), area: area, value: value, spokenDetail: spokenDetail,
                  isPersonal: !category.isBuiltIn)
    }
}

/// Blocks whose areas are their amounts (UI.md, "The new design"; Glance's
/// ``Treemap``). Tapping one opens it. Blocks too small to tap share one,
/// which opens a menu of them.
///
/// - At the largest text sizes it's a list instead.
/// - While amounts are hidden, or a feedback screenshot is taken, the
///   blocks are all the same size and in the order given, in the list too:
///   their areas, and an order by them, give amounts away.
///
///     BlockMap(blocks: groups, height: 380) { open($0) }
struct BlockMap: View {
    let blocks: [Block]
    let height: CGFloat
    /// The one whose page is beside the blocks, which gets a border.
    let chosen: Block.ID?
    /// `nil` for blocks that open nothing.
    let open: ((Block) -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.hidesPersonalData) private var hidesPersonalData
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(blocks: [Block], height: CGFloat, chosen: Block.ID? = nil, open: ((Block) -> Void)? = nil) {
        self.blocks = blocks
        self.height = height
        self.chosen = chosen
        self.open = open
    }

    private var isEven: Bool { redactionReasons.hidesAmounts || hidesPersonalData }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            let shown = blocks.filter { $0.area > 0 }
            BlockList(blocks: isEven ? shown : shown.sorted { $0.area > $1.area }, open: open)
        } else {
            GeometryReader { proxy in
                map(in: proxy.size)
            }
            .frame(height: height)
            .environment(\.chosenBlock, chosen)
        }
    }

    private func map(in size: CGSize) -> some View {
        let areas = blocks.map { isEven && $0.area > 0 ? 1 : $0.area }
        let tiles = Treemap.tiles(areas, in: size, spacing: 6, smallest: Calm.touchTarget)
        return ZStack(alignment: .topLeading) {
            ForEach(tiles, id: \.key) { tile in
                BlockTile(blocks: tile.indices.map { blocks[$0] }, open: open)
                    .frame(width: tile.frame.width, height: tile.frame.height)
                    .offset(x: tile.frame.minX, y: tile.frame.minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .animation(reduceMotion ? nil : .snappy, value: tiles)
        .accessibilityElement(children: .contain)
    }
}

/// Groups of blocks: each group's blocks next to each other in the group's
/// part of the map, as ``BlockMap`` lays out one kind. Small blocks of one
/// group share a tile, and so do small groups.
struct NestedBlockMap: View {
    let groups: [[Block]]
    let height: CGFloat
    /// `nil` for blocks that open nothing.
    let open: ((Block) -> Void)?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.hidesPersonalData) private var hidesPersonalData
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(groups: [[Block]], height: CGFloat, open: ((Block) -> Void)? = nil) {
        self.groups = groups
        self.height = height
        self.open = open
    }

    private var isEven: Bool { redactionReasons.hidesAmounts || hidesPersonalData }

    var body: some View {
        if dynamicTypeSize.isAccessibilitySize {
            let shown = groups.flatMap { $0.filter { $0.area > 0 } }
            BlockList(blocks: isEven ? shown : shown.sorted { $0.area > $1.area }, open: open)
        } else {
            GeometryReader { proxy in
                map(in: proxy.size)
            }
            .frame(height: height)
        }
    }

    private func map(in size: CGSize) -> some View {
        let areas = groups.map { group in group.map { isEven && $0.area > 0 ? 1 : $0.area } }
        let tiles = Treemap.nested(areas, in: size, spacing: 8, smallest: Calm.touchTarget, innerSpacing: 3,
                                   innerSmallest: Calm.touchTarget)
        return ZStack(alignment: .topLeading) {
            ForEach(tiles, id: \.key) { tile in
                BlockTile(blocks: blocks(of: tile), sharedTint: tile.groups.count == 1 ? tint(of: tile) : .neutral,
                          open: open)
                    .frame(width: tile.frame.width, height: tile.frame.height)
                    .offset(x: tile.frame.minX, y: tile.frame.minY)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .animation(reduceMotion ? nil : .snappy, value: tiles)
        .accessibilityElement(children: .contain)
    }

    private func blocks(of tile: Treemap.NestedTile) -> [Block] {
        guard tile.groups.count == 1, let group = tile.groups.first else {
            return tile.groups.flatMap { groups[$0].filter { $0.area > 0 } }
        }
        return tile.indices.map { groups[group][$0] }
    }

    private func tint(of tile: Treemap.NestedTile) -> BlockTint {
        tile.groups.first.flatMap { groups[$0].first?.tint } ?? .neutral
    }
}

private extension Treemap.NestedTile {
    /// The same for the block as it moves; one for the tile a group's small
    /// blocks share, and one for the tile the small groups share.
    var key: [Int] {
        guard groups.count == 1, let group = groups.first else { return [] }
        return indices.count == 1 ? [group, indices[0]] : [group]
    }
}

private extension Treemap.Tile {
    /// The same for the block as it moves, so it's animated; one for the
    /// tile the small blocks share.
    var key: Int { indices.count == 1 ? indices[0] : -1 }
}

private extension EnvironmentValues {
    /// The block of a ``BlockMap`` whose page is beside it.
    @Entry var chosenBlock: Block.ID?
}

/// One tile: a block, or the small ones that share it.
private struct BlockTile: View {
    let blocks: [Block]
    /// The color of a tile several blocks share.
    var sharedTint: BlockTint = .neutral
    let open: ((Block) -> Void)?

    @Environment(\.chosenBlock) private var chosen

    var body: some View {
        if blocks.count == 1, let block = blocks.first {
            BlockButton(block: block, open: open) {
                BlockFace(tint: block.tint) {
                    BlockContent(block: block)
                }
                .overlay {
                    if block.id == chosen {
                        RoundedRectangle(cornerRadius: Calm.blockRadius, style: .continuous)
                            .strokeBorder(block.tint.solid, lineWidth: 3)
                    }
                }
            }
            .accessibilityAddTraits(block.id == chosen ? .isSelected : [])
        } else {
            Menu {
                ForEach(blocks) { block in
                    let name = Text(verbatim: "\(block.emoji) \(block.name)")
                    if let open {
                        Button { open(block) } label: { name }
                    } else {
                        name
                    }
                }
            } label: {
                BlockFace(tint: sharedTint) {
                    ViewThatFits {
                        Text(verbatim: blocks.prefix(3).map(\.emoji).joined())
                        Text(verbatim: blocks.prefix(2).map(\.emoji).joined())
                        Text(verbatim: "…")
                    }
                    .font(.app(.body))
                    .lineLimit(1)
                }
            }
            .menuStyle(.button)
            .menuIndicator(.hidden)
            .buttonStyle(.plain)
            .accessibilityLabel(Text("\(blocks.count) smaller ones"))
        }
    }
}

/// A block that opens something, or only says what it is.
private struct BlockButton<Face: View>: View {
    let block: Block
    let open: ((Block) -> Void)?
    @ViewBuilder var face: Face

    var body: some View {
        if let open {
            Button { open(block) } label: { face }
                .buttonStyle(.plain)
                .spokenBlock(block)
        } else {
            face
                .accessibilityElement(children: .ignore)
                .spokenBlock(block)
        }
    }
}

/// A block's surface, filled by its content.
private struct BlockFace<Content: View>: View {
    let tint: BlockTint
    @ViewBuilder var content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Calm.blockRadius, style: .continuous)
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(tint.ink)
            .background(tint.surface, in: shape)
            .clipShape(shape)
            .contentShape(shape)
    }
}

/// As much of a block as fits: its emoji, name and value, large to small;
/// its emoji and value; or its emoji alone.
private struct BlockContent: View {
    let block: Block

    var body: some View {
        ViewThatFits(in: [.horizontal, .vertical]) {
            tall(.app(.largeTitle), emoji: .app(.largeTitle))
            tall(.app(.title), emoji: .app(.title))
            tall(.app(.title2), emoji: .app(.title2))
            tall(.app(.title3), emoji: .app(.title3))
            VStack(alignment: .leading, spacing: 0) {
                emoji.font(.app(.title3))
                Spacer(minLength: 0)
                BlockValue(value: block.value).font(.app(.headline).bold())
            }
            .padding(9)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            HStack(spacing: 6) {
                emoji
                BlockValue(value: block.value).font(.app(.subheadline).bold())
            }
            .padding(.horizontal, 9)
            emoji.font(.app(.title3))
            emoji.font(.app(.caption))
        }
    }

    private var emoji: some View {
        Text(verbatim: block.emoji).lineLimit(1)
    }

    private func tall(_ value: Font, emoji emojiFont: Font) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            emoji.font(emojiFont)
            Spacer(minLength: 2)
            Text(verbatim: block.name)
                .font(.app(.subheadline).weight(.semibold))
                .lineLimit(1)
                .privacySensitiveInFeedback(block.isPersonal)
            BlockValue(value: block.value).font(value.bold())
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }
}

/// A block's value, short.
private struct BlockValue: View {
    let value: Block.Value
    var isFull = false

    var body: some View {
        switch value {
        case .amount(let amount, let currency):
            AmountText(amount, currency: currency, short: !isFull, tabular: false).lineLimit(1)
        case .words(let short, let full):
            Text(verbatim: isFull ? full : short).lineLimit(1).privacySensitiveInFeedback()
        }
    }
}

/// The blocks as rows, for the largest text sizes: the largest first.
private struct BlockList: View {
    let blocks: [Block]
    let open: ((Block) -> Void)?

    var body: some View {
        VStack(spacing: 6) {
            ForEach(blocks) { block in
                BlockButton(block: block, open: open) {
                    BlockFace(tint: block.tint) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                                Text(verbatim: block.emoji)
                                Text(verbatim: block.name)
                                    .multilineTextAlignment(.leading)
                                    .privacySensitiveInFeedback(block.isPersonal)
                            }
                            BlockValue(value: block.value, isFull: true)
                                .fontWeight(.bold)
                                .minimumScaleFactor(0.6)
                        }
                        .font(.app(.body))
                        .padding(Metrics.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private extension View {
    /// Reads `block` as one thing: "Groceries, 565 € of 520 €, over by 45 €".
    func spokenBlock(_ block: Block) -> some View {
        modifier(SpokenBlock(block: block))
    }
}

private struct SpokenBlock: ViewModifier {
    let block: Block

    @Environment(\.baseCurrency) private var baseCurrency
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.locale) private var locale

    func body(content: Content) -> some View {
        content.accessibilityLabel(Text(verbatim: label))
    }

    private var label: String {
        let hidden = redactionReasons.hidesAmounts
        var words: String
        switch block.value {
        case .amount(let amount, let currency):
            words = hidden ? "amount hidden"
                : AmountFormat.amount(amount, currency: currency ?? baseCurrency, precision: .whole, locale: locale)
        case .words(_, let full):
            words = full
        }
        if !hidden, let detail = block.spokenDetail { words += " \(detail)" }
        return "\(block.name), \(words)"
    }
}

/// A made-up month as blocks, for the previews and the screen tests.
struct BlockSamples: View {
    /// The groups, with what's kept.
    static let month: [Block] = {
        let amounts: [Decimal] = [780, 565, 276, 181, 145, 159, 249, 48, 401]
        let groups = zip(LibrarySettings().allGroups, amounts).map { group, amount in
            Block(group, area: amount.doubleValue, value: .amount(amount), spokenDetail: "of 300 €")
        }
        return groups + [Block(id: "kept", name: "You kept", emoji: "🌴", tint: .kept, area: 1_402,
                               value: .amount(1_402))]
    }()

    static let times: [Block] = zip(LibrarySettings().allGroups, [9, 5.7, 3.1, 1.8, 5, 1.8, 2.3, 0.4, 0.1])
        .map { group, years in
            Block(group, area: years, value: .words(short: "\(years) yr", full: "\(years) years"))
        }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                BlockMap(blocks: Self.month, height: 380) { _ in }
                BlockMap(blocks: Self.times, height: 380) { _ in }
                HStack {
                    Button("Keep") {}.buttonStyle(.calm(.main))
                    Button("Undo") {}.buttonStyle(.calm(.quiet))
                    Text("45 € over").foregroundStyle(Calm.over)
                    Text("See all").foregroundStyle(Calm.link)
                }
            }
            .padding()
        }
        .background(Palette.page)
    }
}

#Preview("Blocks") {
    BlockSamples().previewEnvironment()
}

#Preview("Blocks in groups") {
    let month = BlockSamples.month
    NestedBlockMap(groups: [Array(month.prefix(3)), Array(month.suffix(2))], height: 380) { _ in }
        .padding()
        .previewEnvironment()
}

#Preview("Blocks, dark") {
    BlockSamples().previewEnvironment().preferredColorScheme(.dark)
}

#Preview("Blocks, hidden") {
    BlockSamples().previewEnvironment().redacted(reason: .privacy)
}

#Preview("Blocks, large text") {
    BlockSamples().previewEnvironment().environment(\.dynamicTypeSize, .accessibility3)
}
