import Model
import SwiftUI
import Tracker

/// The end of a month in the new design (UI.md, "The end of a month"): what
/// each account still needs, then what changed. The same check-in as
/// ``CheckInScreen``, with the new design's pages: a full-screen cover on
/// iPhone, and the sidebar's page on the Mac and iPad.
struct MonthEndScreen: View {
    @Environment(CheckInStore.self) private var checkIn
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @State private var hasAppeared = false
    @State private var isSaving = false
    @State private var error: String?

    var body: some View {
        content
            .navigationTitle(saved == nil ? "Finish the Month" : "What Changed")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .sensoryFeedback(.impact(weight: .light), trigger: saved)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(saved == nil ? "Cancel" : "Close") { close() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
            }
            .onAppear(perform: appear)
            .appDestinations()
    }

    /// What was saved, while its page is open.
    private var saved: CheckInSaveResult? { checkIn.saved }

    @ViewBuilder
    private var content: some View {
        if let saved {
            MonthClosedView(result: saved, done: close)
        } else if isSaving {
            CheckInSavingView()
        } else if let summary = checkIn.summary {
            MonthEndPage(summary: summary, error: $error, finish: save)
        } else {
            MonthEndStartView { checkIn.begin(on: $0) }
        }
    }

    /// Opens the check-in under way, or a new one when it's due.
    private func appear() {
        guard !hasAppeared else { return }
        hasAppeared = true
        if !navigation.isCheckInSaved { checkIn.forgetSaved() }
        guard saved == nil, library.canEdit, !library.hasNoAccounts else { return }
        if checkIn.date != nil || checkIn.status.isDue { checkIn.begin() }
    }

    private func save() {
        isSaving = true
        error = nil
        Task {
            do {
                try await checkIn.save()
                navigation.isCheckInSaved = true
            } catch {
                self.error = LibraryStore.describe(error)
            }
            isSaving = false
        }
    }

    /// What was brought in and typed stays; only fetched prices are dropped
    /// when it wasn't finished.
    private func close() {
        if saved == nil { checkIn.cancel() }
        checkIn.forgetSaved()
        navigation.finishCheckIn()
    }
}

// MARK: - What's left

/// A row for each account that takes something this month, and one for the
/// prices.
private struct MonthEndPage: View {
    let summary: CheckInSummary
    @Binding var error: String?
    let finish: () -> Void

    @Environment(CheckInStore.self) private var checkIn
    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var opened: MonthEnd.Page?
    @State private var showsDates = false
    @State private var bringsFiles = false
    /// The month to sort once the files' sheet has closed.
    @State private var sortsNext: YearMonth?

