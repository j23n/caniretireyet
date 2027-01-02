import CoreGraphics
import Foundation
import Model
import Tracker

/// So far's cash flow laid out to draw (UI.md, "Where your money went"):
/// columns of nodes, left to right, each as tall as its amount, and the
/// ribbons between them, as wide as what flows.
///
/// - On the Mac and iPad (`splitsPay`), who paid what reached your accounts,
///   where the income lines say so (``IncomeSource``), and what went into
///   pensions when some did.
/// - What came in, whole.
/// - What the pay saved, what was spent, and the tax when there's some.
/// - What was saved, by account group (``CashFlow/splitsSaved``, and only
///   without one-offs, which the groups would count too); what was spent,
///   by category, with *No category yet* (``CashFlow/splitsSpending``).
///
/// Everything adds up to *Your pay*'s numbers, so the layout only places
/// them; the view draws it.
struct CashFlowLayout: Hashable {
    /// What a node stands for.
    enum Role: Hashable {
        case moneyIn, pension, cameIn, saved, spent, tax
        case income(String)
        case otherIncome
        case group(AccountGroup)
        case category(CategoryID)
        case otherCategories
        case notSorted
    }

    struct Node: Hashable, Identifiable {
        let role: Role
        let amount: Decimal
        let column: Int
        /// Its top and height, in points.
        var y: CGFloat = 0
        var height: CGFloat = 0
        /// Where its label's middle goes, moved apart from its neighbours'.
        var labelY: CGFloat = 0

        var id: Role { role }
        var midY: CGFloat { y + height / 2 }
    }

    struct Link: Hashable {
        let from: Role
        let to: Role
        let amount: Decimal
        /// Its top where it leaves `from` and where it reaches `to`, and its width.
        var fromY: CGFloat = 0
        var toY: CGFloat = 0
        var thickness: CGFloat = 0
    }

    private(set) var nodes: [Node]
    private(set) var links: [Link]
    let columns: Int

    /// The most categories drawn one by one; the rest fold into one node.
    static let mostCategories = 7

    /// The cash flow's nodes and links, not yet placed; `nil` when it can't
    /// be drawn (``CashFlow/canBeDrawn``). With `splitsPay`, what came in
    /// starts as who paid it and what went into pensions.
    init?(_ flow: CashFlow, splitsPay: Bool = true) {
        guard flow.canBeDrawn else { return nil }
        let pay = flow.pay
        var nodes: [Node] = []
        var links: [Link] = []
        var column = 0
        let income = splitsPay ? IncomeSource.sources(flow) : nil
        if splitsPay, pay.pension > 0 || income != nil {
            var sources: [(Role, Decimal)] = [(.moneyIn, pay.moneyIn)]
            if let income {
                sources = income.named.map { (.income($0.name), $0.amount) } + [(.otherIncome, income.rest)]
            }
            for (role, amount) in sources + [(.pension, pay.pension)] where amount > 0 {
                nodes.append(Node(role: role, amount: amount, column: 0))
                links.append(Link(from: role, to: .cameIn, amount: amount))
            }
            column = 1
        }
        nodes.append(Node(role: .cameIn, amount: pay.cameIn, column: column))
        column += 1
        let middle: [(Role, Decimal)] = [(.saved, pay.savedFromPay), (.spent, pay.spent), (.tax, pay.tax)]
        for (role, amount) in middle where amount > 0 {
            nodes.append(Node(role: role, amount: amount, column: column))
            links.append(Link(from: .cameIn, to: role, amount: amount))
        }
        column += 1
        var last: [Node] = []
        if flow.splitsSaved, pay.oneOffs == 0, pay.savedFromPay > 0 {
            for group in flow.savedByGroup {
                last.append(Node(role: .group(group.group), amount: group.amount, column: column))
                links.append(Link(from: .saved, to: .group(group.group), amount: group.amount))
            }
        }
        if flow.splitsSpending, pay.spent > 0 {
            let entries = flow.categories.entries
            let shown = entries.count > Self.mostCategories ? Self.mostCategories - 1 : entries.count
            for entry in entries.prefix(shown) {
                last.append(Node(role: .category(entry.category), amount: entry.amount, column: column))
                links.append(Link(from: .spent, to: .category(entry.category), amount: entry.amount))
            }
            let rest = entries.dropFirst(shown).reduce(Decimal(0)) { $0 + $1.amount }
            if rest > 0 {
                last.append(Node(role: .otherCategories, amount: rest, column: column))
                links.append(Link(from: .spent, to: .otherCategories, amount: rest))
            }
            if flow.notSorted > 0 {
                last.append(Node(role: .notSorted, amount: flow.notSorted, column: column))
                links.append(Link(from: .spent, to: .notSorted, amount: flow.notSorted))
            }
        }
        nodes += last
        self.nodes = nodes
        self.links = links
        columns = last.isEmpty ? column : column + 1
    }

