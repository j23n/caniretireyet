import Model
import SwiftUI
import Tracker

/// Every trade of an account that records them (UI.md, "An account's
/// trades"), by month, or a table on the Mac, with a filter; under them the
/// values that record a broker's statement, as a check. *See All* on its
/// page opens it.
struct AccountTradesScreen: View {
    let id: AccountID

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var filter = TradeListFilter()
    @State private var addsTrade = false
    @State private var edits = AccountEdits()

    // The words the iPhone and Mac layouts share.
    static let noTrades = "No trades yet. Import the broker's transactions for this account, or add one."
    private static let statementsNote = "Values that record a broker statement, as a check on the trades. A cash "
        + "that differs from the trades counts as money added or taken out, and positions that differ are pointed "
        + "out on the account's page."

    var body: some View {
        if let account = library.account(id) {
            let trades = TradeList(account: id, library: library.library, valuator: library.valuator,
                                   filter: filter, locale: locale)
            let statements = AccountDetailData.statements(of: id, valuations: library.valuator.valuations(for: id),
                                                          valuator: library.valuator)
            content(trades, statements, currency: account.currency)
                .personalNavigationTitle(account.name, hidden: "Trades")
                #if os(iOS)
                .navigationBarTitleDisplayMode(.inline)
                #endif
                .toolbar {
                    ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
                }
                .sheet(isPresented: $addsTrade) { AddTradeSheet(account: id) }
                .accountEdits($edits, of: account)
        } else {
            ContentUnavailableView("This account no longer exists", systemImage: "questionmark.folder")
        }
    }

    #if os(macOS)
    private func content(_ trades: TradeList, _ statements: [AccountStatementRow],
                         currency: CurrencyCode) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                macTradesCard(trades, currency: currency)
                if !statements.isEmpty {
                    Card("Broker checks") {
                        AccountStatementsTable(rows: statements, currency: currency,
                                               delete: { edits.deletion = .valuation($0) })
                        Text(Self.statementsNote)
                            .font(.app(.caption))
                            .foregroundStyle(Palette.mutedInk)
                    }
                }
            }
            .padding(Metrics.xl)
            .frame(maxWidth: 920, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
    }

    /// The trades as a table, with the filter.
    private func macTradesCard(_ trades: TradeList, currency: CurrencyCode) -> some View {
        Card {
            if trades.isEmpty {
                Text(Self.noTrades)
                    .foregroundStyle(Palette.secondaryInk)
            } else if trades.shownCount == 0 {
                Text("No trades match the filter.")
                    .foregroundStyle(Palette.secondaryInk)
            } else {
                TradesTable(items: trades.items, currency: currency, delete: { edits.deletion = .trade($0) })
            }
        } header: {
            SectionHeader("Trades") {
                HStack(spacing: Metrics.m) {
                    Text(tradeCountText(trades))
                        .font(.app(.caption))
                        .foregroundStyle(Palette.mutedInk)
                    if !trades.isEmpty {
                        TradeFilterMenu(list: trades, filter: $filter)
                            .controlSize(.small)
                            .fixedSize()
                    }
                    addTradeButton
                        .controlSize(.small)
                }
            }
        }
    }
    #else
    private func content(_ trades: TradeList, _ statements: [AccountStatementRow],
                         currency: CurrencyCode) -> some View {
        List {
            tradeSections(trades, currency: currency)
            if !statements.isEmpty {
                Section {
                    ForEach(statements) { row in
                        AccountStatementListRow(row: row, currency: currency)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                deleteButton { edits.deletion = .valuation(row.id) }
                            }
                    }
                } header: {
                    Text("Broker checks")
                } footer: {
                    Text(Self.statementsNote + " Swipe one to delete it.")
                }
            }
        }
    }

    /// The count and the filter, then a section per month, newest first.
    /// Swipe or long-press a trade to delete it.
    @ViewBuilder
    private func tradeSections(_ trades: TradeList, currency: CurrencyCode) -> some View {
        Section {
            if !trades.isEmpty {
                HStack {
                    Text(tradeCountText(trades))
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                    Spacer(minLength: Metrics.s)
                    TradeFilterMenu(list: trades, filter: $filter)
                        .labelStyle(.titleAndIcon)
                        .font(.app(.footnote))
                }
            } else {
                Text(Self.noTrades)
                    .foregroundStyle(Palette.secondaryInk)
            }
            addTradeButton
        }
        ForEach(trades.sections) { month in
            Section {
                ForEach(month.items) { item in
                    TradeListRowView(item: item, currency: currency)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            deleteButton { edits.deletion = .trade(item.id) }
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                edits.deletion = .trade(item.id)
                            } label: {
                                Label("Delete Trade…", systemImage: "trash")
                            }
                        }
                }
            } header: {
                Text(verbatim: month.title(locale: locale))
                    .privacySensitiveInFeedback()
            }
        }
    }

    /// A swipe action's *Delete*, which asks first.
    private func deleteButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label("Delete", systemImage: "trash")
        }
        .tint(Palette.critical)
    }
    #endif

    /// "24 trades", or "3 of 24 trades" with a filter.
    private func tradeCountText(_ trades: TradeList) -> String {
        let total = trades.totalCount == 1 ? "1 trade" : "\(trades.totalCount) trades"
        return trades.shownCount == trades.totalCount ? total : "\(trades.shownCount) of \(total)"
    }

    /// *Add Trade…*, while the account is open.
    @ViewBuilder
    private var addTradeButton: some View {
        if library.account(id)?.isClosed == false {
            Button("Add Trade…") { addsTrade = true }
                .disabled(!library.canEdit)
        }
    }
}

