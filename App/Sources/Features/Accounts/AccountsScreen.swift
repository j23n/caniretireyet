import Model
import SwiftUI
import Tracker

/// What you have (UI.md, "Accounts"): net worth over time, then every
/// account by group, and beside them on a wide page, else under them, what's
/// to do, what you hold over all of them, the latest transactions, and the
/// way to *Add files*, *Month by month* and *Prices* (``AccountsSide``).
///
/// - Header: one card with net worth today, its changes, its chart, what
///   you own and whether all of it counts in the plan (``AccountsHeader``).
/// - Groups: Cash, Investments, Crypto & gold, Pension, Property, Debts.
///   Each is a card of its own, its name and subtotal at the top, then
///   every one of its accounts.
/// - Rows: the name and the institution, a clock when the latest value is
///   too old (not for an account that holds nothing: ``AccountStaleness``),
///   and the value on the right, on one line. The context menu has *Edit
///   Account…* and *Close Account…*. Closed accounts sit under *Closed* at
///   the bottom.
/// - Search by name, institution, kind, tags or notes.
/// - With a `group` (a group's row in the sidebar), only that group's
///   accounts, open and closed.
struct AccountsScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.pageLayout) private var layout
    @State private var width: CGFloat = 0
    @State private var query = ""
    @State private var action: AccountAction?
    @State private var errorMessage = ""
    @State private var showsError = false
    /// The one group shown; `nil` for every account.
    private let group: AccountGroup?

    init(group: AccountGroup? = nil) {
        self.group = group
    }

    var body: some View {
        let list = AccountList(library: library.library, valuator: library.valuator, query: query, group: group,
                               today: .today(), stalenessThreshold: preferences.stalenessThreshold,
                               includesSparklines: false)
        page(list, isWhole: group == nil && query.isEmpty && !library.hasNoAccounts)
            .searchable(text: $query, prompt: "Search accounts")
            .overlay {
                emptyState(list)
            }
            .navigationTitle(group?.description ?? "Accounts")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        navigation.startImport()
                    } label: {
                        Label("Add Files…", systemImage: AppSymbol.importData)
                    }
                    .disabled(!library.canEdit)
                    .help("Import statements, broker exports or a spreadsheet")
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        navigation.newAccount()
                    } label: {
                        Label("New Account", systemImage: "plus")
                    }
                    .disabled(!library.canEdit)
                }
                ToolbarItem(placement: .primaryAction) {
                    HideAmountsButton()
                }
            }
            .sheet(item: $action) { action in
                AccountActionSheet(action: action)
            }
            .alert("Couldn't change the account", isPresented: $showsError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage)
            }
    }

    // MARK: The page

    /// Whether what's to do has a column of its own.
    private var isBeside: Bool { layout.isWide && width - 2 * layout.gutter >= 820 }

    /// `isWhole` for every account, with net worth and what's to do; a group
    /// and a search are their accounts alone.
    private func page(_ list: AccountList, isWhole: Bool) -> some View {
        ScrollView {
            Group {
                if isWhole, isBeside {
                    HStack(alignment: .top, spacing: Metrics.m) {
                        accounts(list, showsHeader: list.openCount > 0)
                        VStack(alignment: .leading, spacing: Metrics.m) { AccountsSide(isColumn: true) }
                            .frame(width: 330)
                    }
                } else {
                    VStack(alignment: .leading, spacing: Metrics.m) {
                        accounts(list, showsHeader: isWhole && list.openCount > 0)
                        if isWhole { AccountsSide(isColumn: false) }
                    }
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, layout.isWide ? layout.gutter : Metrics.s)
            .frame(maxWidth: isWhole && isBeside ? Metrics.wideReadableWidth : Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            // Outside the page's own limit, which the column lifts.
            .measuringPageWidth($width)
        }
        .background(Palette.page)
    }

    private func accounts(_ list: AccountList, showsHeader: Bool) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            if showsHeader {
                AccountsHeader()
                    .padding(.horizontal, Metrics.l)
                    .padding(.vertical, Metrics.m)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .cardSurface()
            }
            ForEach(list.sections) { section in
                card(title: section.group.description, subtotal: section.subtotal, items: section.items)
            }
            if !list.closed.isEmpty {
                card(title: "Closed", count: list.closed.count, items: list.closed)
            }
        }
    }

    /// A group's name and subtotal (or *Closed* and its count), then its
    /// rows with a hairline between them.
    private func card(title: String, subtotal: Decimal? = nil, count: Int? = nil,
                      items: [AccountListItem]) -> some View {
        AccountsCard {
            AccountCardHeader(title: title, subtotal: subtotal, count: count)
                .padding(.top, Metrics.m)
                .padding(.bottom, Metrics.xs)
        } rows: {
            ForEach(items) { item in
                row(item)
            }
        }
    }

    // MARK: Rows

    /// A closed account's menu reopens it; an open one's edits or closes it.
    private func row(_ item: AccountListItem) -> some View {
        let id = item.account.id
        return NavigationLink(value: id) {
            AccountListRow(item: item)
                .padding(.vertical, Metrics.s)
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            if AccountList.listsAsClosed(item.account, today: .today()) {
                Button {
                    reopen(id)
                } label: {
                    Label("Reopen Account", systemImage: "arrow.uturn.backward")
                }
            } else {
                Button {
                    action = AccountAction(.edit, id)
                } label: {
                    Label("Edit Account…", systemImage: "pencil")
                }
                Button {
                    action = AccountAction(.close, id)
                } label: {
                    Label("Close Account…", systemImage: AppSymbol.closed)
                }
            }
        }
    }

    @ViewBuilder
    private func emptyState(_ list: AccountList) -> some View {
        if library.hasNoAccounts {
            ContentUnavailableView {
                Label("No accounts yet", systemImage: AppSymbol.accounts)
            } description: {
                Text("Import your bank statements or broker exports, or add your first account by hand.")
            } actions: {
                Button("Import Files…") { navigation.startImport() }
                    .buttonStyle(.borderedProminent)
                Button("Add an Account") { navigation.newAccount() }
            }
        } else if list.isEmpty && !query.isEmpty {
            ContentUnavailableView.search(text: query)
                .privacySensitiveInFeedback()
        }
    }

    private func reopen(_ id: AccountID) {
        do {
            try library.reopenAccount(id)
        } catch {
            errorMessage = LibraryStore.describe(error)
            showsError = true
        }
    }
}

