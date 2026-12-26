import DeviceSync
import Model
import SwiftUI
import Tracker

/// One account (UI.md, "Account detail"): its value and change, a history
/// chart with new-money ticks, the list of valuations, the details, and
/// closing, reopening and deleting. On the Mac the valuations are a table.
/// Imported values are read-only (a wrong one can be deleted). An account
/// that takes typed values (`Account.acceptsTypedValues`) offers *Update
/// Value…*, and its typed values open *Edit Value* (`TypedValueSheet`).
///
/// An account that records trades shows, instead of its values, its
/// holdings with average cost and share, its trades by month (a table on
/// the Mac), its income and gains by year, what's wrong
/// with its trades, and the values that record a statement (docs/TRADES.md).
///
/// Pushing an `AccountID` onto any navigation stack shows it.
struct AccountDetailScreen: View {
    let accountID: AccountID

    @Environment(LibraryStore.self) private var library
    @Environment(AppPreferences.self) private var preferences
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    @State private var action: AccountAction?
    /// What waits for the user to confirm deleting it.
    @State private var pendingDeletion: AccountDeletion?
    /// Why the last change failed, shown in an alert.
    @State private var error: String?
    @State private var fillsPastPrices = false
    /// The question about what two devices changed that's open.
    @State private var question: SyncQuestion?
    @State private var tradeFilter = TradeListFilter()
    @State private var addsTrade = false
    /// The part of a trades account the segmented control shows on
    /// iPhone; `nil` for the first.
    @State private var part: AccountDetailSection?

    init(accountID: AccountID) {
        self.accountID = accountID
    }

    // The words the iPhone and Mac layouts share.
    private static let incomeNote =
        "Realised gains use the average cost. Dividends and interest are before tax withheld."
    private static let noTrades =
        "No trades yet. Import the broker's transactions for this account, or add one."
    private static let statementsNote = "Values that record a broker statement, as a check on the trades. A cash "
        + "that differs from the trades counts as money added or taken out, and positions that differ are pointed "
        + "out above."

    var body: some View {
        if let account = library.account(accountID) {
            let data = AccountDetailData(account: account, library: library.library, valuator: library.valuator,
                                         today: .today(), stalenessThreshold: preferences.stalenessThreshold)
            let trades: TradeList? = account.recordsTrades
                ? TradeList(account: accountID, library: library.library, valuator: library.valuator,
                            filter: tradeFilter, locale: locale)
                : nil
            layout(data, trades: trades)
                .personalNavigationTitle(account.name, hidden: "Account")
                .toolbar { toolbarContent }
                .sheet(item: $action) { action in
                    AccountActionSheet(action: action)
                }
                .sheet(isPresented: $addsTrade) {
                    AddTradeSheet(account: accountID)
                }
                .pastPricesSheet(isPresented: $fillsPastPrices)
                .syncQuestionSheet($question)
                .confirmationDialog(deletionTitle(of: account), isPresented: confirmsDeletion,
                                    titleVisibility: .visible, presenting: pendingDeletion) { deletion in
                    Button(deletion.buttonTitle, role: .destructive) { delete(deletion) }
                } message: { deletion in
                    Text(verbatim: deletionMessage(deletion, of: account))
                }
                .alert("Couldn't change the account", isPresented: showsError, presenting: error) { _ in
                    Button("OK", role: .cancel) {}
                } message: { error in
                    Text(error)
                }
        } else {
            ContentUnavailableView("This account no longer exists", systemImage: "questionmark.folder")
        }
    }

    @ViewBuilder
    private func layout(_ data: AccountDetailData, trades: TradeList?) -> some View {
        #if os(macOS)
        macLayout(data, trades: trades)
        #else
        listLayout(data, trades: trades)
        #endif
    }

    // MARK: iPhone and iPad

    /// One card with the value and the chart, under a line with the group;
    /// then for a trades account a segmented control between its holdings,
    /// trades (with the broker's own numbers) and income, showing one at a time.
    private func listLayout(_ data: AccountDetailData, trades: TradeList?) -> some View {
        let parts = Self.parts(of: data)
        let selected: AccountDetailSection? = if let part, parts.contains(part) { part } else { parts.first }
        return List {
            Section {
                AccountDetailHeader(data: data, savedHasTile: AccountMonthTiles.shows(data))
                    .listRowSeparator(.hidden)
                AccountHistoryChart(points: data.history, savedTicks: data.savedTicks, currency: data.currency)
                    .padding(.vertical, Metrics.xs)
                    .listRowSeparator(.hidden)
                chartNotes(data)
                if !data.account.isClosed, data.emptySince == nil {
                    AccountUpdateBar(account: data.account)
                }
            } header: {
                Text(data.subtitle)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .textCase(nil)
                    .lineLimit(1)
                    .privacySensitiveInFeedback()
            }
            if sync.lastChoice != nil {
                SyncChoiceBanner(account: accountID)
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
            }
            if AccountMonthTiles.shows(data) {
                Section {
                    AccountMonthTiles(data: data)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        .listRowBackground(Color.clear)
                }
            }
            if let since = data.emptySince {
                Section {
                    emptyAccountBanner(since)
                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                        .listRowBackground(Color.clear)
                }
            }
            if hasPages(data.account) {
                Section { pageLinks(data.account) }
            }
            ForEach(data.sections, id: \.self) { section in
                if section == .statements {
                    // The broker's own numbers check the trades, so they're with them.
                    if selected == .trades { listSection(section, data, trades: trades, showsHeader: true) }
                } else if !parts.contains(section) {
                    listSection(section, data, trades: trades, showsHeader: true)
                } else if section == selected {
                    if parts.count > 1 {
                        Section {
                            partPicker(parts, selected: section)
                        }
                    }
                    listSection(section, data, trades: trades, showsHeader: parts.count < 2)
                }
            }
            Section {
                AccountInfoRows(account: data.account)
            } header: {
                Text("Details")
            }
            Section {
                lifecycleButtons(data)
            }
            Section {
                Button("Delete Account…", role: .destructive) {
                    pendingDeletion = .account
                }
                .disabled(!library.canEdit)
            } footer: {
                Text("Deleting is for mistakes. To stop tracking an account, close it: it keeps its history.")
            }
        }
        #if os(iOS)
        .listSectionSpacing(.compact)
        #endif
    }

