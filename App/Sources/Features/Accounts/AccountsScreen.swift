import Model
import SwiftUI
import Tracker

/// What you have (UI.md, "Accounts"): net worth over time, then every
/// account by group, and beside them on a wide page, else under them, what
/// you hold over all of them, the latest transactions, and the way to *Add
/// files* and *Month by month* (``AccountsSide``).
///
/// - Header: one card with net worth today, its changes and its chart
///   (``AccountsHeader``).
/// - Groups: Cash, Investments, Crypto & gold, Pension, Property, Debts.
///   Each is a card of its own, its color, name and subtotal at the top, then
///   every one of its accounts.
/// - Rows (``AccountListRow``): the name and the institution, how the value
///   changed since the check-in before, and the value; on a wide page with
///   the line of its last year. One whose latest value is too old says from
///   when it is and has *Update* (not one that holds nothing:
///   ``AccountStaleness``). The context menu has *Edit Account…* and *Close
///   Account…*.
/// - Closed accounts are one line at the bottom, which opens in place; while
///   searching, the ones found show.
/// - Search by name, institution, kind, tags or notes.
/// - With a `group` (a group's row in the sidebar), only that group's
///   accounts, open and closed.
struct AccountsScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @AppStorage("accounts.showsClosed") private var showsClosed = false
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
        let isWhole = group == nil && query.isEmpty && !library.hasNoAccounts
        let list = AccountList(library: library.library, valuator: library.valuator, query: query, group: group,
                               today: .today(), stalenessThreshold: preferences.stalenessThreshold,
                               includesSparklines: hasColumns(isWhole: isWhole))
        page(list, isWhole: isWhole)
            .searchable(text: $query, prompt: "Search accounts")
            .overlay {
                emptyState(list)
            }
            .navigationTitle(group?.description ?? "Accounts")
            .toolbar {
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

    /// Whether what you hold has a column of its own.
    private var isBeside: Bool { layout.isWide && width - 2 * layout.gutter >= 820 }

    /// The width of the column beside the accounts.
    private static let sideWidth: CGFloat = 330

    /// Whether the accounts' cards have room for a line and a change beside the value.
    private func hasColumns(isWhole: Bool) -> Bool {
        guard layout.isWide else { return false }
        let page = min(width, isWhole && isBeside ? Metrics.wideReadableWidth : Metrics.readableWidth) - 2 * layout.gutter
        return (isWhole && isBeside ? page - Self.sideWidth - Metrics.m : page) >= 500
    }

    /// `isWhole` for every account, with net worth and what you hold; a group
    /// and a search are their accounts alone.
    private func page(_ list: AccountList, isWhole: Bool) -> some View {
        ScrollView {
            Group {
                if isWhole, isBeside {
                    HStack(alignment: .top, spacing: Metrics.m) {
                        // Each its own height: offered the page's, their cards would be squeezed or stretched.
                        accounts(list, isWhole: true)
                            .fixedSize(horizontal: false, vertical: true)
                        VStack(alignment: .leading, spacing: Metrics.m) { AccountsSide() }
                            .frame(width: Self.sideWidth)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    VStack(alignment: .leading, spacing: Metrics.m) {
                        accounts(list, isWhole: isWhole)
                        if isWhole { AccountsSide() }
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

    private func accounts(_ list: AccountList, isWhole: Bool) -> some View {
        let columns = hasColumns(isWhole: isWhole)
            ? AccountListRow.Columns(widest: list.widestValue(currency: library.baseCurrency, locale: locale) ?? 0) : nil
        return VStack(alignment: .leading, spacing: Metrics.m) {
            if isWhole, list.openCount > 0 { AccountsHeader() }
            ForEach(list.sections) { section in
                CardRows {
                    AccountGroupHeader(section: section)
                    ForEach(section.items) { row($0, columns: columns) }
                }
            }
            if !list.closed.isEmpty { closed(list.closed) }
        }
    }

    /// *Closed* and how many, on one line that opens into them. A search
    /// shows the ones it found.
    private func closed(_ items: [AccountListItem]) -> some View {
        let isSearching = !query.isEmpty
        let isOpen = showsClosed || isSearching
        return CardRows {
            Button {
                withAnimation { showsClosed.toggle() }
            } label: {
                HStack(spacing: Metrics.s) {
                    Image(systemName: AppSymbol.closed)
                        .accessibilityHidden(true)
                    Text("Closed")
                    Spacer(minLength: Metrics.s)
                    Text(items.count, format: .number)
                        .monospacedDigit()
                    if !isSearching { DisclosureChevron(isOpen: isOpen) }
                }
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Palette.secondaryInk)
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .disabled(isSearching)
            .accessibilityAddTraits(.isHeader)
            .accessibilityHint(isOpen ? "Hides the closed accounts" : "Shows the closed accounts")
            if isOpen {
                ForEach(items) { closedRow($0) }
            }
        }
    }

    // MARK: Rows

    private func row(_ item: AccountListItem, columns: AccountListRow.Columns?) -> some View {
        let id = item.account.id
        return AccountListRow(item: item, columns: columns)
            .contextMenu {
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

    /// When it closed and where its money went. Its menu reopens it.
    private func closedRow(_ item: AccountListItem) -> some View {
        let words = AccountsWords(currency: library.baseCurrency, locale: locale)
        return NavigationLink(value: item.account.id) {
            HStack(spacing: Metrics.s) {
                AccountRowWords(name: item.account.name) {
                    if let closed = words.closed(item.account, in: library.library) { Text(verbatim: closed) }
                }
                Spacer(minLength: Metrics.s)
                RowChevron()
            }
            .padding(.vertical, Metrics.s)
            .frame(minHeight: Metrics.touchTarget)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                reopen(item.account.id)
            } label: {
                Label("Reopen Account", systemImage: "arrow.uturn.backward")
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

/// The top of a group's card: its color, its name and its subtotal.
private struct AccountGroupHeader: View {
    let section: AccountListSection

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
            Circle()
                .fill(section.group.color)
                .frame(width: 8, height: 8)
                .accessibilityHidden(true)
            Text(section.group.description)
                .lineLimit(1)
            Spacer(minLength: Metrics.s)
            AmountText(section.subtotal)
                .lineLimit(1)
                .fixedSize()
        }
        .font(.app(.footnote).weight(.semibold))
        .foregroundStyle(Palette.secondaryInk)
        .padding(.vertical, Metrics.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// An account's name, and a line under it. Both wrap.
private struct AccountRowWords<Detail: View>: View {
    let name: String
    @ViewBuilder var detail: Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: name)
                .foregroundStyle(Palette.ink)
            detail
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        .privacySensitiveInFeedback()
    }
}

/// One open account in a list: its name and institution, how it changed
/// since the check-in before, and its value, which never wraps; a long name
/// does. One whose value is too old says from when it is, with *Update* in
/// place of the change; one updated today says that. With `columns`, on a
/// wide page, the line of its last year, the change and the value each have
/// a column.
struct AccountListRow: View {
    /// The columns of a wide page's rows.
    struct Columns {
        /// The value whose text is the widest, which the column makes room for.
        let widest: Decimal
    }

    let item: AccountListItem
    var columns: Columns?

    @Environment(LibraryStore.self) private var library
    @Environment(AccountUpdateStore.self) private var updates
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: Metrics.m) {
            if let columns {
                link {
                    words
                    Spacer(minLength: Metrics.s)
                    Sparkline(points: item.sparkline)
                }
                Group {
                    if item.stale != nil { updateButton } else { change }
                }
                .frame(width: 96, alignment: .trailing)
                link {
                    AmountText(columns.widest)
                        .hidden()
                        .overlay(alignment: .trailing) { value }
                    RowChevron()
                }
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityHidden(true)
            } else {
                link {
                    words
                    Spacer(minLength: Metrics.s)
                    VStack(alignment: .trailing, spacing: 2) {
                        value
                        change.font(.app(.footnote))
                    }
                    if item.stale == nil { RowChevron() }
                }
                if item.stale != nil { updateButton }
            }
        }
        .padding(.vertical, Metrics.s)
        .frame(minHeight: Metrics.touchTarget)
    }

    /// The account's page behind `content`. *Update* is beside it, not in it.
    private func link(@ViewBuilder _ content: () -> some View) -> some View {
        NavigationLink(value: item.account.id) {
            HStack(spacing: Metrics.s, content: content)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    private var words: some View {
        AccountRowWords(name: item.account.name) {
            if item.stale != nil {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
                    Image(systemName: "clock")
                        .accessibilityHidden(true)
                    Text(verbatim: from)
                }
                .foregroundStyle(Palette.warning)
            } else if updates.done(on: .today()).contains(where: { $0.account == item.account.id && !$0.isWaiting }) {
                Text("Updated today")
            } else if let institution = item.account.institution, !institution.isEmpty {
                Text(verbatim: institution)
            }
        }
    }

    /// "From September".
    private var from: String {
        let words = UpdateWords(today: .today(), locale: locale)
        return library.valuator.snapshot(of: item.account.id, on: item.date).map { "From \(words.month($0.date))" }
            ?? "No value yet"
    }

    private var value: some View {
        AmountText(item.value)
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .fixedSize()
    }

    @ViewBuilder
    private var change: some View {
        if let change = item.change {
            DeltaText(change, showsArrow: false)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private var updateButton: some View {
        Button("Update") { navigation.update([item.account.id]) }
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .tint(Palette.accent)
            .disabled(!library.canEdit)
            .fixedSize()
            .accessibilityLabel("Update \(item.account.name)")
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
