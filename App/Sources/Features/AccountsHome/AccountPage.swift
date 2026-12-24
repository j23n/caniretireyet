import Model
import SwiftUI
import Tracker

/// One account in the new design (UI.md, "An account's page"): what it's
/// worth, whether it's on budget, its latest transactions or what it holds,
/// and the way to bring it up to date.
struct AccountPage: View {
    let id: AccountID

    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let account = library.account(id) {
                    AccountPageContent(account: account)
                } else {
                    ContentUnavailableView("This account no longer exists", systemImage: "questionmark.folder")
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Account")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }
}

private struct AccountPageContent: View {
    let account: Account

    @Environment(LibraryStore.self) private var library
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    @State private var error: String?

    private var tint: BlockTint { BlockTint(AccountsHomeWords.color(account.kind)) }

    var body: some View {
        let today = CalendarDate.today()
        let item = AccountListItem(account: account, valuator: library.valuator,
                                   date: account.closed.map { min($0, today) } ?? today,
                                   stalenessThreshold: account.isClosed ? nil : preferences.stalenessThreshold,
                                   includesSparkline: false)
        header(item.date, today: today)
        if let stale = item.stale { self.stale(stale) }
        budget
        if account.recordsTrades {
            AccountHoldings(account: account, date: item.date)
        } else {
            let lines = library.valuator.lines(of: account.id, latest: 6, in: library.library)
            if lines.isEmpty {
                AccountMonthsCard(values: library.valuator.monthValues(of: account.id, through: item.date, count: 12,
                                                                       in: .account),
                                  currency: account.currency, tint: tint)
            } else {
                transactions(lines)
            }
        }
        if let step = AccountStep(account) {
            self.step(step)
            if step == .count {
                NavigationLink(value: AccountsPage.pay(account.id)) {
                    Text("Paid in Cash").frame(maxWidth: .infinity)
                }
                .buttonStyle(.calm(.quiet))
                .disabled(!library.canEdit)
            }
        }
        NavigationLink(value: AccountsPage.details(account.id)) {
            CalmRowLabel(title: "Everything about it", emoji: "🗂️", detail: "Its values, its name, and closing it")
        }
        .buttonStyle(.plain)
        .calmCard()
    }

    // MARK: What it's worth

    private func header(_ date: CalendarDate, today: CalendarDate) -> some View {
        let valuator = library.valuator
        let words = AccountsHomeWords(currency: account.currency, locale: locale)
        let value = valuator.value(of: account.id, on: date, in: .account)
        return AccountHeader(emoji: AccountsHomeWords.emoji(account.kind), tint: tint, title: account.name,
                             isPersonal: true) {
            AmountText(value?.knownValue ?? 0, currency: account.currency, tabular: false, animatesChanges: true)
                .font(.app(.largeTitle).bold())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Group {
                if account.currency != library.baseCurrency,
                   let base = valuator.value(of: account.id, on: date), base.isComplete {
                    AmountText(base.knownValue)
                }
                if let closed = account.closed, closed <= today {
                    Text(verbatim: "Closed on \(AmountFormat.mediumDate(closed, locale: locale))")
                        .privacySensitiveInFeedback()
                } else if let month = valuator.monthBefore(asOf: today),
                          let change = valuator.change(of: account.id, since: month, on: date, in: .account) {
                    AmountSentenceText(words.change(of: account, by: change, since: month, today: today))
                        .privacySensitiveInFeedback()
                }
                if value?.isComplete == false {
                    Text("Some of it has no price or exchange rate yet, so it’s left out.")
                }
            }
            .font(.app(.callout))
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func stale(_ stale: StaleAccount) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
            AccountStaleClock()
            Text(verbatim: AccountsHomeWords.stale(stale, locale: locale))
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: On budget

    @ViewBuilder
    private var budget: some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            if AccountsHomeWords.offersBudget(account) {
                Toggle(isOn: isOnBudget) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("On budget")
                            .font(.app(.body).weight(.semibold))
                            .foregroundStyle(Palette.ink)
                        counts
                    }
                }
                .toggleStyle(.switch)
                .tint(Calm.accent)
                .frame(minHeight: Calm.touchTarget)
                .disabled(!library.canEdit)
            } else {
                counts
            }
            if let error {
                Text(verbatim: error)
                    .font(.app(.callout))
                    .foregroundStyle(Palette.critical)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .calmCard()
    }