    /// The parts of a trades account the segmented control switches between.
    private static func parts(of data: AccountDetailData) -> [AccountDetailSection] {
        data.sections.filter { [.holdings, .trades, .income].contains($0) }
    }

    /// *Holdings | Trades | Income*.
    private func partPicker(_ parts: [AccountDetailSection], selected: AccountDetailSection) -> some View {
        Picker("Show", selection: Binding(get: { selected }, set: { part = $0 })) {
            ForEach(parts, id: \.self) { option in
                Text(option.title).tag(option)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .listRowInsets(EdgeInsets())
        .listRowBackground(Color.clear)
    }

    /// A part of the page in the iPhone list. `showsHeader: false` leaves
    /// out its title, which the segmented control above it already shows.
    @ViewBuilder
    private func listSection(_ section: AccountDetailSection, _ data: AccountDetailData,
                             trades: TradeList?, showsHeader: Bool) -> some View {
        let currency = data.currency
        switch section {
        case .tradeIssues:
            Section {
                TradeIssueBanners(notes: data.tradeIssues) { perform($0) }
                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                    .listRowBackground(Color.clear)
            }
        case .holdings:
            if let holdings = data.tradeHoldings {
                Section {
                    TradeHoldingsRows(account: accountID, holdings: holdings, currency: currency)
                } header: {
                    if showsHeader {
                        Text("Holdings")
                    }
                } footer: {
                    Text("From the trades, at the latest prices. The average cost is what was paid per unit, fees "
                        + "included; the gain is the value minus it.")
                }
            }
        case .trades:
            if let trades {
                tradeSections(trades, currency: currency, showsHeader: showsHeader)
            }
        case .income:
            Section {
                ForEach(data.incomeYears) { year in
                    TradeIncomeYearView(year: year, currency: currency)
                        .padding(.vertical, 2)
                }
            } header: {
                if showsHeader {
                    Text("Income & gains")
                }
            } footer: {
                Text(Self.incomeNote)
            }
        case .statements:
            Section {
                ForEach(data.statements) { row in
                    AccountStatementListRow(row: row, currency: currency)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            deleteButton(.valuation(row.id))
                        }
                }
            } header: {
                if showsHeader {
                    Text("Broker checks")
                }
            } footer: {
                Text(Self.statementsNote + " Swipe one to delete it.")
            }
        case .values:
            Section {
                if data.valuations.isEmpty {
                    Text(data.noValuesText)
                        .foregroundStyle(Palette.secondaryInk)
                }
                ForEach(data.valuations) { row in
                    valuationRow(row, data)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            deleteButton(.valuation(row.id))
                        }
                }
            } header: {
                Text("Values")
            } footer: {
                if !data.valuations.isEmpty {
                    Text(data.valuesSource
                        + (data.account.acceptsTypedValues ? " Tap a typed value to change it, or swipe a wrong one "
                            + "to delete it." : " Swipe a wrong one to delete it.")
                        + (data.movedNote.map { " " + $0 } ?? ""))
                }
            }
        }
    }

    /// A value in the iPhone list: a typed one opens *Edit Value* when
    /// tapped; an imported one is read-only.
    @ViewBuilder
    private func valuationRow(_ row: AccountValuationRow, _ data: AccountDetailData) -> some View {
        if let asked = sync.question(for: row.id) {
            Button {
                question = asked.question
            } label: {
                AccountValuationListRow(row: row, currency: data.currency, conflict: asked.value)
            }
        } else if data.isEditable(row) {
            Button {
                action = AccountAction(.editValue(row.id), accountID)
            } label: {
                AccountValuationListRow(row: row, currency: data.currency)
            }
        } else {
            AccountValuationListRow(row: row, currency: data.currency)
        }
    }

    /// A swipe action's *Delete*, which asks first.
    private func deleteButton(_ deletion: AccountDeletion) -> some View {
        Button {
            pendingDeletion = deletion
        } label: {
            Label("Delete", systemImage: "trash")
        }
        .tint(Palette.critical)
    }

    // MARK: Mac

