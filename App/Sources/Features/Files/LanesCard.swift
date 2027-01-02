import Model
import SwiftUI
import Tracker

/// Every open account with the days its files cover next to each other
/// (UI.md, "Files"): light where they do, strong where a file was just
/// added, hatched where days are missing, and a dot where a value was typed.
/// The line under each says the one thing that matters.
struct LanesCard: View {
    let overview: FilesOverview
    let words: FilesWords
    /// How many transactions are new, by account.
    let counts: [AccountID: Int]
    let isWide: Bool

    @Environment(LibraryStore.self) private var library

    /// Where the lanes are on a wide page, for every row and the months alike.
    private static let name: CGFloat = 190, line: CGFloat = 200, value: CGFloat = 110

    /// The narrowest card with a column for each part. A small Mac window or
    /// half an iPad's screen hasn't got the room, and the lanes need it.
    private static let columns: CGFloat = 840

    var body: some View {
        if isWide {
            ViewThatFits(in: .horizontal) {
                card(inColumns: true)
                    .frame(minWidth: Self.columns, idealWidth: Self.columns, maxWidth: .infinity)
                card(inColumns: false)
            }
        } else {
            card(inColumns: false)
        }
    }

    private func card(inColumns: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if inColumns {
                HStack(spacing: Metrics.l) {
                    Color.clear.frame(width: Self.name, height: 1)
                    LaneMonths(lanes: overview.lanes)
                    Color.clear.frame(width: Self.line + Metrics.l + Self.value, height: 1)
                }
                .padding(.bottom, Metrics.s)
            } else {
                LaneMonths(lanes: overview.lanes)
                    .padding(.bottom, Metrics.xs)
            }
            ForEach(overview.rows) { row in
                if row.id != overview.rows.first?.id || inColumns { Divider() }
                LaneRowButton(row: row) {
                    if inColumns { wide(row) } else { narrow(row) }
                }
            }
        }
        .padding(.horizontal, Metrics.l)
        .padding(.top, Metrics.l)
        .padding(.bottom, Metrics.xs)
        .cardSurface()
    }

    private func narrow(_ row: FilesOverview.Row) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                name(row)
                Spacer(minLength: 0)
                value(row)
            }
            LaneView(lane: row.lane, lanes: overview.lanes, height: 10)
            HStack(alignment: .firstTextBaseline) {
                line(row)
                Spacer(minLength: Metrics.s)
                new(row)
            }
            .font(.app(.footnote))
        }
        .padding(.vertical, Metrics.m)
    }

    private func wide(_ row: FilesOverview.Row) -> some View {
        HStack(spacing: Metrics.l) {
            name(row)
                .frame(width: Self.name, alignment: .leading)
            LaneView(lane: row.lane, lanes: overview.lanes, height: 18)
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                line(row)
                new(row)
            }
            .font(.app(.footnote))
            .frame(width: Self.line, alignment: .leading)
            value(row)
                .frame(width: Self.value, alignment: .trailing)
        }
        .frame(minHeight: 58)
    }

    private func name(_ row: FilesOverview.Row) -> some View {
        Text(verbatim: row.account.name)
            .font(.app(.body).weight(.semibold))
            .foregroundStyle(Palette.ink)
            .lineLimit(2)
            .multilineTextAlignment(.leading)
            .privacySensitiveInFeedback()
    }

    @ViewBuilder
    private func value(_ row: FilesOverview.Row) -> some View {
        if let value = row.value {
            AmountText(value, currency: row.account.currency)
                .font(.app(.body))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .layoutPriority(1)
        } else {
            // Keeps its column.
            Text(verbatim: "")
        }
    }

    private func line(_ row: FilesOverview.Row) -> some View {
        AmountSentenceText(words.line(row, accounts: library.library.accounts))
            .fontWeight(row.status.asks ? .semibold : .regular)
            .foregroundStyle(row.status.asks ? Palette.warning : Palette.secondaryInk)
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func new(_ row: FilesOverview.Row) -> some View {
        if let count = counts[row.id] {
            Text(verbatim: "\(count) new")
                .fontWeight(.semibold)
                .foregroundStyle(Palette.accent)
                .fixedSize()
        }
    }
}