    private var counts: some View {
        Text(verbatim: AccountsHomeWords.counts(account))
            .font(.app(.subheadline))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var isOnBudget: Binding<Bool> {
        Binding { account.isOnBudget } set: { isOn in
            do {
                error = nil
                try library.update { $0.accounts[account.id]?.setOnBudget(isOn) }
            } catch {
                self.error = LibraryStore.describe(error)
            }
        }
    }

    // MARK: Its transactions

    @ViewBuilder
    private func transactions(_ lines: [BudgetLine]) -> some View {
        TransactionRows(lines: lines, words: TransactionWords(settings: library.settings,
                                                              accounts: library.library.accounts, locale: locale))
        let count = library.library.lines(for: account.id).filter { !$0.isRemoved }.count
        if count > lines.count {
            NavigationLink(value: AccountsPage.transactions(account.id)) {
                Text(verbatim: "All \(count) Transactions").frame(maxWidth: .infinity)
            }
            .buttonStyle(.calm(.quiet))
        }
    }

    // MARK: What to do

    private func step(_ step: AccountStep) -> some View {
        let label = Text(verbatim: step.title).frame(maxWidth: .infinity)
        return Group {
            switch step {
            case .trade: NavigationLink(value: AccountsPage.trade(account.id, nil)) { label }
            case .typeBalance: NavigationLink(value: AccountsPage.balance(account.id)) { label }
            case .count: NavigationLink(value: AccountsPage.count(account.id)) { label }
            case .file: Button { navigation.startImport() } label: { label }
            }
        }
        .buttonStyle(.calm(.main))
        .disabled(!library.canEdit)
    }
}

/// An account's last twelve months as bars, the latest one solid.
struct AccountMonthsCard: View {
    let values: [MonthValue]
    let currency: CurrencyCode
    let tint: BlockTint

    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        let bars = MonthBars(values).bars
        if bars.count > 1, let first = bars.first, let last = bars.last {
            VStack(alignment: .leading, spacing: Metrics.s) {
                HStack(alignment: .bottom, spacing: Metrics.xs) {
                    ForEach(bars) { bar in
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(bar.isLast ? tint.solid : tint.surface)
                            .frame(height: max(4, 96 * bar.height))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 96, alignment: .bottom)
                HStack {
                    Text(verbatim: AmountFormat.monthAndYear(first.month.firstDay, locale: locale))
                    Spacer(minLength: Metrics.s)
                    Text(verbatim: AmountFormat.monthAndYear(last.month.firstDay, locale: locale))
                }
                .font(.app(.caption))
                .foregroundStyle(Palette.secondaryInk)
            }
            .privacySensitiveInFeedback()
            .calmCard()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("The last \(bars.count) months")
            .accessibilityChartDescriptor(summary(bars.count))
        }
    }
    private func summary(_ count: Int) -> ChartSummary {
        ChartSummary(
            title: "What it was worth", summary: "At the end of each of the last \(count) months", xTitle: "Month",
            yTitle: "Value in \(currency.rawValue)",
            series: [.init(name: "Value", points: values.map {
                (AmountFormat.monthAndYear($0.month.firstDay, locale: locale), $0.value.doubleValue)
            })],
            describeValue: ChartStyle.spokenAmount(currency: currency, hidden: redactionReasons.hidesAmounts))
    }
}

/// Every transaction of an account, with a search (``AccountPage``).
struct AccountTransactionsScreen: View {
    let id: AccountID

    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var search = ""
    /// All of them, worked out once and not at every letter of a search.
    @State private var all: [BudgetLine]?

    var body: some View {
        let words = TransactionWords(settings: library.settings, accounts: library.library.accounts, locale: locale)
        let lines = words.found(search, in: all ?? [])
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                Text(verbatim: library.account(id)?.name ?? "")
                    .font(.app(.title2).bold())
                    .foregroundStyle(Palette.ink)
                    .privacySensitiveInFeedback()
                    .accessibilityAddTraits(.isHeader)
                TransactionSearch(text: $search)
                if lines.isEmpty, all != nil {
                    Text("Nothing found")
                        .foregroundStyle(Palette.secondaryInk)
                } else {
                    TransactionDays(lines: lines, words: words, today: .today())
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .task(id: library.revision) { all = library.valuator.lines(of: id, in: library.library) }
        .navigationTitle("Transactions")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }
}

#Preview("An account") {
    NavigationStack { AccountPage(id: "conto-fineco").appDestinations() }.previewEnvironment()
}

#Preview("An account whose balance is typed") {
    NavigationStack { AccountPage(id: "fondo-pensione").appDestinations() }.previewEnvironment()
}