    #if os(macOS)
    /// One scrolling page. Everything on it is as tall as its content, and
    /// nothing scrolls on its own: the values and trades are `PageTable`s,
    /// not `Table`s with a guessed height, and the income years aren't a
    /// lazy grid, so the page's height is exact and it scrolls to its last
    /// button.
    private func macLayout(_ data: AccountDetailData, trades: TradeList?) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                Card {
                    AccountDetailHeader(data: data)
                    AccountHistoryChart(points: data.history, savedTicks: data.savedTicks, currency: data.currency,
                                        height: 240)
                    if !data.account.isClosed, data.emptySince == nil {
                        AccountUpdateBar(account: data.account)
                    }
                    chartNotes(data)
                }
                SyncChoiceBanner(account: accountID)
                if let since = data.emptySince {
                    emptyAccountBanner(since)
                }
                if hasPages(data.account) {
                    HStack(spacing: Metrics.m) { pageLinks(data.account) }
                        .buttonStyle(.bordered)
                }
                ForEach(data.sections, id: \.self) { section in
                    macSection(section, data, trades: trades)
                }
                Card("Details") {
                    VStack(alignment: .leading, spacing: Metrics.s) {
                        AccountInfoRows(account: data.account)
                    }
                }
                HStack(spacing: Metrics.m) {
                    lifecycleButtons(data)
                    Spacer()
                    Button("Delete Account…", role: .destructive) {
                        pendingDeletion = .account
                    }
                    .disabled(!library.canEdit)
                }
                .buttonStyle(.bordered)
            }
            .padding(Metrics.xl)
            .frame(maxWidth: 920, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .personalNavigationSubtitle(data.subtitle)
    }

    @ViewBuilder
    private func macSection(_ section: AccountDetailSection, _ data: AccountDetailData,
                            trades: TradeList?) -> some View {
        let currency = data.currency
        switch section {
        case .tradeIssues:
            TradeIssueBanners(notes: data.tradeIssues) { perform($0) }
        case .holdings:
            if let holdings = data.tradeHoldings {
                Card("Holdings") {
                    if holdings.rows.isEmpty && holdings.cash == nil {
                        Text("No positions: the trades leave nothing held yet.")
                            .foregroundStyle(Palette.secondaryInk)
                    } else {
                        TradeHoldingsGrid(account: accountID, holdings: holdings, currency: currency)
                    }
                }
            }
        case .trades:
            if let trades {
                macTradesCard(trades, currency: currency)
            }
        case .income:
            Card("Income & gains") {
                TradeIncomeColumns(years: data.incomeYears, currency: currency)
                Text(Self.incomeNote)
                    .font(.app(.caption))
                    .foregroundStyle(Palette.mutedInk)
            }
        case .statements:
            Card {
                AccountStatementsTable(rows: data.statements, currency: currency,
                                       delete: { pendingDeletion = .valuation($0) })
                Text(Self.statementsNote)
                    .font(.app(.caption))
                    .foregroundStyle(Palette.mutedInk)
            } header: {
                SectionHeader("Broker checks")
            }
        case .values:
            Card {
                if data.valuations.isEmpty {
                    Text(data.noValuesText)
                        .foregroundStyle(Palette.secondaryInk)
                } else {
                    AccountValuationsTable(
                        rows: data.valuations, currency: currency,
                        showsMoneyInOut: data.valuationsShowMoneyInOut,
                        showsInterest: data.valuationsShowInterest,
                        editable: library.canEdit ? Set(data.valuations.filter(data.isEditable).map(\.id)) : [],
                        conflict: { sync.question(for: $0)?.value },
                        choose: { question = sync.question(for: $0)?.question },
                        edit: { action = AccountAction(.editValue($0), accountID) },
                        delete: { pendingDeletion = .valuation($0) })
                }
                if let note = data.movedNote {
                    Text(note)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.mutedInk)
                }
            } header: {
                SectionHeader("Values") {
                    Text(data.account.acceptsTypedValues
                        ? data.valuesSource + " Double-click a typed value to edit it." : data.valuesSource)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.mutedInk)
                }
            }
        }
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
                TradesTable(items: trades.items, currency: currency, delete: { pendingDeletion = .trade($0) })
            }
        } header: {
            SectionHeader("Trades") {
                HStack(spacing: Metrics.m) {
                    Text(tradeCountText(trades))
                        .font(.app(.caption))
                        .foregroundStyle(Palette.mutedInk)
                    if !trades.isEmpty {
                        TradeFilterMenu(list: trades, filter: $tradeFilter)
                            .controlSize(.small)
                            .fixedSize()
                    }
                    addTradeButton
                        .controlSize(.small)
                }
            }
        }
    }
    #endif

    // MARK: Trades

    /// The count and the filter, then a section per month, newest first.
    /// Swipe or long-press a trade to delete it.
    @ViewBuilder
    private func tradeSections(_ trades: TradeList, currency: CurrencyCode, showsHeader: Bool) -> some View {
        Section {
            if !trades.isEmpty {
                HStack {
                    Text(tradeCountText(trades))
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                    Spacer(minLength: Metrics.s)
                    TradeFilterMenu(list: trades, filter: $tradeFilter)
                        .labelStyle(.titleAndIcon)
                        .font(.app(.footnote))
                }
            } else {
                Text(Self.noTrades)
                    .foregroundStyle(Palette.secondaryInk)
            }
            addTradeButton
        } header: {
            if showsHeader {
                Text("Trades")
            }
        }
        ForEach(trades.sections) { month in
            Section {
                ForEach(month.items) { item in
                    TradeListRowView(item: item, currency: currency)
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            deleteButton(.trade(item.id))
                        }
                        .contextMenu {
                            Button(role: .destructive) {
                                pendingDeletion = .trade(item.id)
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

    /// "24 trades", or "3 of 24 trades" with a filter.
    private func tradeCountText(_ trades: TradeList) -> String {
        let total = trades.totalCount == 1 ? "1 trade" : "\(trades.totalCount) trades"
        return trades.shownCount == trades.totalCount ? total : "\(trades.shownCount) of \(total)"
    }

    /// *Add Trade…*, while the account is open.
    @ViewBuilder
    private var addTradeButton: some View {
        if library.account(accountID)?.isClosed == false {
            Button("Add Trade…") { addsTrade = true }
                .disabled(!library.canEdit)
        }
    }

    // MARK: Its pages

    /// Whether it has transactions to search, or is a wallet to count.
    private func hasPages(_ account: Account) -> Bool {
        library.library.lines(for: account.id).contains { !$0.isRemoved } || countsCash(account)
    }

    private func countsCash(_ account: Account) -> Bool { account.kind == .wallet && !account.isClosed }

    /// *Transactions*, and for a wallet what's left in it and what was paid.
    @ViewBuilder
    private func pageLinks(_ account: Account) -> some View {
        if countsCash(account) {
            NavigationLink("Count Your Cash") { CashCountScreen(id: account.id) }
            NavigationLink("Paid in Cash") { CashPaymentScreen(id: account.id) }
        }
        let count = library.library.lines(for: account.id).count { !$0.isRemoved }
        if count > 0 {
            NavigationLink {
                AccountTransactionsScreen(id: account.id)
            } label: {
                #if os(macOS)
                Text(verbatim: "Search \(Wording.count(count, "Transaction"))")
                #else
                LabeledContent("Transactions", value: count.formatted())
                #endif
            }
        }
    }

    // MARK: Shared

    /// An open account that's held nothing for a while: offered to be
    /// closed on the day it emptied, instead of being called stale.
    private func emptyAccountBanner(_ since: CalendarDate) -> some View {
        StatusBanner(
            .info, "This account has been empty since \(AmountFormat.mediumDate(since, locale: locale)). Close it?",
            message: "Closing keeps its history: it stays in every chart up to that day, and leaves check-ins.",
            personal: .title, actionTitle: library.canEdit ? "Close Account…" : nil,
            action: { action = AccountAction(.close, accountID, date: since) })
    }

    @ViewBuilder
    private func lifecycleButtons(_ data: AccountDetailData) -> some View {
        if data.account.isClosed {
            Button("Reopen Account") { reopen() }
                .disabled(!library.canEdit)
        } else {
            if data.offersUpdateValue {
                Button("Type a Past Value…") { action = AccountAction(.updateValue, accountID) }
                    .disabled(!library.canEdit)
            }
            Button("Close Account…") { action = AccountAction(.close, accountID) }
                .disabled(!library.canEdit)
        }
        Button("Edit Account…") { action = AccountAction(.edit, accountID) }
            .disabled(!library.canEdit)
    }

    /// *Edit Account*, and the eye.
    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                action = AccountAction(.edit, accountID)
            } label: {
                Label("Edit Account", systemImage: "pencil")
            }
            .disabled(!library.canEdit)
            HideAmountsButton()
        }
    }

    // MARK: Actions

    private func reopen() {
        do {
            try library.reopenAccount(accountID)
        } catch {
            show(error)
        }
    }

    /// Whether a deletion waits to be confirmed; dismissing the dialog drops it.
    private var confirmsDeletion: Binding<Bool> {
        Binding(get: { pendingDeletion != nil }, set: { if !$0 { pendingDeletion = nil } })
    }

    private func deletionTitle(of account: Account) -> String {
        switch pendingDeletion {
        case .account, nil: "Delete \(account.name)?"
        case .valuation: "Delete this value?"
        case .trade: "Delete this trade?"
        }
    }

    private func deletionMessage(_ deletion: AccountDeletion, of account: Account) -> String {
        switch deletion {
        case .account:
            "This removes the account and all its values\(account.recordsTrades ? " and trades" : ""), as if it "
                + "never existed. It's for mistakes: to stop tracking an account, close it instead."
        case .valuation(let key):
            AccountValueNotes.deleteMessage(removing: key, in: library.library, locale: locale)
        case .trade(let key):
            TradeEditNotes.removal(of: key, in: library.library, locale: locale)
        }
    }

    private func delete(_ deletion: AccountDeletion) {
        Task {
            do {
                switch deletion {
                case .account:
                    try await library.deleteAccount(accountID)
                    dismiss()
                case .valuation(let key):
                    try library.removeValue(key)
                case .trade(let key):
                    try await library.removeTrade(key)
                }
            } catch {
                show(error)
            }
        }
    }

    /// Does what a trade issue's banner offers.
    private func perform(_ action: TradeIssueAction) {
        switch action {
        case .editAccount: self.action = AccountAction(.edit, accountID)
        }
    }

    /// The notes under the chart: values that can't be worked out, and old
    /// prices, each offering *Fill In Past Prices…*.
    @ViewBuilder
    private func chartNotes(_ data: AccountDetailData) -> some View {
        if let note = missingValueNote(data) {
            OldPriceNoteView(text: note, systemImage: "exclamationmark.triangle") { fillsPastPrices = true }
        }
        if let note = oldPriceNote(data) {
            OldPriceNoteView(text: note) { fillsPastPrices = true }
        }
    }

    /// The note under the chart when some values can't be worked out, or
    /// can't be converted to the base currency for net worth.
    private func missingValueNote(_ data: AccountDetailData) -> String? {
        MissingValueNote.account(chart: data.missing, netWorth: data.missingBaseRates, name: { id in
            library.library.instruments[id]?.name ?? id.rawValue
        }, locale: locale)
    }

    /// The note under the chart when its values use old prices.
    private func oldPriceNote(_ data: AccountDetailData) -> String? {
        data.oldPrices.map { summary in
            OldPriceNote.text(summary) { library.library.instruments[$0]?.name ?? $0.rawValue }
        }
    }

    /// Whether the alert shows ``error``; dismissing it clears it.
    private var showsError: Binding<Bool> {
        Binding(get: { error != nil }, set: { if !$0 { error = nil } })
    }

    private func show(_ error: any Error) {
        self.error = LibraryStore.describe(error)
    }
}

extension AccountDetailSection {
    /// Its name in the segmented control of a trades account's page.
    var title: String {
        switch self {
        case .tradeIssues: "Issues"
        case .holdings: "Holdings"
        case .trades: "Trades"
        case .income: "Income"
        case .statements: "Broker checks"
        case .values: "Values"
        }
    }
}

/// A deletion on an account's page, waiting for the user to confirm it.
private enum AccountDeletion: Hashable {
    case account
    case valuation(ValuationKey)
    case trade(TradeKey)

    var buttonTitle: String {
        switch self {
        case .account: "Delete Account and Its History"
        case .valuation: "Delete Value"
        case .trade: "Delete Trade"
        }
    }
}

// MARK: - Header

/// What the latest value saved, as tiles under the chart on iPhone and iPad
/// (UI.md, "Account"): "💰 Saved", with the money in, out and moved when the
/// value records them, and for a savings account "🌱 Interest", each with
/// the value's month. Without interest to show, *Saved* takes the row.
private struct AccountMonthTiles: View {
    let data: AccountDetailData

    @Environment(\.locale) private var locale

    /// Whether the latest value knows what it saved.
    static func shows(_ data: AccountDetailData) -> Bool {
        data.valuations.first?.saved != nil
    }

    var body: some View {
        if let latest = data.valuations.first, let saved = latest.saved {
            let interest = data.valuationsShowInterest ? latest.valuation.interest : nil
            let month = AmountFormat.monthName(latest.valuation.date, locale: locale)
            EqualColumns(spacing: Metrics.m, equalHeights: true) {
                HalfTile(tint: .mint, title: "Saved", emoji: "💰", figureAtTop: true) {
                    AmountText(saved, currency: data.currency, signed: true, tabular: false)
                } caption: {
                    if let words = AccountSavedWords.inOutAndMoved(latest, in: month, currency: data.currency,
                                                                   locale: locale) {
                        AmountSentenceText(words)
                            .lineLimit(nil)
                    } else {
                        Text(verbatim: "in \(month)")
                            .privacySensitiveInFeedback()
                    }
                }
                if let interest {
                    HalfTile(tint: .butter, title: "Interest", emoji: "🌱", figureAtTop: true) {
                        AmountText(interest, currency: data.currency, signed: true, tabular: false)
                    } caption: {
                        Text(verbatim: "in \(month)")
                            .privacySensitiveInFeedback()
                    }
                }
            }
        }
    }
}

/// The words under what a value saved.
enum AccountSavedWords {
    /// "in September: 3.400 € in, 2.555 € out, 1.150 € moved out", and
    /// "2.000 € one-off" when there was one, which add up to what was saved,
    /// interest aside; `nil` when the value records no money in and out.
    static func inOutAndMoved(_ row: AccountValuationRow, in month: String, currency: CurrencyCode,
                              locale: Locale) -> AmountSentence? {
        guard row.recordsMoneyInOut, let moneyIn = row.valuation.moneyIn,
              let moneyOut = row.valuation.moneyOut else { return nil }
        let amounts = [moneyIn, moneyOut].map { AmountFormat.amount($0, currency: currency, locale: locale) }
        var words: AmountSentence = "in \(month): \(amount: amounts[0]) in, \(amount: amounts[1]) out"
        if let oneOff = row.valuation.oneOff, DeltaFormat.direction(of: oneOff, precision: .whole) != 0 {
            words += ", \(amount: AmountFormat.amount(oneOff, currency: currency, locale: locale)) one-off"
        }
        if let moved = row.moved, DeltaFormat.direction(of: moved, precision: .whole) != 0 {
            let amount = AmountFormat.amount(abs(moved), currency: currency, locale: locale)
            words += ", \(amount: amount) moved \(moved > 0 ? "in" : "out")"
        }
        return words
    }
}

/// The value and its change since the previous value, split into
/// markets, saved and other, then when the last value was and whether
/// it's stale. The group and institution are in the line above it.
private struct AccountDetailHeader: View {
    let data: AccountDetailData
    /// Whether a tile under the chart says what was saved.
    var savedHasTile = false
    @Environment(\.locale) private var locale

    private struct Part: Identifiable {
        var name: String
        var amount: Decimal
        var id: String { name }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            AmountText(data.amount, currency: data.currency, precision: .cents, tabular: false,
                       animatesChanges: true)
                .font(.figure)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            baseValueLine
            if !data.amountIsComplete {
                Text("A price or exchange rate is missing, so part of the value is left out.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let change = data.change, let from = data.changeFrom {
                HStack(spacing: Metrics.xs) {
                    DeltaText(change.change, currency: data.currency, precision: .cents)
                    Text("since \(AmountFormat.shortDate(from, relativeTo: .today(), locale: locale))")
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
                .font(.app(.subheadline))
                let parts = self.parts(of: change)
                // One part alone repeats the change, unless it says it was saved (or other)
                // and no tile does.
                if parts.count > 1
                    || parts.first.map({ $0.name != "Markets" && !($0.name == "Saved" && savedHasTile) }) == true {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: Metrics.m) { partViews(parts) }
                        VStack(alignment: .leading, spacing: 2) { partViews(parts) }
                    }
                    .font(.app(.footnote))
                }
            }
            HStack(spacing: Metrics.s) {
                Text(statusLine)
                    .font(.app(.caption))
                    .foregroundStyle(Palette.mutedInk)
                    .lineLimit(1)
                    .privacySensitiveInFeedback()
                if data.stale != nil {
                    AccountStaleBadge()
                        .fixedSize()
                }
            }
        }
        .padding(.vertical, Metrics.xs)
    }

    /// For an account in another currency, its value in the base currency
    /// at the date's rate, or that the rate is missing.
    @ViewBuilder
    private var baseValueLine: some View {
        switch data.baseValue {
        case .known(let value):
            AmountText(value, precision: .cents)
                .font(.app(.subheadline))
                .foregroundStyle(Palette.secondaryInk)
        case .rateMissing:
            Text("Value in \(data.baseCurrency.rawValue): rate missing")
                .font(.app(.subheadline))
                .foregroundStyle(Palette.secondaryInk)
        case nil:
            EmptyView()
        }
    }

    /// The parts that don't show as zero.
    private func parts(of change: ValueChange) -> [Part] {
        [Part(name: "Markets", amount: change.market), Part(name: "Saved", amount: change.saved),
         Part(name: "Other", amount: change.other), Part(name: "Lost value", amount: change.lost)]
            .filter { DeltaFormat.direction(of: $0.amount, precision: .whole) != 0 }
    }

    private func partViews(_ parts: [Part]) -> some View {
        ForEach(parts) { part in
            HStack(spacing: 4) {
                Text(part.name)
                    .foregroundStyle(Palette.secondaryInk)
                DeltaText(part.amount, currency: data.currency, showsArrow: false)
            }
        }
    }

    private var statusLine: String {
        if let closed = data.account.closed {
            return "Closed on \(AmountFormat.mediumDate(closed, locale: locale))"
        }
        guard let latest = data.latest else { return "No value yet" }
        return "Last value on \(AmountFormat.mediumDate(latest.date, locale: locale))"
    }
}