extension FilesOverview.Status {
    /// Whether only you can say what's open.
    var asks: Bool {
        switch self {
        case .missing, .repeated, .needsBalance: true
        case .onItsWay, .upTo, .updated, .empty: false
        }
    }
}

/// A row that opens what its line asks, or the account's files, or for one
/// whose value you type that.
private struct LaneRowButton<Label: View>: View {
    let row: FilesOverview.Row
    @ViewBuilder let label: Label

    @Environment(AppNavigation.self) private var navigation
    @Environment(LibraryStore.self) private var library

    var body: some View {
        Button(action: open) {
            label.contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("files.row.\(row.id)")
    }

    private func open() {
        switch row.status {
        case .missing(let gap): navigation.show(.gap(gap.key))
        case .repeated(let pair): navigation.show(.payment(pair.key))
        case .needsBalance(let date) where library.canSetBalance(row.account):
            navigation.show(.balance(row.id, date))
        case .needsBalance, .onItsWay, .upTo, .updated, .empty:
            if row.hasFiles {
                navigation.show(.account(row.id))
            } else if library.takesTypedValue(row.account) {
                navigation.show(.value(row.id))
            } else {
                navigation.showAccount(row.id)
            }
        }
    }
}

/// The months over the lanes.
private struct LaneMonths: View {
    let lanes: FileLanes

    @Environment(\.locale) private var locale

    /// As wide as a month's name gets.
    private static let name: CGFloat = 40

    var body: some View {
        GeometryReader { proxy in
            ForEach(lanes.months.filter(\.isNamed)) { month in
                // One that just began ends where the lanes do.
                let start = month.at * proxy.size.width, last = proxy.size.width - Self.name
                Text(verbatim: month.month.firstDay.dateValue.formatted(.dateTime.month(.abbreviated).locale(locale)))
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize()
                    .frame(width: Self.name, alignment: start > last ? .trailing : .leading)
                    .offset(x: min(start, last))
            }
        }
        .frame(height: 16)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityHidden(true)
    }
}

/// One account's lane.
struct LaneView: View {
    let lane: FileLanes.Lane
    let lanes: FileLanes
    let height: CGFloat

    var body: some View {
        Canvas { context, size in
            let track = Path(roundedRect: CGRect(x: 0, y: (size.height - height) / 2, width: size.width, height: height),
                             cornerRadius: 3)
            context.fill(track, with: .color(Palette.gridline))
            context.drawLayer { layer in
                layer.clip(to: track)
                for part in lane.parts { draw(part, in: layer, size) }
                for month in lanes.months.dropFirst() {
                    layer.fill(Path(CGRect(x: month.at * size.width - 0.75, y: 0, width: 1.5, height: size.height)),
                               with: .color(Palette.card))
                }
            }
            for dot in lane.dots {
                let center = CGPoint(x: min(max(dot * size.width, 7), size.width - 7), y: size.height / 2)
                context.fill(Self.circle(at: center, radius: 7), with: .color(Palette.card))
                context.fill(Self.circle(at: center, radius: 5), with: .color(Palette.secondaryInk))
            }
        }
        .frame(height: max(height, 14))
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }

    private func draw(_ part: FileLanes.Part, in context: GraphicsContext, _ size: CGSize) {
        // A day or two still shows.
        let width = max((part.to - part.from) * size.width, 3)
        let box = CGRect(x: min(part.from * size.width, size.width - width), y: (size.height - height) / 2, width: width,
                         height: height)
        switch part.kind {
        case .covered: context.fill(Path(box), with: .color(Palette.accent.opacity(0.4)))
        case .added: context.fill(Path(box), with: .color(Palette.accent))
        case .missing:
            context.fill(Path(box), with: .color(Palette.card))
            context.fill(Path(box), with: .color(Palette.warning.opacity(0.15)))
            context.drawLayer { layer in
                layer.clip(to: Path(box))
                var lines = Path()
                for x in stride(from: box.minX - height, through: box.maxX, by: 5) {
                    lines.move(to: CGPoint(x: x, y: box.maxY))
                    lines.addLine(to: CGPoint(x: x + height, y: box.minY))
                }
                layer.stroke(lines, with: .color(Palette.warning), lineWidth: 1.5)
            }
        }
    }

    private static func circle(at center: CGPoint, radius: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
    }
}