    /// The nodes of `column`, top to bottom.
    func nodes(in column: Int) -> [Node] {
        nodes.filter { $0.column == column }
    }

    /// The last column, when it splits what was saved or spent: the parts
    /// iPhone draws without their names.
    var lastSplit: [Node]? {
        let last = nodes(in: columns - 1)
        return last.contains { $0.role == .spent || $0.role == .saved } ? nil : last
    }

    /// The node for `role`.
    func node(_ role: Role) -> Node? {
        nodes.first { $0.role == role }
    }

    /// Places the nodes and links in `height` points, with `gap` points
    /// between a column's nodes, and moves each column's labels at least
    /// `labelHeight` apart.
    ///
    /// One scale for every column: the one that fits the column with the
    /// most nodes. The first columns are centred; the last starts each
    /// node's children at their parent's top, pushed down below the one
    /// before and back up to fit.
    mutating func place(height: CGFloat, gap: CGFloat, labelHeight: CGFloat) {
        let total = nodes.first { $0.role == .cameIn }?.amount ?? 0
        guard total > 0, height > 0 else { return }
        var scale = CGFloat.infinity
        for column in 0..<columns {
            let inColumn = nodes(in: column)
            let amount = inColumn.reduce(Decimal(0)) { $0 + $1.amount }
            guard amount > 0 else { continue }
            let room = height - gap * CGFloat(inColumn.count - 1)
            scale = min(scale, max(room, 1) / CGFloat(amount.doubleValue))
        }
        guard scale.isFinite else { return }
        let lastColumn = columns - 1
        for column in 0..<columns {
            let indices = nodes.indices.filter { nodes[$0].column == column }
            for index in indices {
                nodes[index].height = max(1, CGFloat(nodes[index].amount.doubleValue) * scale)
            }
            let used = indices.reduce(CGFloat(0)) { $0 + nodes[$1].height } + gap * CGFloat(indices.count - 1)
            var y = column == lastColumn && column > 0 ? 0 : max(0, (height - used) / 2)
            for index in indices {
                if column == lastColumn, column > 0, let parent = parentTop(of: nodes[index].role) {
                    y = max(y, parent)
                }
                nodes[index].y = y
                y += nodes[index].height + gap
            }
            // Back up to fit: the last node ends at `height` at most.
            var bottom = height
            for index in indices.reversed() {
                if nodes[index].y + nodes[index].height > bottom {
                    nodes[index].y = max(0, bottom - nodes[index].height)
                }
                bottom = nodes[index].y - gap
            }
            let labels = Self.spread(indices.map { nodes[$0].midY }, apart: labelHeight, in: height)
            for (index, labelY) in zip(indices, labels) {
                nodes[index].labelY = labelY
            }
        }
        var outgoing: [Role: CGFloat] = [:]
        var incoming: [Role: CGFloat] = [:]
        for index in links.indices {
            let link = links[index]
            guard let from = node(link.from), let to = node(link.to) else { continue }
            let thickness = CGFloat(link.amount.doubleValue) * scale
            links[index].thickness = thickness
            links[index].fromY = from.y + outgoing[link.from, default: 0]
            links[index].toY = to.y + incoming[link.to, default: 0]
            outgoing[link.from, default: 0] += thickness
            incoming[link.to, default: 0] += thickness
        }
    }

    /// The top of the node a last-column node's link comes from.
    private func parentTop(of role: Role) -> CGFloat? {
        guard let link = links.first(where: { $0.to == role }) else { return nil }
        return node(link.from)?.y
    }

    /// `centres`, in order, moved apart so that each is at least `apart`
    /// below the one before, and back up so that the last fits in `height`.
    static func spread(_ centres: [CGFloat], apart: CGFloat, in height: CGFloat) -> [CGFloat] {
        guard !centres.isEmpty else { return [] }
        var placed = centres
        for index in placed.indices.dropFirst() {
            placed[index] = max(placed[index], placed[index - 1] + apart)
        }
        var limit = height - apart / 2
        for index in placed.indices.reversed() {
            placed[index] = min(placed[index], limit)
            limit = placed[index] - apart
        }
        if let first = placed.first, first < apart / 2 {
            let shift = apart / 2 - first
            placed = placed.map { $0 + shift }
        }
        return placed
    }
}