// MARK: - Positions

/// A position's unrealised gain: "▼ −2.871 € −27,3 %", the amount and its
/// fraction of the cost kept together.
struct AccountPositionGain: View {
    let gain: Decimal
    let fraction: Double?
    let currency: CurrencyCode

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
            DeltaText(gain, currency: currency)
            if let fraction {
                DeltaText(percent: fraction, showsArrow: false)
            }
        }
        .fixedSize()
    }
}

// MARK: - Valuations

/// A valuation's value in the account's currency, else (a price or rate
/// missing) what could be valued, in the base currency.
private struct AccountValuationValue: View {
    let row: AccountValuationRow
    let currency: CurrencyCode

    var body: some View {
        if let amount = row.amount {
            AmountText(amount, currency: currency, precision: .cents)
        } else {
            AmountText(row.value, precision: .cents)
        }
    }
}

/// "also 18.775,12 € on your MacBook", beside a value two devices typed.
private struct SyncOtherValue: View {
    let conflict: ValueConflict

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        AmountSentenceText(SyncQuestionText(library: library.library, locale: locale).others(conflict))
            .font(.app(.caption))
            .foregroundStyle(Palette.warning)
    }
}

/// One valuation in the iPhone list: date and note, value, and what was saved,
/// or for a cash or savings value that records them, money in and out,
/// interest and what moved between your own accounts.
private struct AccountValuationListRow: View {
    let row: AccountValuationRow
    let currency: CurrencyCode
    /// Another value a device typed for the same day.
    var conflict: ValueConflict?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(AmountFormat.mediumDate(row.valuation.date))
                    .foregroundStyle(Palette.ink)
                    .privacySensitiveInFeedback()
                if let note = row.valuation.note {
                    Text(note)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.secondaryInk)
                        .lineLimit(2)
                        .privacySensitiveInFeedback()
                }
                if let conflict { SyncOtherValue(conflict: conflict) }
            }
            Spacer(minLength: Metrics.s)
            VStack(alignment: .trailing, spacing: 2) {
                AccountValuationValue(row: row, currency: currency)
                    .foregroundStyle(Palette.ink)
                if conflict != nil {
                    Text("Choose")
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.accent)
                } else if row.recordsMoneyInOut {
                    moneyInOut
                } else {
                    savedText
                }
            }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// "in 3.400,00 € out 2.554,65 €", the interest, and "moved −1.150,00 €".
    @ViewBuilder
    private var moneyInOut: some View {
        HStack(spacing: 4) {
            Text("in")
                .foregroundStyle(Palette.secondaryInk)
            AmountText(row.valuation.moneyIn ?? 0, currency: currency, precision: .cents)
            Text("out")
                .foregroundStyle(Palette.secondaryInk)
            AmountText(row.valuation.moneyOut ?? 0, currency: currency, precision: .cents)
        }
        .font(.app(.caption))
        if let interest = row.valuation.interest, interest != 0 {
            HStack(spacing: 4) {
                Text("interest")
                    .foregroundStyle(Palette.secondaryInk)
                DeltaText(interest, currency: currency, precision: .automatic, showsArrow: false)
            }
            .font(.app(.caption))
        }
        if let moved = row.moved {
            HStack(spacing: 4) {
                Text("moved")
                    .foregroundStyle(Palette.secondaryInk)
                DeltaText(moved, currency: currency, precision: .automatic, showsArrow: false)
            }
            .font(.app(.caption))
        }
    }

    @ViewBuilder
    private var savedText: some View {
        if let saved = row.saved {
            if saved != 0 {
                HStack(spacing: 4) {
                    Text("saved")
                        .foregroundStyle(Palette.secondaryInk)
                    DeltaText(saved, currency: currency, precision: .automatic, showsArrow: false)
                }
                .font(.app(.caption))
            }
        } else {
            Text("saved unknown")
                .font(.app(.caption))
                .foregroundStyle(Palette.mutedInk)
        }
    }
}