    var body: some View {
        let end = monthEnd
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                LibraryStatusBanners()
                header(end)
                VStack(spacing: Metrics.s) {
                    ForEach(end.rows) { row in
                        MonthEndRowView(row: row, open: { opened = row.page }) { act(row) }
                    }
                }
                if let keeping = MonthEndWords.keeping(end.keepingTheirValue.map(name)) {
                    note(keeping).privacySensitiveInFeedback()
                }
                if let error {
                    Text(verbatim: error)
                        .font(.app(.callout))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback()
                }
                VStack(alignment: .leading, spacing: Metrics.s) {
                    Button(action: finish) { Text("See What Changed").frame(maxWidth: .infinity) }
                        .buttonStyle(.calm(.main))
                        .keyboardShortcut("s", modifiers: .command)
                        .disabled(!library.canEdit)
                    if end.left > 0 { note("What’s left keeps the value it had. You can come back to it.") }
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationDestination(item: $opened) { page($0).clearsBars() }
        .navigationDestination(for: MonthRoute.self) { MonthLinesScreen(route: $0).clearsBars() }
        .navigationDestination(for: BrokerageRoute.self) { BrokerageMonthScreen(route: $0).clearsBars() }
        .sheet(isPresented: $bringsFiles, onDismiss: filesClosed) {
            NavigationStack {
                FilesScreen(host: .init(checkIn: summary.date, close: { bringsFiles = false },
                                        sort: { sortsNext = $0 }))
            }
            #if os(macOS)
            .frame(minWidth: 640, minHeight: 640)
            #endif
        }
        .sheet(isPresented: $showsDates) {
            CheckInDatePanel(date: summary.date, suggested: checkIn.suggestedDate) { checkIn.begin(on: $0) }
                .presentationDetents([.large])
        }
    }

    private var monthEnd: MonthEnd {
        let groups = checkIn.valuator(on: summary.date).checkInGroups(on: summary.date, in: library.library)
        let months = groups.from.map { BudgetMonth.months(after: $0, through: summary.date) } ?? []
        let last = MonthEnd.month(after: groups.from, through: summary.date)
        // The last days can be another month's.
        let all = Set(months + [last, summary.date.yearMonth]).sorted()
        let prices = CheckInPriceList.make(date: summary.date, fetched: checkIn.priceList, library: library.library,
                                           locale: locale)
        return MonthEnd(groups, library: library.library,
                        unsorted: MonthEnd.unsorted(in: budgets.months(all), after: groups.from, through: summary.date),
                        prices: CheckInPriceStatus.make(prices, isFetching: checkIn.isFetchingPrices, locale: locale),
                        updated: summary.updated, locale: locale)
    }

    private func header(_ end: MonthEnd) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: MonthEndWords.title(end.month, on: end.date, locale: locale))
                .font(.app(.largeTitle).bold())
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: MonthEndWords.left(end))
                .font(.app(.body))
                .foregroundStyle(Palette.secondaryInk)
            if let kind = checkIn.dateKind,
               let what = CheckInDateMenu.shortBanner(for: kind, on: end.date, locale: locale) {
                note(what).padding(.top, Metrics.xs)
            }
            Button { showsDates = true } label: {
                Text(verbatim: "As of \(AmountFormat.mediumDate(end.date, locale: locale))")
                    .font(.app(.callout))
                    .frame(minHeight: Calm.touchTarget)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .foregroundStyle(Calm.link)
            .accessibilityHint("Changes the day")
        }
        .fixedSize(horizontal: false, vertical: true)
        .privacySensitiveInFeedback()
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.app(.callout))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func name(_ id: AccountID) -> String { library.library.accounts[id]?.name ?? id.rawValue }

    // MARK: What a row does

    @ViewBuilder
    private func page(_ page: MonthEnd.Page) -> some View {
        switch page {
        case .balance(let id, let estimate): AccountBalanceScreen(id: id, date: summary.date, estimate: estimate)
        case .count(let id): CashCountScreen(id: id)
        case .lines(let route): MonthLinesScreen(route: route)
        case .trades(let route): BrokerageMonthScreen(route: route)
        case .sort(let month): SortScreen(month: month, isMonthEnd: true)
        case .prices: CheckInPriceListView()
        }
    }

    private func act(_ row: MonthEnd.Row) {
        error = nil
        guard let action = row.action else { return }
        switch action {
        case .bringFiles: bringsFiles = true
        case .sort(let month): opened = .sort(month)
        case .type, .count, .look: opened = row.page
        case .same: keep(row)
        case .confirmCash(let cash):
            guard case .account(let id) = row.id else { return }
            do {
                try library.update { $0.setBrokerCash(cash, of: id, on: summary.date) }
            } catch {
                self.error = LibraryStore.describe(error)
            }
        }
    }

    /// Saves the value an account had as this month's.
    private func keep(_ row: MonthEnd.Row) {
        guard case .account(let id) = row.id, let account = library.account(id),
              let value = CheckInTypedValue.same(account, on: summary.date, valuator: library.valuator, locale: locale)
        else { return }
        Task {
            do {
                try await library.saveTypedValue(value)
            } catch {
                self.error = LibraryStore.describe(error)
            }
        }
    }

    /// New lines can hold something new to price.
    private func filesClosed() {
        checkIn.begin()
        if let month = sortsNext { opened = .sort(month) }
        sortsNext = nil
    }
}

