import DeviceSync
import Model
import SwiftUI
import Tracker

/// One account (UI.md, "Account detail"): what it's worth and its chart,
/// what was put in this year and what it grew by, then what the account is
/// about: what it holds and its trades, what came in and went out, or its
/// values; and its details, closed until they're opened. On a wide page the
/// year and the details have a column of their own.
///
/// The rest is behind ⋯: editing, closing and deleting it, a trade, a past
/// value, and adding its file. Everything there is of its trades, values and
/// transactions has a page of its own (``AccountTradesScreen``,
/// ``AccountValuesScreen``, ``AccountTransactionsScreen``).
///
/// Pushing an `AccountID` onto any navigation stack shows it.
struct AccountDetailScreen: View {
    let accountID: AccountID

    @Environment(LibraryStore.self) private var library
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale

    @State private var edits = AccountEdits()
    @State private var addsTrade = false
    @State private var width: CGFloat = 0

    var body: some View {
        if let account = library.account(accountID) {
            let data = AccountDetailData(account: account, library: library.library, valuator: library.valuator,
                                         today: .today(), stalenessThreshold: preferences.stalenessThreshold)
            page(data)
                .personalNavigationTitle(account.name, hidden: "Account")
                #if os(macOS)
                .personalNavigationSubtitle(data.subtitle)
                #endif
                .toolbar {
                    ToolbarItemGroup(placement: .primaryAction) {
                        AccountMenu(data: data, edits: $edits, addsTrade: $addsTrade)
                        HideAmountsButton()
                    }
                }
                .sheet(isPresented: $addsTrade) { AddTradeSheet(account: accountID) }
                .accountEdits($edits, of: account)
        } else {
            ContentUnavailableView("This account no longer exists", systemImage: "questionmark.folder")
        }
    }

    // MARK: The page

    /// Whether the year and the details have a column of their own.
    private var isBeside: Bool { layout.isWide && width - 2 * layout.gutter >= 820 }

    private func page(_ data: AccountDetailData) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                #if os(iOS)
                Text(verbatim: data.subtitle)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
                #endif
                if isBeside {
                    HStack(alignment: .top, spacing: Metrics.m) {
                        VStack(alignment: .leading, spacing: Metrics.m) {
                            worth(data)
                            inAndOut(data)
                            contents(data)
                        }
                        // Its own height: offered the page's, its cards would be squeezed or stretched.
                        .fixedSize(horizontal: false, vertical: true)
                        VStack(alignment: .leading, spacing: Metrics.m) {
                            thisYear(data)
                            income(data)
                            AccountAboutCard(data: data, startsOpen: true)
                        }
                        .frame(width: 330)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    worth(data)
                    thisYear(data)
                    inAndOut(data)
                    contents(data)
                    income(data)
                    AccountAboutCard(data: data, startsOpen: false)
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, layout.isWide ? layout.gutter : Metrics.s)
            .frame(maxWidth: isBeside ? Metrics.wideReadableWidth : Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            // Outside the page's own limit, which the column lifts.
            .measuringPageWidth($width)
        }
        .background(Palette.page)
    }

    /// What it's worth, and what needs an answer.
    @ViewBuilder
    private func worth(_ data: AccountDetailData) -> some View {
        AccountValueCard(data: data, edits: $edits)
        SyncChoiceBanner(account: accountID)
        if let since = data.emptySince { emptyAccountBanner(since) }
        if !data.tradeIssues.isEmpty {
            TradeIssueBanners(notes: data.tradeIssues) { action in
                switch action {
                case .editAccount: edits.action = AccountAction(.edit, accountID)
                }
            }
        }
    }

    /// What came in and went out of a current account.
    @ViewBuilder
    private func inAndOut(_ data: AccountDetailData) -> some View {
        if data.showsInAndOut { AccountInAndOutCard(months: data.moneyMonths, currency: data.currency) }
    }

    /// The tiles of the year, or a wallet's two ways to say what was spent.
    @ViewBuilder
    private func thisYear(_ data: AccountDetailData) -> some View {
        if AccountYearTiles.shows(data) { AccountYearTiles(data: data, isColumn: isBeside) }
        if data.account.kind == .wallet, !data.account.isClosed {
            CardRows {
                NavigationLink(value: AccountsPage.count(accountID)) {
                    EmojiRow("Count your cash", emoji: "👛", tint: CategoryTint(.yellow),
                             detail: "What’s gone since the last count was spent")
                }
                .buttonStyle(.plain)
                NavigationLink(value: AccountsPage.pay(accountID)) {
                    EmojiRow("Paid in cash", emoji: "💶", tint: CategoryTint(.green),
                             detail: "Say what something was for")
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// What it's made of: its positions and trades, or its values, and the bank's lines.
    @ViewBuilder
    private func contents(_ data: AccountDetailData) -> some View {
        if let holdings = data.tradeHoldings {
            if !holdings.rows.isEmpty || !data.account.isClosed {
                AccountHoldingsCard(data: data, holdings: holdings)
            }
            AccountLatestTradesCard(account: data.account,
                                    trades: TradeList(account: accountID, library: library.library,
                                                      valuator: library.valuator, locale: locale),
                                    edits: $edits)
        }
        AccountLatestLinesCard(account: data.account)
        if data.listsValues { AccountLatestValuesCard(data: data, edits: $edits) }
    }

    @ViewBuilder
    private func income(_ data: AccountDetailData) -> some View {
        if AccountIncomeCard.shows(data) { AccountIncomeCard(data: data) }
    }

    /// An open account that's held nothing for a while: offered to be
    /// closed on the day it emptied, instead of being called stale.
    private func emptyAccountBanner(_ since: CalendarDate) -> some View {
        StatusBanner(
            .info, "This account has been empty since \(AmountFormat.mediumDate(since, locale: locale)). Close it?",
            message: "Closing keeps its history: it stays in every chart up to that day, and leaves check-ins.",
            personal: .title, actionTitle: library.canEdit ? "Close Account…" : nil,
            action: { edits.action = AccountAction(.close, accountID, date: since) })
    }
}

// MARK: - Its menu

/// ⋯ on an account's page: what's done to it now and then.
private struct AccountMenu: View {
    let data: AccountDetailData
    @Binding var edits: AccountEdits
    @Binding var addsTrade: Bool

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        let id = data.account.id
        Menu {
            Section {
                Button("Edit Account…", systemImage: "pencil") { edits.action = AccountAction(.edit, id) }
                if !data.account.isClosed {
                    if data.recordsTrades {
                        Button("Add Trade…", systemImage: "plus") { addsTrade = true }
                    }
                    if data.offersUpdateValue {
                        Button("Type a Past Value…", systemImage: "calendar") {
                            edits.action = AccountAction(.updateValue, id)
                        }
                    }
                    Button("Add Files…", systemImage: AppSymbol.importData) { navigation.startImport() }
                }
            }
            Section {
                if data.account.isClosed {
                    Button("Reopen Account", systemImage: "arrow.uturn.backward", action: reopen)
                } else {
                    Button("Close Account…", systemImage: AppSymbol.closed) { edits.action = AccountAction(.close, id) }
                }
                Button("Delete Account…", systemImage: "trash", role: .destructive) { edits.deletion = .account }
            }
        } label: {
            Label("More", systemImage: "ellipsis")
        }
        .disabled(!library.canEdit)
    }

    private func reopen() {
        do {
            try library.reopenAccount(data.account.id)
        } catch {
            edits.error = LibraryStore.describe(error)
        }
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