// MARK: - Statements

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

#if os(macOS)
/// The valuations as a table on the Mac: date, value, saved and note,
/// and for a cash or savings account (`showsMoneyInOut`) money in, money
/// out, the interest (a savings account's, `showsInterest`) and what moved
/// between your own accounts. As tall as its lines, so the page scrolls
/// them (`PageTable`). Double-click (or the context menu) edits a typed
/// value (`editable`); the context menu deletes any.
private struct AccountValuationsTable: View {
    let rows: [AccountValuationRow]
    let currency: CurrencyCode
    let showsMoneyInOut: Bool
    let showsInterest: Bool
    /// The values *Edit Value* can change: typed ones.
    let editable: Set<ValuationKey>
    /// Another value a device typed for the same day.
    let conflict: (ValuationKey) -> ValueConflict?
    /// Asks which one is right.
    let choose: (ValuationKey) -> Void
    let edit: (ValuationKey) -> Void
    let delete: (ValuationKey) -> Void

    private enum Columns {
        static let date = PageTableColumn(min: 100, max: 120)
        static let value = PageTableColumn(min: 100, max: 160, alignment: .trailing)
        static let saved = PageTableColumn(min: 90, max: 140, alignment: .trailing)
        static let amount = PageTableColumn(min: 80, max: 130, alignment: .trailing)
        static let note = PageTableColumn(min: 0, max: .infinity)
    }