/// An account, or the prices: what's known, and what's left to do with one
/// button, or a check mark. The row itself opens its page.
private struct MonthEndRowView: View {
    let row: MonthEnd.Row
    let open: () -> Void
    let act: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let isLarge = dynamicTypeSize.isAccessibilitySize
        let shape = isLarge ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.s))
            : AnyLayout(HStackLayout(spacing: Metrics.m))
        shape {
            Button(action: open) { label }
                .buttonStyle(.plain)
            state
        }
        .padding(Metrics.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface(radius: Calm.cardRadius)
    }

    private var account: Account? {
        guard case .account(let id) = row.id else { return nil }
        return library.library.accounts[id]
    }

    private var label: some View {
        HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: account.map { AccountsHomeWords.emoji($0.kind) } ?? "🏷️",
                      tint: account.map { BlockTint(AccountsHomeWords.color($0.kind)) } ?? .neutral)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: account?.name ?? "Prices")
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .privacySensitiveInFeedback(account != nil)
                AmountSentenceText(row.detail)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback(account != nil)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(minHeight: Calm.touchTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(row.isDone ? "Done" : "")
    }

    @ViewBuilder
    private var state: some View {
        if let action = row.action {
            Button(MonthEndWords.title(action), action: act)
                .buttonStyle(.calm(.quiet))
                .fixedSize()
                .disabled(!library.canEdit && action != .look)
                .accessibilityLabel(Text(verbatim: "\(MonthEndWords.title(action)), \(account?.name ?? "Prices")"))
        } else if row.isWorking {
            ProgressView()
                .frame(width: Calm.touchTarget, height: Calm.touchTarget)
        } else {
            Image(systemName: "checkmark")
                .font(.app(.callout).bold())
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(Calm.accent, in: Circle())
                .frame(width: Calm.touchTarget, height: Calm.touchTarget)
                .accessibilityHidden(true)
        }
    }
}

// MARK: - Before it's time

/// When the last month was finished lately, the library is read-only, or it
/// has no accounts.
private struct MonthEndStartView: View {
    /// Starts on the day, or on the suggested one for `nil`.
    let start: (CalendarDate?) -> Void

    @Environment(CheckInStore.self) private var checkIn
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                LibraryStatusBanners()
                if library.hasNoAccounts {
                    words("No accounts yet", "Add what you have first. A month is finished once each account is up to "
                        + "date.")
                    Button("Add an Account") { navigation.finishCheckIn { $0.newAccount() } }
                        .buttonStyle(.calm(.main))
                        .disabled(!library.canEdit)
                } else {
                    let status = checkIn.status
                    words(MonthEndStartWords.title(status, locale: locale),
                          MonthEndStartWords.message(status, locale: locale))
                    FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
                        Button("Check In Now") { start(nil) }
                            .buttonStyle(.calm(status.isDue ? .main : .quiet))
                        if let last = status.lastCheckIn {
                            Button("Change the Last One") { start(last) }
                                .buttonStyle(.calm(.quiet))
                        }
                    }
                    .disabled(!library.canEdit)
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
    }

    private func words(_ title: String, _ message: String) -> some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            Text(verbatim: title)
                .font(.app(.largeTitle).bold())
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            Text(verbatim: message)
                .font(.app(.body))
                .foregroundStyle(Palette.secondaryInk)
        }
        .fixedSize(horizontal: false, vertical: true)
        .privacySensitiveInFeedback()
    }
}

#Preview("The end of a month") {
    NavigationStack { MonthEndScreen() }.appEnvironment(CheckInPreviewData.model())
}

#Preview("Before it's time") {
    NavigationStack { MonthEndScreen() }.previewEnvironment()
}