// MARK: - Rows

/// A card of rows: an optional header, then the rows with a
/// hairline between them.
private struct AccountsCard<Header: View, Rows: View>: View {
    @ViewBuilder var header: Header
    @ViewBuilder var rows: Rows

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Group(subviews: rows) { subviews in
                ForEach(subviews) { row in
                    if row.id != subviews.first?.id {
                        Divider()
                    }
                    row
                }
            }
        }
        .padding(.horizontal, Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }
}

/// The top of a group's card: its name and its subtotal, or *Closed* and its count.
private struct AccountCardHeader: View {
    let title: String
    var subtotal: Decimal?
    var count: Int?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
            Text(title)
                .lineLimit(1)
            Spacer(minLength: Metrics.s)
            if let subtotal {
                AmountText(subtotal)
                    .lineLimit(1)
                    .fixedSize()
            } else if let count {
                Text(count, format: .number)
                    .monospacedDigit()
                    .lineLimit(1)
                    .fixedSize()
            }
        }
        .font(.app(.footnote).weight(.semibold))
        .foregroundStyle(Palette.secondaryInk)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// One account in a list: its name and under it its institution (or
/// closing date), a clock when the latest value is stale, and its value on
/// the right, which never wraps; a long name does.
struct AccountListRow: View {
    let item: AccountListItem

    var body: some View {
        HStack(spacing: Metrics.s) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    Text(item.account.name)
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback()
                    if item.stale != nil {
                        AccountStaleClock()
                    }
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback()
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: Metrics.s)
            AmountText(item.value)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .fixedSize()
                .layoutPriority(2)
            RowChevron()
        }
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String? {
        if let closed = item.account.closed, item.date == closed {
            return "Closed \(AmountFormat.mediumDate(closed))"
        }
        return item.account.institution
    }
}

/// The small clock after a name whose latest value is older than the
/// staleness threshold.
struct AccountStaleClock: View {
    var body: some View {
        Image(systemName: "clock")
            .font(.app(.footnote))
            .foregroundStyle(Palette.warning)
            .help("Stale: the latest value is too old")
            .accessibilityLabel("Stale")
    }
}

/// "Stale": the latest value is older than the staleness threshold.
struct AccountStaleBadge: View {
    var body: some View {
        HStack(spacing: 2) {
            Image(systemName: "clock")
                .accessibilityHidden(true)
            Text("Stale")
        }
        .font(.app(.caption2).weight(.semibold))
        .foregroundStyle(Palette.warning)
        .padding(.horizontal, 6)
        .padding(.vertical, 1)
        .background(Palette.warning.opacity(0.14), in: Capsule())
        .accessibilityLabel("Stale")
    }
}

// MARK: - Sheets

/// What a row's swipe action or context menu asked for.
struct AccountAction: Identifiable, Hashable {
    enum Kind: Hashable {
        /// A balance typed by hand (*Type a Past Value…*), on ``AccountAction/date``
        /// or today.
        case updateValue
        /// Changing a value typed earlier (*Edit Value*).
        case editValue(ValuationKey)
        case close
        case edit
    }

    var kind: Kind
    var account: AccountID
    /// The date the sheet starts on: for ``Kind/updateValue`` a check-in's,
    /// for ``Kind/close`` the day an empty account emptied.
    var date: CalendarDate?

    init(_ kind: Kind, _ account: AccountID, date: CalendarDate? = nil) {
        self.kind = kind
        self.account = account
        self.date = date
    }

    var id: Self { self }
}

/// The sheet for an ``AccountAction``, in its own navigation stack.
struct AccountActionSheet: View {
    let action: AccountAction

    var body: some View {
        NavigationStack {
            switch action.kind {
            case .updateValue:
                TypedValueSheet(accountID: action.account, date: action.date)
            case .editValue(let key):
                TypedValueSheet(accountID: action.account, editing: key)
            case .close:
                CloseAccountSheet(accountID: action.account, date: action.date)
            case .edit:
                EditAccountSheet(accountID: action.account)
            }
        }
        #if os(iOS)
        .presentationDetents(detents)
        #endif
        #if os(macOS)
        .frame(minWidth: 460, idealWidth: 520, minHeight: 420, idealHeight: 560)
        #endif
    }

    #if os(iOS)
    /// A typed value's sheet starts at half height: it asks for little.
    private var detents: Set<PresentationDetent> {
        switch action.kind {
        case .updateValue, .editValue: [.medium, .large]
        case .close, .edit: [.large]
        }
    }
    #endif
}

#Preview("Accounts") {
    NavigationStack {
        AccountsScreen()
            .appDestinations()
    }
    .previewEnvironment()
}

#Preview("Empty") {
    NavigationStack {
        AccountsScreen()
    }
    .previewEnvironment(PreviewLibrary.empty)
}