    var body: some View {
        PageTable(rows, open: { key in if editable.contains(key) { edit(key) } }) {
            Text("Date").pageTableColumn(Columns.date)
            Text("Value").pageTableColumn(Columns.value)
            Text("Saved").pageTableColumn(Columns.saved)
            if showsMoneyInOut {
                Text("In").pageTableColumn(Columns.amount)
                Text("Out").pageTableColumn(Columns.amount)
                if showsInterest {
                    Text("Interest").pageTableColumn(Columns.amount)
                }
                Text("Moved").pageTableColumn(Columns.amount)
            }
            Text("Note").pageTableColumn(Columns.note)
        } row: { row in
            Text(AmountFormat.mediumDate(row.valuation.date))
                .monospacedDigit()
                .privacySensitiveInFeedback()
                .pageTableColumn(Columns.date)
            AccountValuationValue(row: row, currency: currency)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .pageTableColumn(Columns.value)
            AccountValuationSavedCell(row: row, currency: currency)
                .pageTableColumn(Columns.saved)
            if showsMoneyInOut {
                AccountValuationAmountCell(amount: row.valuation.moneyIn, currency: currency)
                    .pageTableColumn(Columns.amount)
                AccountValuationAmountCell(amount: row.valuation.moneyOut, currency: currency)
                    .pageTableColumn(Columns.amount)
                if showsInterest {
                    AccountValuationAmountCell(amount: row.valuation.interest, currency: currency, signed: true)
                        .pageTableColumn(Columns.amount)
                }
                AccountValuationAmountCell(amount: row.moved, currency: currency, signed: true)
                    .pageTableColumn(Columns.amount)
            }
            Group {
                if let conflict = conflict(row.id) {
                    HStack(spacing: Metrics.s) {
                        SyncOtherValue(conflict: conflict)
                        Button("Choose…") { choose(row.id) }
                            .buttonStyle(.link)
                    }
                } else {
                    Text(row.valuation.note ?? "")
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
            }
            .pageTableColumn(Columns.note)
        } menu: { row in
            if editable.contains(row.id) {
                Button("Edit Value…") { edit(row.id) }
            }
            Button("Delete Value…", role: .destructive) { delete(row.id) }
        }
    }
}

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

/// An amount in the Mac's table of values, empty when it isn't recorded:
/// money in or out, or with a sign, the interest or what moved.
private struct AccountValuationAmountCell: View {
    let amount: Decimal?
    let currency: CurrencyCode
    var signed = false