/// An account's income and gains by year (UI.md, "An account's trades").
struct AccountIncomeScreen: View {
    let id: AccountID

    @Environment(LibraryStore.self) private var library

    var body: some View {
        if let account = library.account(id) {
            ScrollView {
                Card {
                    TradeIncomeColumns(years: TradeIncomeYear.years(of: id, valuator: library.valuator),
                                       currency: account.currency)
                    Text("Realized gains use the average cost. Dividends and interest are before tax withheld.")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(Metrics.l)
                .frame(maxWidth: 920, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.page)
            .personalNavigationTitle(account.name, hidden: "Income and gains")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
            }
        } else {
            ContentUnavailableView("This account no longer exists", systemImage: "questionmark.folder")
        }
    }
}

// MARK: - Broker checks

/// A statement's positions in words ("2 positions listed, as the trades
/// give"), in warning ink when one differs from the trades.
private struct AccountStatementPositions: View {
    let row: AccountStatementRow

    var body: some View {
        if let text = row.positionsText {
            Text(text)
                .foregroundStyle(row.mismatchCount > 0 ? Palette.warning : Palette.secondaryInk)
                .privacySensitiveInFeedback()
        }
    }
}

#if os(iOS)
/// One statement of a trades account in the iPhone list: date, positions
/// and note; the cash it shows and how much of it no trade records.
private struct AccountStatementListRow: View {
    let row: AccountStatementRow
    let currency: CurrencyCode

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AmountFormat.mediumDate(row.valuation.date))
                    .foregroundStyle(Palette.ink)
                    .privacySensitiveInFeedback()
                AccountStatementPositions(row: row)
                    .font(.app(.caption))
                if let note = row.valuation.note {
                    Text(note)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.secondaryInk)
                        .lineLimit(2)
                        .privacySensitiveInFeedback()
                }
            }
            Spacer(minLength: Metrics.s)
            VStack(alignment: .trailing, spacing: 2) {
                if let cash = row.cash {
                    HStack(spacing: 4) {
                        Text("cash")
                            .foregroundStyle(Palette.secondaryInk)
                        AmountText(cash, currency: currency, precision: .cents)
                            .foregroundStyle(Palette.ink)
                    }
                }
                if let difference = row.cashDifference {
                    HStack(spacing: 4) {
                        Text("not in the trades")
                            .foregroundStyle(Palette.secondaryInk)
                        DeltaText(difference, currency: currency, precision: .automatic, showsArrow: false)
                    }
                    .font(.app(.caption))
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
#endif

#if os(macOS)
/// A trades account's statements as a table on the Mac: date, cash, the
/// part of it no trade records, positions and note, as tall as its lines
/// (`PageTable`). The context menu deletes one.
private struct AccountStatementsTable: View {
    let rows: [AccountStatementRow]
    let currency: CurrencyCode
    let delete: (ValuationKey) -> Void

    private enum Columns {
        static let date = PageTableColumn(min: 100, max: 120)
        static let cash = PageTableColumn(min: 100, max: 160, alignment: .trailing)
        static let difference = PageTableColumn(min: 110, max: 160, alignment: .trailing)
        static let positions = PageTableColumn(min: 160, max: 280)
        static let note = PageTableColumn(min: 0, max: .infinity)
    }

    var body: some View {
        PageTable(rows, open: { _ in }) {
            Text("Date").pageTableColumn(Columns.date)
            Text("Cash").pageTableColumn(Columns.cash)
            Text("Not in the trades").pageTableColumn(Columns.difference)
            Text("Positions").pageTableColumn(Columns.positions)
            Text("Note").pageTableColumn(Columns.note)
        } row: { row in
            Text(AmountFormat.mediumDate(row.valuation.date))
                .monospacedDigit()
                .privacySensitiveInFeedback()
                .pageTableColumn(Columns.date)
            Group {
                if let cash = row.cash {
                    AmountText(cash, currency: currency, precision: .cents)
                } else {
                    Text("")
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .pageTableColumn(Columns.cash)
            Group {
                if let difference = row.cashDifference {
                    DeltaText(difference, currency: currency, precision: .automatic, showsArrow: false)
                } else {
                    Text("")
                }
            }
            .frame(maxWidth: .infinity, alignment: .trailing)
            .pageTableColumn(Columns.difference)
            AccountStatementPositions(row: row)
                .lineLimit(2)
                .pageTableColumn(Columns.positions)
            Text(row.valuation.note ?? "")
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback()
                .pageTableColumn(Columns.note)
        } menu: { row in
            Button("Delete Statement…", role: .destructive) { delete(row.id) }
        }
    }
}
#endif

// MARK: - Income and gains

/// A trades account's income and gains, a year per column: as many columns
/// of at least 220 points as fit, like an adaptive `LazyVGrid`. Not lazy, so
/// the page measures its height exactly.
private struct TradeIncomeColumns: View {
    let years: [TradeIncomeYear]
    let currency: CurrencyCode

    private static let columnWidth: CGFloat = 220

    var body: some View {
        ViewThatFits(in: .horizontal) {
            grid(columns: 3)
            grid(columns: 2)
            grid(columns: 1)
        }
    }

    private func grid(columns: Int) -> some View {
        Grid(alignment: .topLeading, horizontalSpacing: Metrics.xl, verticalSpacing: Metrics.l) {
            ForEach(Array(stride(from: 0, to: years.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(start..<(start + columns), id: \.self) { index in
                        if index < years.count {
                            TradeIncomeYearView(year: years[index], currency: currency)
                                .frame(minWidth: Self.columnWidth, idealWidth: Self.columnWidth, maxWidth: .infinity,
                                       alignment: .topLeading)
                        } else {
                            // Keeps a short last row in the same columns.
                            Color.clear
                                .frame(minWidth: Self.columnWidth, idealWidth: Self.columnWidth, maxWidth: .infinity,
                                       maxHeight: 0)
                        }
                    }
                }
            }
        }
    }
}

#Preview("Trades") {
    NavigationStack { AccountTradesScreen(id: "directa").appDestinations() }.previewEnvironment()
}

#Preview("Trades with a mismatch") {
    NavigationStack { AccountTradesScreen(id: "directa").appDestinations() }
        .previewEnvironment(PreviewLibrary.withStatementMismatch)
}

#Preview("Income and gains") {
    NavigationStack { AccountIncomeScreen(id: "directa").appDestinations() }.previewEnvironment()
}
