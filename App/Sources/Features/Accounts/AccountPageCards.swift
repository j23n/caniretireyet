import DeviceSync
import Glance
import Model
import SwiftUI
import Tracker

// The cards of an account's page (UI.md, "Account detail"). `AccountDetailScreen`
// says which of them an account has, and in what order.

// MARK: - Its value

/// What it's worth, or what's left of a debt, how that changed, how far it
/// goes, *Update*, and its chart. A closed account's says when it closed and
/// where its money went, and reopens it.
struct AccountValueCard: View {
    let data: AccountDetailData
    @Binding var edits: AccountEdits

    @Environment(LibraryStore.self) private var library
    @Environment(AccountUpdateStore.self) private var updates
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @AppStorage("accounts.range") private var range: HistoryRange = .oneYear
    @State private var fillsPastPrices = false

    private var account: Account { data.account }
    private var words: AccountPageWords { AccountPageWords(today: .today(), locale: locale) }

    var body: some View {
        let chart = AccountChartData(data, valuator: library.valuator, range: range)
        Card {
            if account.isClosed {
                closed
            } else {
                value
                if let done = updates.done(on: .today()).first(where: { $0.account == account.id }) {
                    AccountUpdateRow(done: done)
                }
                if account.kind == .wallet { paidInCash }
            }
            // A closed account won't get the second value a chart needs.
            if !account.isClosed || chart.points.count > 1 {
                AccountHistoryChart(data: chart, savedTicks: data.savedTicks, currency: data.currency,
                                    height: layout.isWide ? 220 : 170)
            }
            if chart.ranges.count > 1 { HistoryRangePicker(range: $range, ranges: chart.ranges) }
            notes
            if account.isClosed {
                Button { reopen() } label: {
                    Text("Reopen Account").frame(maxWidth: layout.isWide ? nil : .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(!library.canEdit)
            }
        }
        .pastPricesSheet(isPresented: $fillsPastPrices)
    }

    // MARK: Open

    private var value: some View {
        let stacks = dynamicTypeSize.isAccessibilitySize
        let arrangement = stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Metrics.m))
        return arrangement {
            VStack(alignment: .leading, spacing: 2) {
                if let title = AccountPageWords.amountTitle(account) {
                    Text(verbatim: title)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                }
                AmountText(data.shownAmount, currency: data.currency, tabular: false, animatesChanges: true)
                    .font(.app(.title).bold())
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                baseValue
                change
                status
                inWalletNow
                if !data.amountIsComplete {
                    Text("A price or exchange rate is missing, so part of the value is left out.")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            if !stacks { Spacer(minLength: 0) }
            if offersUpdate { updateButton }
        }
    }

    /// In the base currency, for an account in another one.
    @ViewBuilder
    private var baseValue: some View {
        switch data.baseValue {
        case .known(let value):
            AmountText(data.isOwed ? -value : value)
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

    /// "+3.763 € in November". A debt that shrinks reads "−650 €", in the
    /// color of good news.
    @ViewBuilder
    private var change: some View {
        if let change = data.change?.change, let period = words.changed(data) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
                AmountText(data.isOwed ? -change : change, currency: data.currency, signed: true)
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.change(DeltaFormat.direction(of: change, precision: .whole)))
                Text(verbatim: period)
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
            .font(.app(.subheadline))
        }
    }

    /// What a wallet has by now, once something came or went since it was
    /// counted: the value above stays the last count.
    @ViewBuilder
    private var inWalletNow: some View {
        if account.kind == .wallet, let counted = data.latest?.balance,
           let left = library.library.expectedBalance(ofWallet: account.id, on: .today()), left != counted {
            AmountSentenceText(CashWords(currency: data.currency, locale: locale).now(left))
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// "Prices from 30 Nov", or with a clock "Last value in September".
    private var status: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
            if data.stale != nil {
                Image(systemName: "clock")
                    .accessibilityHidden(true)
            }
            Text(verbatim: words.status(data))
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
        }
        .font(.app(.footnote))
        .foregroundStyle(data.stale == nil ? Palette.secondaryInk : Palette.warning)
    }

    /// Not once it's updated today, which offers *Undo*, nor for an empty
    /// account, which is offered to be closed.
    private var offersUpdate: Bool {
        data.emptySince == nil && !updates.done(on: .today()).contains { $0.account == account.id }
    }

    /// What a wallet's page is opened for most, so it's right under the value.
    private var paidInCash: some View {
        NavigationLink(value: AccountsPage.pay(account.id)) {
            Label("Paid in Cash", systemImage: "plus")
                .frame(maxWidth: layout.isWide ? nil : .infinity)
        }
        .buttonStyle(.borderedProminent)
        .disabled(!library.canEdit)
        .accessibilityHint("Asks how much, and what it was for")
    }

    /// Filled when it's needed: its value is old, or there's none. A
    /// wallet's filled button is *Paid in Cash*.
    @ViewBuilder
    private var updateButton: some View {
        let button = Button("Update") { navigation.update([account.id]) }
            .buttonBorderShape(.capsule)
            .disabled(!library.canEdit)
            .accessibilityHint("Asks what’s new in this account")
        if account.kind != .wallet, data.stale != nil || data.latest == nil {
            button.buttonStyle(.borderedProminent)
        } else {
            button.buttonStyle(.bordered).tint(Palette.accent)
        }
    }

    // MARK: Closed

    private var closed: some View {
        HStack(spacing: Metrics.m) {
            Image(systemName: AppSymbol.closed)
                .font(.app(.body))
                .foregroundStyle(Palette.secondaryInk)
                .frame(width: EmojiDisc.size, height: EmojiDisc.size)
                .background(CategoryTint.neutral.surface, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Closed \(AmountFormat.longDate(account.closed ?? data.date, locale: locale))")
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                if let afterwards = AccountPageWords.afterwards(account, successor: successor) {
                    Text(verbatim: afterwards)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .privacySensitiveInFeedback()
        }
        .accessibilityElement(children: .combine)
    }

    private var successor: Account? { account.successor.flatMap { library.account($0) } }

    private func reopen() {
        do {
            try library.reopenAccount(account.id)
        } catch {
            edits.error = LibraryStore.describe(error)
        }
    }

    // MARK: What the chart is missing

    /// Values that can't be worked out, and old prices, each offering *Fill
    /// In Past Prices…*.
    @ViewBuilder
    private var notes: some View {
        let name = { (id: InstrumentID) in library.library.instruments[id]?.name ?? id.rawValue }
        if let note = MissingValueNote.account(chart: data.missing, netWorth: data.missingBaseRates, name: name,
                                               locale: locale) {
            OldPriceNoteView(text: note, systemImage: "exclamationmark.triangle") { fillsPastPrices = true }
        }
        if let summary = data.oldPrices {
            OldPriceNoteView(text: OldPriceNote.text(summary, name: name)) { fillsPastPrices = true }
        }
    }
}

/// How far back a chart goes, as *1 year | 3 years | All*: the accounts'
/// chart of net worth and each account's share the choice.
struct HistoryRangePicker: View {
    @Binding var range: HistoryRange
    var ranges = AccountChartData.offered

    @Environment(\.pageLayout) private var layout

    var body: some View {
        Picker("Time span", selection: shown) {
            ForEach(ranges, id: \.self) { option in
                Text(option.spokenTitle).tag(option)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: layout.isWide ? 280 : .infinity, alignment: .leading)
    }

    /// The longest one offered, when there's less history than was chosen.
    private var shown: Binding<HistoryRange> {
        Binding(get: { ranges.contains(range) ? range : ranges.last ?? range }, set: { range = $0 })
    }
}

// MARK: - This year

/// What was put in this year and what it grew by; for a debt what was paid
/// off, and when the last payment is.
struct AccountYearTiles: View {
    let data: AccountDetailData
    /// One under the other, in a column beside the page.
    var isColumn = false

    @Environment(\.locale) private var locale

    private var words: AccountPageWords { AccountPageWords(today: .today(), locale: locale) }

    /// Whether the account has any: not a current account, which shows what
    /// came in and went out, nor one that's closed.
    static func shows(_ data: AccountDetailData) -> Bool {
        guard !data.recordsInAndOutOnly, data.account.kind != .creditCard, let growth = data.growth else { return false }
        return showsPutIn(growth) || showsGrowth(growth, data.account)
    }

    private static func showsPutIn(_ growth: AccountGrowth) -> Bool {
        DeltaFormat.direction(of: growth.putIn, precision: .whole) != 0
    }

    private static func showsGrowth(_ growth: AccountGrowth, _ account: Account) -> Bool {
        !account.kind.isLiability && DeltaFormat.direction(of: growth.growth, precision: .whole) != 0
    }

    var body: some View {
        if let growth = data.growth {
            if isColumn {
                VStack(spacing: Metrics.m) { tiles(growth) }
            } else {
                EqualColumns(spacing: Metrics.m, equalHeights: true) { tiles(growth) }
            }
        }
    }

    @ViewBuilder
    private func tiles(_ growth: AccountGrowth) -> some View {
        let account = data.account
        if Self.showsPutIn(growth) {
            HalfTile(tint: .mint, title: AccountPageWords.putIn(growth.putIn, account),
                     emoji: account.kind.isLiability ? "🏠" : "💰", figureAtTop: true) {
                AmountText(abs(growth.putIn), currency: data.currency, tabular: false)
            } caption: {
                AmountSentenceText(words.period(growth, eachMonth: data.sameEachMonth, currency: data.currency))
                    .privacySensitiveInFeedback()
            }
        }
        if Self.showsGrowth(growth, account) {
            HalfTile(tint: .sky, title: AccountPageWords.growth(growth.growth, account), emoji: emoji(growth, account),
                     figureAtTop: true) {
                AmountText(abs(growth.growth), currency: data.currency, tabular: false)
            } caption: {
                Text(verbatim: words.period(growth))
                    .privacySensitiveInFeedback()
            }
        }
        if let day = data.paidOff {
            HalfTile(tint: .butter, title: "At this pace", emoji: "🏁", figureAtTop: true) {
                Text(verbatim: GlanceText.shortMonthAndYear(day, locale: locale))
                    .privacySensitiveInFeedback()
            } caption: {
                Text("the last payment")
            }
        }
    }

    private func emoji(_ growth: AccountGrowth, _ account: Account) -> String {
        if account.kind.recordsInterest { return "🌱" }
        if account.kind == .property { return "🏠" }
        return growth.growth < 0 ? "📉" : "📈"
    }
}

// MARK: - What came in and went out

/// *In and out* of a current account: what came in, went out and was put
/// away in a month, and two bars for each of the last twelve. A tap reads
/// another month.
struct AccountInAndOutCard: View {
    let months: [AccountMoneyMonth]
    let currency: CurrencyCode

    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons
    @State private var chosen: YearMonth?

    private static let height: CGFloat = 104
    private static let inColor = Palette.green
    private static let outColor = Palette.orangeStroke

    var body: some View {
        if let month = months.first(where: { $0.month == chosen }) ?? months.last {
            Card {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: Metrics.xl) { figures(month) }
                    VStack(alignment: .leading, spacing: Metrics.s) { figures(month) }
                }
                if months.count > 1 { bars(selected: month.month) }
            } header: {
                SectionHeader("In and out") {
                    Text(verbatim: name(month.month))
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
            }
        }
    }

    @ViewBuilder
    private func figures(_ month: AccountMoneyMonth) -> some View {
        figure("Came in", month.cameIn, color: Self.inColor)
        figure("Went out", month.wentOut, color: Self.outColor)
        if let moved = month.moved, DeltaFormat.direction(of: moved, precision: .whole) != 0 {
            figure(moved > 0 ? "Moved in" : "Put away", abs(moved), color: nil)
        }
    }

    private func figure(_ title: LocalizedStringKey, _ amount: Decimal, color: Color?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                if let color {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(color)
                        .frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
            AmountText(amount, currency: currency, tabular: false)
                .font(.app(.title3).weight(.semibold))
                .foregroundStyle(Palette.ink)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    private func bars(selected: YearMonth) -> some View {
        let largest = max(months.map { max($0.cameIn, $0.wentOut) }.max() ?? 0, 1)
        return HStack(alignment: .bottom, spacing: 5) {
            ForEach(months) { month in
                let isSelected = month.month == selected
                Button {
                    chosen = month.month
                } label: {
                    VStack(spacing: Metrics.xs) {
                        HStack(alignment: .bottom, spacing: 2) {
                            bar(month.cameIn / largest, color: Self.inColor)
                            bar(month.wentOut / largest, color: Self.outColor)
                        }
                        .frame(height: Self.height, alignment: .bottom)
                        .opacity(isSelected ? 1 : 0.45)
                        Text(verbatim: BudgetWords.letter(month.month, locale: locale))
                            .font(.app(.caption).weight(isSelected ? .bold : .regular))
                            .foregroundStyle(isSelected ? Palette.ink : Palette.secondaryInk)
                    }
                    .frame(maxWidth: 56)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: name(month.month)))
                .accessibilityValue(Text(verbatim: spoken(month)))
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
            }
        }
        // Twelve months have to fit beside each other.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
        .privacySensitiveInFeedback()
    }

    private func bar(_ share: Decimal, color: Color) -> some View {
        UnevenRoundedRectangle(topLeadingRadius: 3, topTrailingRadius: 3, style: .continuous)
            .fill(color)
            .frame(height: max(0, Self.height * CGFloat(share.doubleValue)))
    }

    private func name(_ month: YearMonth) -> String {
        GlanceText.month(month.lastDay, relativeTo: .today(), locale: locale)
    }

    private func spoken(_ month: AccountMoneyMonth) -> String {
        guard !redactionReasons.hidesAmounts else { return "Amounts hidden" }
        let amounts = [month.cameIn, month.wentOut].map {
            AmountFormat.amount($0, currency: currency, locale: locale)
        }
        return "\(amounts[0]) came in, \(amounts[1]) went out"
    }
}

// MARK: - What it holds

/// *What it holds*: each position with its share, its value and its gain
/// since it was bought, and the cash. A table on a wide Mac page.
struct AccountHoldingsCard: View {
    let data: AccountDetailData
    let holdings: TradeHoldings

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        Card {
            if holdings.rows.isEmpty {
                Text(holdings.cash == nil ? "Its trades leave nothing in it yet." : "Its trades leave only cash.")
                    .foregroundStyle(Palette.secondaryInk)
            }
            #if os(macOS)
            ViewThatFits(in: .horizontal) {
                TradeHoldingsGrid(account: data.account.id, holdings: holdings, currency: data.currency)
                rows
            }
            #else
            rows
            #endif
        } header: {
            SectionHeader("What it holds") {
                if holdings.rows.contains(where: { $0.gain != nil }) {
                    Text("gain since you bought")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
        }
    }

    private var rows: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(holdings.rows) { row in
                if row.id != holdings.rows.first?.id { Divider() }
                NavigationLink(value: AccountsPage.holding(data.account.id, row.instrument)) { label(row) }
                    .buttonStyle(.plain)
            }
            if let cash = holdings.cash {
                if !holdings.rows.isEmpty { Divider() }
                HStack(spacing: Metrics.s) {
                    Text("Cash")
                    Spacer(minLength: Metrics.s)
                    AmountText(cash, currency: data.currency)
                    // Ends where the positions' amounts do.
                    if !holdings.rows.isEmpty { RowChevron().hidden() }
                }
                .font(.app(.body))
                .foregroundStyle(Palette.ink)
                .frame(minHeight: Metrics.touchTarget)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func label(_ row: AccountHoldingRow) -> some View {
        let instrument = library.library.instruments[row.instrument]
        let words = AccountPageWords(today: .today(), locale: locale)
        return HStack(spacing: Metrics.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: instrument?.ticker ?? row.name)
                    .font(.app(.body))
                    .foregroundStyle(Palette.ink)
                    .privacySensitiveInFeedback()
                AmountSentenceText(words.held(row, instrument: instrument))
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                if let share = row.share {
                    BudgetRowBar(bar: (within: share, over: 0), color: data.account.group.color)
                        .frame(maxWidth: 170)
                        .padding(.top, Metrics.xs)
                }
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: Metrics.s)
            VStack(alignment: .trailing, spacing: 2) {
                if let amount = row.amount {
                    AmountText(amount, currency: data.currency)
                        .font(.app(.body))
                        .foregroundStyle(Palette.ink)
                } else {
                    Text("No price")
                        .foregroundStyle(Palette.secondaryInk)
                }
                if let gain = row.gain {
                    DeltaText(gain, currency: data.currency, showsArrow: false)
                        .font(.app(.footnote))
                }
            }
            .lineLimit(1)
            .fixedSize()
            RowChevron()
        }
        .padding(.vertical, Metrics.s)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Its latest trades

/// *Latest trades*, each opening what it traded, and *See All*.
struct AccountLatestTradesCard: View {
    let account: Account
    let trades: TradeList
    @Binding var edits: AccountEdits

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    private static let shown = 3

    var body: some View {
        Card {
            if trades.isEmpty {
                Text(AccountTradesScreen.noTrades)
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(trades.items.prefix(Self.shown)) { item in
                        if item.id != trades.items.first?.id { Divider() }
                        row(item)
                            .contextMenu {
                                Button("Delete Trade…", systemImage: "trash", role: .destructive) {
                                    edits.deletion = .trade(item.id)
                                }
                                .disabled(!library.canEdit)
                            }
                    }
                }
            }
        } header: {
            SectionHeader("Latest trades") {
                if !trades.isEmpty {
                    CardLink("See All \(trades.totalCount)", to: .trades(account.id))
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ item: TradeListItem) -> some View {
        if let instrument = item.trade.instrument {
            NavigationLink(value: AccountsPage.holding(account.id, instrument)) { label(item, opens: true) }
                .buttonStyle(.plain)
        } else {
            label(item, opens: false)
        }
    }

    private func label(_ item: TradeListItem, opens: Bool) -> some View {
        HStack(spacing: Metrics.m) {
            TradeTypeDisc(type: item.type)
            VStack(alignment: .leading, spacing: 2) {
                AmountSentenceText(TradeWording.title(of: item.trade, in: library.library,
                                                      verb: TradeTypeDisplay.happened(item.type), locale: locale))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: item.subtitle)
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
                    .lineLimit(2)
                    .privacySensitiveInFeedback()
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: Metrics.s)
            VStack(alignment: .trailing, spacing: 2) {
                if let amount = item.amount {
                    AmountText(amount, currency: account.currency, precision: .automatic, signed: true)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.ink)
                }
                if item.hasIssue {
                    Label("Needs a look", systemImage: "exclamationmark.triangle")
                        .foregroundStyle(Palette.warning)
                        .font(.app(.caption))
                }
            }
            .fixedSize()
            RowChevron().opacity(opens ? 1 : 0)
        }
        .padding(.vertical, Metrics.s)
        .frame(minHeight: Metrics.touchTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A trade's icon on its color: money in green, the rest in the accent.
private struct TradeTypeDisc: View {
    let type: TradeType

    private var isMoneyIn: Bool { [.deposit, .dividend, .interest, .transferIn].contains(type) }

    var body: some View {
        Image(systemName: TradeTypeDisplay.glyph(type))
            .font(.app(.subheadline).weight(.semibold))
            .foregroundStyle(isMoneyIn ? Palette.good : Palette.accent)
            .frame(width: EmojiDisc.size, height: EmojiDisc.size)
            .background(CategoryTint(isMoneyIn ? .green : .blue).surface, in: Circle())
            .accessibilityHidden(true)
    }
}

/// A link in a card's header, in the accent.
struct CardLink: View {
    let title: String
    let page: AccountsPage

    init(_ title: String, to page: AccountsPage) {
        self.title = title
        self.page = page
    }

    var body: some View {
        NavigationLink(value: page) {
            Text(verbatim: title)
                .foregroundStyle(Palette.accent)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Its latest transactions

/// *Latest transactions*, each opening itself, and *Search All*.
struct AccountLatestLinesCard: View {
    let account: Account

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var lines: [BudgetLine] = []

    private static let shown = 4

    var body: some View {
        let words = TransactionWords(settings: library.settings, accounts: library.library.accounts, locale: locale)
        let count = library.library.lines(for: account.id).count { !$0.isRemoved }
        Group {
            if !lines.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(lines) { line in
                            if line.id != lines.first?.id { Divider() }
                            NavigationLink(value: line.id) {
                                AccountLineRow(line: line, words: words, currency: account.currency)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    SectionHeader(account.isClosed ? "Last transactions" : "Latest transactions") {
                        CardLink("Search All \(count)", to: .transactions(account.id))
                    }
                }
            }
        }
        .task(id: library.revision) {
            lines = library.valuator.lines(of: account.id, latest: Self.shown, in: library.library)
        }
    }
}

// MARK: - Its latest values

/// The latest values of an account that doesn't record trades, *Month by
/// month* for savings and debts, and *See All*. A typed value opens *Edit
/// Value*, and one that two devices typed asks which is right.
struct AccountLatestValuesCard: View {
    let data: AccountDetailData
    @Binding var edits: AccountEdits

    @Environment(LibraryStore.self) private var library
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(\.locale) private var locale

    var body: some View {
        let rows = data.latestValues { sync.question(for: $0) != nil }
        // Amounts end where the ones with a chevron do, or at the card's edge when none has one.
        let anyOpens = library.canEdit && rows.contains { data.isEditable($0) }
        Card {
            if rows.isEmpty {
                Text(data.noValuesText)
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        if row.id != rows.first?.id { Divider() }
                        self.row(row, keepsRoom: anyOpens)
                            .contextMenu {
                                Button("Delete Value…", systemImage: "trash", role: .destructive) {
                                    edits.deletion = .valuation(row.id)
                                }
                                .disabled(!library.canEdit)
                            }
                    }
                }
            }
        } header: {
            SectionHeader(data.isOwed || data.valuationsShowInterest ? "Month by month" : "Its values") {
                if data.valuations.count > rows.count {
                    CardLink("See All \(data.valuations.count)", to: .values(data.account.id))
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ row: AccountValuationRow, keepsRoom: Bool) -> some View {
        if let asked = sync.question(for: row.id) {
            Button { edits.question = asked.question } label: { label(row, conflict: asked.value) }
                .buttonStyle(.plain)
        } else if data.isEditable(row), library.canEdit {
            Button { edits.action = AccountAction(.editValue(row.id), data.account.id) } label: { label(row, opens: true) }
                .buttonStyle(.plain)
                .accessibilityHint("Changes this value")
        } else {
            label(row, keepsRoom: keepsRoom)
        }
    }

    private func label(_ row: AccountValuationRow, conflict: ValueConflict? = nil, opens: Bool = false,
                       keepsRoom: Bool = false) -> some View {
        let words = AccountPageWords(today: .today(), locale: locale)
        return HStack(spacing: Metrics.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: words.day(row))
                    .font(.app(.body))
                    .foregroundStyle(Palette.ink)
                    .privacySensitiveInFeedback()
                Group {
                    if let conflict {
                        SyncOtherValue(conflict: conflict)
                    } else if let detail = words.detail(row, of: data) {
                        AmountSentenceText(detail)
                    }
                    if let note = row.valuation.note {
                        Text(verbatim: note)
                            .lineLimit(2)
                            .privacySensitiveInFeedback()
                    }
                }
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            if let amount = row.amount {
                AmountText(data.isOwed ? -amount : amount, currency: data.currency)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .fixedSize()
            } else {
                Text("No price or rate")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
            if conflict != nil {
                Text("Choose")
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.accent)
            } else if opens || keepsRoom {
                RowChevron().opacity(opens ? 1 : 0)
            }
        }
        .padding(.vertical, Metrics.s)
        .frame(minHeight: Metrics.touchTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Its income

/// The latest year of an account's realized gains, dividends, interest,
/// fees and taxes, and *See All* for the years before.
struct AccountIncomeCard: View {
    let data: AccountDetailData

    /// Not for a year without any.
    static func shows(_ data: AccountDetailData) -> Bool {
        data.incomeYears.contains { $0.lines.contains { $0.amount != 0 } }
    }

    var body: some View {
        if let year = data.incomeYears.first {
            Card {
                TradeIncomeYearView(year: year, currency: data.currency)
            } header: {
                SectionHeader("Income and gains") {
                    if data.incomeYears.count > 1 {
                        CardLink("See All \(data.incomeYears.count)", to: .income(data.account.id))
                    }
                }
            }
        }
    }
}
