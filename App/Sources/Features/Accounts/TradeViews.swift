import Model
import SwiftUI
import Tracker

// The pieces of a trades account's detail (UI.md, "Account detail" for
// trades accounts): the Mac's table of holdings, the trades list (a table
// on the Mac), the income and gains by year, and the issue banners. The data is
// in `TradeListData.swift`.

// MARK: - Icons

/// A trade type's icon, in the accent colour.
struct TradeTypeIcon: View {
    let type: TradeType

    var body: some View {
        Image(systemName: TradeTypeDisplay.systemImage(type))
            .foregroundStyle(Palette.accent)
            .frame(width: 24)
            .accessibilityHidden(true)
    }
}

// MARK: - Holdings

#if os(macOS)
/// A trades account's holdings as a grid on the Mac: each with its
/// quantity, what was paid for one, its price, its value and its gain since
/// it was bought; then the cash and the total.
struct TradeHoldingsGrid: View {
    let account: AccountID
    let holdings: TradeHoldings
    let currency: CurrencyCode

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        Grid(alignment: .trailing, horizontalSpacing: Metrics.l, verticalSpacing: Metrics.m) {
            GridRow {
                Text("Holding")
                    .gridColumnAlignment(.leading)
                Text(verbatim: quantityTitle)
                Text("You paid")
                Text("Price")
                Text("Worth")
                Text("Gain")
            }
            .font(.app(.caption).weight(.semibold))
            .foregroundStyle(Palette.secondaryInk)
            Divider()
            ForEach(holdings.rows) { row in
                GridRow {
                    NavigationLink(value: AccountsPage.holding(account, row.instrument)) {
                        Text(verbatim: library.library.instruments[row.instrument]?.ticker ?? row.name)
                            .foregroundStyle(Palette.accent)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .gridCellAnchor(.leading)
                    .privacySensitiveInFeedback()
                    Text(QuantityFormat.quantity(row.quantity, locale: locale))
                        .monospacedDigit()
                        .privacySensitiveAmount()
                    if let average = row.averageCost {
                        Text(QuantityFormat.unitPrice(average, currency: currency, locale: locale))
                            .monospacedDigit()
                            .privacySensitiveAmount()
                    } else {
                        none
                    }
                    Text(row.price.map { QuantityFormat.unitPrice($0.price, currency: $0.currency, locale: locale) } ?? "–")
                        .monospacedDigit()
                        .privacySensitiveInFeedback()
                    if let amount = row.amount {
                        AmountText(amount, currency: currency)
                    } else {
                        Text("No price").foregroundStyle(Palette.secondaryInk)
                    }
                    if let gain = row.gain {
                        DeltaText(gain, currency: currency, showsArrow: false)
                    } else {
                        none
                    }
                }
                Divider()
            }
            if let cash = holdings.cash {
                GridRow {
                    Text("Cash")
                    Text("").gridCellColumns(3)
                    AmountText(cash, currency: currency)
                    Text("")
                }
                Divider()
            }
            GridRow {
                Text("Total")
                Text("").gridCellColumns(3)
                AmountText(holdings.total, currency: currency)
                if let gain = holdings.totalGain {
                    DeltaText(gain, currency: currency, showsArrow: false)
                } else {
                    none
                }
            }
            .fontWeight(.semibold)
        }
        .lineLimit(1)
    }

    private var none: some View { Text("–").foregroundStyle(Palette.mutedInk) }

    /// "Shares" when that's all it holds.
    private var quantityTitle: String {
        holdings.rows.allSatisfy { $0.unit == nil || $0.unit == .share } ? "Shares" : "Quantity"
    }
}
#endif

// MARK: - Trades list