    var body: some View {
        Group {
            if let amount {
                if signed {
                    DeltaText(amount, currency: currency, precision: .automatic, showsArrow: false)
                } else {
                    AmountText(amount, currency: currency, precision: .cents)
                }
            } else {
                Text("")
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

private struct AccountValuationSavedCell: View {
    let row: AccountValuationRow
    let currency: CurrencyCode

    var body: some View {
        Group {
            if let saved = row.saved {
                DeltaText(saved, currency: currency, precision: .automatic, showsArrow: false)
            } else {
                Text("Unknown")
                    .foregroundStyle(Palette.mutedInk)
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
    }
}
#endif

// MARK: - Details

/// A label and a value in a details list.
private struct AccountInfoRow<Value: View>: View {
    let title: String
    private let value: Value

    init(title: String, @ViewBuilder value: () -> Value) {
        self.title = title
        self.value = value()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
            Text(title)
                .foregroundStyle(Palette.secondaryInk)
            Spacer(minLength: Metrics.m)
            value
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

extension AccountInfoRow where Value == Text {
    init(title: String, text: String) {
        self.init(title: title) { Text(text) }
    }
}

/// What came in and went out of a cash or savings account over the last
/// twelve months (PROGRESS.md, "Money in and out").
private struct AccountMoneyInOutRows: View {
    let account: Account
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let summary = library.valuator.moneyInOut(overYearEndingOn: .today(), accounts: [account.id])
        if !summary.isEmpty {
            AccountInfoRow(title: "In, last 12 months") {
                AmountText(summary.moneyIn)
            }
            AccountInfoRow(title: "Out, last 12 months") {
                AmountText(summary.moneyOut)
            }
            let months = summary.months.count
            Text(verbatim: "\(Wording.count(months, "month")) recorded, in "
                + "\(summary.currency.rawValue).")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
        }
        if !summary.isComplete {
            Text(verbatim: "Values without an exchange rate to \(summary.currency.rawValue) are left out.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
        }
    }
}

/// Kind, institution, country, currency, when plans can draw on it, its tax on
/// withdrawals, what it counts in, dates, where the money went, tags and notes.
private struct AccountInfoRows: View {
    let account: Account
    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        Group {
            AccountInfoRow(title: "Kind", text: account.kind.displayName)
            if let institution = account.institution {
                AccountInfoRow(title: "Institution") {
                    Text(institution)
                        .privacySensitiveInFeedback()
                }
            }
            if let country = account.country {
                AccountInfoRow(title: "Country", text: CountryChoices.name(of: country, locale: locale))
            }
            AccountInfoRow(title: "Currency", text: CurrencyChoices.name(of: account.currency, locale: locale))
            AccountInfoRow(title: "Plans can draw on it") {
                Text(availability)
                    .privacySensitiveInFeedback()
            }
            if account.includedInPlan, !account.kind.isLiability, let rate = account.withdrawalTaxRate {
                AccountInfoRow(title: "Tax on withdrawals") {
                    Text(AmountFormat.percent(rate, locale: locale))
                        .privacySensitiveInFeedback()
                }
            }
            AccountInfoRow(title: "Recorded as", text: recordedAs)
            if let mix = assetMix {
                AccountInfoRow(title: "Asset mix") {
                    Text(mix)
                        .privacySensitiveInFeedback()
                }
            }
        }
        Group {
            AccountInfoRow(title: "In net worth", text: account.includedInNetWorth ? "Yes" : "No")
            AccountInfoRow(title: "In plans", text: account.includedInPlan ? "Yes" : "No")
            if account.isOnBudget || (AccountForm.takesBudget(account.kind) && !account.recordsTrades) {
                AccountInfoRow(title: "In the budget", text: account.isOnBudget ? "Yes" : "No")
            }
            if account.kind.recordsMoneyInOut {
                AccountMoneyInOutRows(account: account)
            }
            AccountInfoRow(title: "Opened") {
                Text(AmountFormat.mediumDate(account.opened, locale: locale))
                    .privacySensitiveInFeedback()
            }
            if let closed = account.closed {
                AccountInfoRow(title: "Closed") {
                    Text(AmountFormat.mediumDate(closed, locale: locale))
                        .privacySensitiveInFeedback()
                }
            }
            if let successor = account.successor {
                AccountInfoRow(title: "Money went to") {
                    Text(library.account(successor)?.name ?? successor.rawValue)
                        .privacySensitiveInFeedback()
                }
            }
            if !predecessors.isEmpty {
                AccountInfoRow(title: "Took over from") {
                    Text(predecessors.joined(separator: ", "))
                        .privacySensitiveInFeedback()
                }
            }
            if !account.tags.isEmpty {
                AccountInfoRow(title: "Tags") {
                    Text(account.tags.joined(separator: ", "))
                        .privacySensitiveInFeedback()
                }
            }
            if let notes = account.notes {
                AccountInfoRow(title: "Notes") {
                    Text(notes)
                        .privacySensitiveInFeedback()
                }
            }
        }
    }

    /// "From 67", "At any age".
    private var availability: String {
        account.availableFromAge.map { "From \($0)" } ?? "At any age"
    }

    /// "Trade history", "A balance".
    private var recordedAs: String {
        switch account.valuationMode {
        case .trades: "Trade history"
        case .balance: "A balance"
        default: account.valuationMode.rawValue
        }
    }

    /// Closed accounts whose money went to this one.
    private var predecessors: [String] {
        library.library.accounts.values.filter { $0.successor == account.id }.map(\.name).sorted()
    }

    /// "60% equity, 40% bonds" for a balance account; "(default)" when it
    /// comes from the kind.
    private var assetMix: String? {
        guard !account.kind.isLiability, let mix = account.effectiveAssetClasses, mix.total > 0
        else { return nil }
        let parts = BreakdownKey.assetClassOrder.filter { mix[$0] != 0 }.map { assetClass in
            "\(AmountFormat.percent(mix[assetClass], digits: 0, locale: locale)) "
                + BreakdownKey.assetClass(assetClass).description.lowercased()
        }
        return parts.joined(separator: ", ") + (account.assetClasses == nil ? " (default)" : "")
    }
}

#Preview("Brokerage with trades") {
    NavigationStack {
        AccountDetailScreen(accountID: "directa")
            .appDestinations()
    }
    .previewEnvironment()
}

#Preview("Trades with a mismatch") {
    NavigationStack {
        AccountDetailScreen(accountID: "directa")
            .appDestinations()
    }
    .previewEnvironment(PreviewLibrary.withStatementMismatch)
}

#Preview("Gold coins (paid from outside)") {
    NavigationStack {
        AccountDetailScreen(accountID: "gold-coins")
            .appDestinations()
    }
    .previewEnvironment()
}

#Preview("Dollar account without past rates") {
    // Dollars from 2018, emptied in 2022, no USD rate before October 2025.
    NavigationStack {
        AccountDetailScreen(accountID: PreviewLibrary.foreignAccount)
            .appDestinations()
    }
    .previewEnvironment(PreviewLibrary.withForeignAccount)
}

#Preview("Current account with money in and out") {
    NavigationStack {
        AccountDetailScreen(accountID: "conto-fineco")
            .appDestinations()
    }
    .previewEnvironment()
}

#Preview("Savings with interest") {
    NavigationStack {
        AccountDetailScreen(accountID: "conto-deposito")
            .appDestinations()
    }
    .previewEnvironment()
}

#Preview("Pension fund") {
    NavigationStack {
        AccountDetailScreen(accountID: "fondo-pensione")
            .appDestinations()
    }
    .previewEnvironment()
}

#Preview("Home with typed values") {
    NavigationStack {
        AccountDetailScreen(accountID: "casa")
            .appDestinations()
    }
    .previewEnvironment()
}

#Preview("Closed") {
    NavigationStack {
        AccountDetailScreen(accountID: "old-bank")
            .appDestinations()
    }
    .previewEnvironment()
}