/// One trade in the iPhone list: its type's icon, what it was ("Buy
/// 0,10383916 BTC") over its price, date and note ("at 101.437,76 € · 1 Oct
/// 2025"), and on the other side the cash it moved, marked "paid from
/// outside" for a trade paid from another account, with a sale's gain. At
/// the largest text sizes the amounts go under the description.
struct TradeListRowView: View {
    let item: TradeListItem
    let currency: CurrencyCode

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
            TradeTypeIcon(type: item.type)
            if dynamicTypeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: Metrics.xs) {
                    description
                    amounts(alignment: .leading)
                }
            } else {
                description
                Spacer(minLength: Metrics.s)
                amounts(alignment: .trailing)
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// "Buy 0,10383916 BTC" over "at 101.437,76 € · 1 Oct 2025 · note".
    private var description: some View {
        VStack(alignment: .leading, spacing: 2) {
            AmountSentenceText(item.title)
                .foregroundStyle(Palette.ink)
            Text(verbatim: item.subtitle)
                .font(.app(.caption))
                .foregroundStyle(Palette.secondaryInk)
                .lineLimit(3)
                .privacySensitiveInFeedback()
        }
    }

    /// The cash it moved, "paid from outside", the gain, "Needs a look".
    private func amounts(alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            if let amount = item.amount {
                AmountText(amount, currency: currency, precision: .cents, signed: true)
                    .foregroundStyle(Palette.ink)
            } else {
                Text("Amount unknown")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
            if let label = item.settlementLabel {
                Text(verbatim: label)
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
            }
            if let gain = item.realizedGain {
                HStack(spacing: 4) {
                    Text("gain")
                        .foregroundStyle(Palette.secondaryInk)
                    DeltaText(gain, currency: currency, precision: .automatic, showsArrow: false)
                }
                .font(.app(.caption))
            }
            if item.hasIssue {
                Label("Needs a look", systemImage: "exclamationmark.triangle")
                    .font(.app(.caption))
                    .foregroundStyle(Palette.warning)
            }
        }
        .fixedSize(horizontal: !dynamicTypeSize.isAccessibilitySize, vertical: false)
    }
}

/// The trades list's filter: by instrument and by type.
struct TradeFilterMenu: View {
    let list: TradeList
    @Binding var filter: TradeListFilter

    var body: some View {
        Menu {
            Picker("Instrument", selection: $filter.instrument) {
                Text("All instruments").tag(InstrumentID?.none)
                ForEach(list.instruments) { option in
                    Text(verbatim: option.name).tag(Optional(option.value))
                }
            }
            Picker("Type", selection: $filter.type) {
                Text("All types").tag(TradeType?.none)
                ForEach(list.types) { option in
                    Text(verbatim: option.name).tag(Optional(option.value))
                }
            }
            if filter.isActive {
                Button("Show All Trades") { filter = TradeListFilter() }
            }
        } label: {
            Label("Filter", systemImage: filter.isActive
                ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
    }
}

#if os(macOS)
/// The trades as a table on the Mac: date, type, instrument, quantity,
/// price, amount and note. The context menu deletes one.
/// It's as tall as its lines, so the account's page scrolls them with the
/// rest (`PageTable`).
struct TradesTable: View {
    let items: [TradeListItem]
    let currency: CurrencyCode
    let delete: (TradeKey) -> Void

    private enum Columns {
        static let date = PageTableColumn(min: 100, max: 120)
        static let type = PageTableColumn(min: 80, max: 140)
        static let instrument = PageTableColumn(min: 50, max: 140)
        static let quantity = PageTableColumn(min: 64, max: 120, alignment: .trailing)
        static let price = PageTableColumn(min: 72, max: 130, alignment: .trailing)
        static let amount = PageTableColumn(min: 84, max: 140, alignment: .trailing)
        static let note = PageTableColumn(min: 0, max: .infinity)
    }

    var body: some View {
        PageTable(items, open: { _ in }) {
            Text("Date").pageTableColumn(Columns.date)
            Text("Type").pageTableColumn(Columns.type)
            Text("Instrument").pageTableColumn(Columns.instrument)
            Text("Quantity").pageTableColumn(Columns.quantity)
            Text("Price").pageTableColumn(Columns.price)
            Text("Amount").pageTableColumn(Columns.amount)
            Text("Note").pageTableColumn(Columns.note)
        } row: { item in
            Text(AmountFormat.mediumDate(item.date))
                .monospacedDigit()
                .privacySensitiveInFeedback()
                .pageTableColumn(Columns.date)
            TradeTableTypeCell(item: item)
                .pageTableColumn(Columns.type)
            Text(item.instrumentLabel ?? "")
                .privacySensitiveInFeedback()
                .pageTableColumn(Columns.instrument)
            TradeTableQuantityCell(item: item)
                .pageTableColumn(Columns.quantity)
            Text(item.priceText ?? "")
                .monospacedDigit()
                .frame(maxWidth: .infinity, alignment: .trailing)
                .privacySensitiveInFeedback()
                .pageTableColumn(Columns.price)
            TradeTableAmountCell(item: item, currency: currency)
                .pageTableColumn(Columns.amount)
            Text([item.settlementLabel, item.trade.note].compactMap { $0 }.joined(separator: " · "))
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback()
                .pageTableColumn(Columns.note)
        } menu: { item in
            Button("Delete Trade…", role: .destructive) { delete(item.id) }
        }
    }
}

private struct TradeTableTypeCell: View {
    let item: TradeListItem

    var body: some View {
        HStack(spacing: Metrics.xs) {
            Image(systemName: TradeTypeDisplay.systemImage(item.type))
                .foregroundStyle(Palette.accent)
            Text(verbatim: TradeTypeDisplay.name(item.type))
            if item.hasIssue {
                Image(systemName: "exclamationmark.triangle")
                    .foregroundStyle(Palette.warning)
                    .help("Needs a look: see the notes above the list.")
            }
        }
    }
}

/// A trade's quantity (``QuantityFormat``), or a split's ratio; hidden with the eye button.
private struct TradeTableQuantityCell: View {
    let item: TradeListItem

    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            if let quantity = item.trade.quantity {
                Text(QuantityFormat.quantity(quantity, locale: locale))
                    .monospacedDigit()
                    .privacySensitiveAmount()
            } else if let ratio = item.trade.ratio {
                Text(verbatim: "× " + AmountFormat.number(ratio, maxDigits: 6, locale: locale))
                    .monospacedDigit()
            } else {
                Text("")
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

private struct TradeTableAmountCell: View {
    let item: TradeListItem
    let currency: CurrencyCode

    var body: some View {
        Group {
            if let amount = item.amount {
                AmountText(amount, currency: currency, precision: .cents, signed: true)
            } else {
                Text("Unknown")
                    .foregroundStyle(Palette.mutedInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
#endif

// MARK: - Income and gains

/// One year of income and gains: realized gains, dividends, interest, fees
/// and taxes, and the net.
struct TradeIncomeYearView: View {
    let year: TradeIncomeYear
    let currency: CurrencyCode

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            Text(verbatim: String(year.year))
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .privacySensitiveInFeedback()
            ForEach(year.lines) { line in
                HStack {
                    Text(verbatim: line.name)
                        .foregroundStyle(Palette.secondaryInk)
                    Spacer(minLength: Metrics.s)
                    if line.isCharge {
                        AmountText(line.amount, currency: currency, precision: .cents, signed: true)
                    } else {
                        DeltaText(line.amount, currency: currency, precision: .cents, showsArrow: false)
                    }
                }
                .font(.app(.footnote))
            }
            HStack {
                Text("Net")
                    .fontWeight(.semibold)
                Spacer(minLength: Metrics.s)
                DeltaText(year.net, currency: currency, precision: .cents, showsArrow: false)
                    .fontWeight(.semibold)
            }
            .font(.app(.footnote))
            if let note = year.unknownGainNote {
                Text(verbatim: note)
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Issues

/// The notes about an account's trades as banners, each with its fix.
struct TradeIssueBanners: View {
    let notes: [TradeIssueNote]
    let perform: (TradeIssueAction) -> Void

    var body: some View {
        VStack(spacing: Metrics.s) {
            ForEach(notes) { note in
                StatusBanner(note.isError ? .warning : .info, note.title, message: note.message,
                             personal: [.title, .message], actionTitle: note.actionTitle,
                             action: note.action.map { action in { perform(action) } })
            }
        }
    }
}

/// The trades pieces of Directa in the preview library, in a list.
private struct TradesPiecesPreview: View {
    @Environment(\.locale) private var locale

    var body: some View {
        let library = PreviewLibrary.library
        let valuator = PreviewLibrary.valuator
        let list = TradeList(account: "directa", library: library, valuator: valuator, locale: locale)
        let data = AccountDetailData(account: library.accounts["directa"]!, library: library, valuator: valuator,
                                     today: PreviewLibrary.latestCheckIn, stalenessThreshold: 45)
        List {
            Section("Trades") {
                ForEach(list.items.prefix(5)) { item in
                    TradeListRowView(item: item, currency: "EUR")
                }
            }
            Section("Income & gains") {
                ForEach(data.incomeYears) { year in
                    TradeIncomeYearView(year: year, currency: "EUR")
                }
            }
        }
    }
}

#Preview("Trades pieces") {
    TradesPiecesPreview()
        .previewEnvironment()
}

#Preview("Trades pieces, large text") {
    TradesPiecesPreview()
        .dynamicTypeSize(.accessibility2)
        .previewEnvironment()
}

#Preview("Trades pieces, German") {
    TradesPiecesPreview()
        .environment(\.locale, Locale(identifier: "de_DE"))
        .previewEnvironment()
}
