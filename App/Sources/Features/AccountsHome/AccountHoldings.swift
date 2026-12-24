import Model
import SwiftUI
import Tracker

/// What an account that records trades holds (``AccountPage``): what it cost
/// and how it grew, a block and a row for each holding, and the latest
/// trades.
struct AccountHoldings: View {
    let account: Account
    /// Today, or the day it closed.
    let date: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    private var words: HoldingWords { HoldingWords(currency: account.currency, locale: locale) }

    var body: some View {
        let data = AccountDetailData(account: account, library: library.library, valuator: library.valuator,
                                     today: .today(), stalenessThreshold: preferences.stalenessThreshold)
        if !data.tradeIssues.isEmpty { issues(data.tradeIssues) }
        if let holdings = data.tradeHoldings, !holdings.rows.isEmpty {
            growth(holdings, income: data.incomeYears.first { $0.year == date.year })
            BlockMap(blocks: blocks(holdings), height: 230) { block in
                guard block.id != Self.cash else { return }
                navigation.push(AccountsPage.holding(account.id, InstrumentID(rawValue: block.id)))
            }
            rows(holdings)
        }
        trades
    }

    // MARK: What's wrong

    private func issues(_ issues: [TradeIssueNote]) -> some View {
        NavigationLink(value: AccountsPage.details(account.id)) {
            CalmRowLabel(title: Wording.count(issues.count, "trade") + (issues.count == 1 ? " needs" : " need")
                            + " a look", emoji: "🔎", detail: issues.first.map { AmountSentence($0.title) })
        }
        .buttonStyle(.plain)
        .privacySensitiveInFeedback()
        .calmCard()
    }

    // MARK: How it grew

    @ViewBuilder
    private func growth(_ holdings: TradeHoldings, income: TradeIncomeYear?) -> some View {
        let dividends = income.flatMap { words.dividends($0.summary.dividends) }
        if let cost = holdings.totalCost, let gain = holdings.totalGain {
            VStack(alignment: .leading, spacing: Metrics.m) {
                EqualColumns(spacing: 6, equalHeights: true) {
                    BudgetTile(title: "You paid", amount: cost, surface: Palette.page, ink: Palette.ink,
                               label: Palette.secondaryInk, currency: account.currency)
                    let tint = gain < 0 ? BlockTint(.orange) : .kept
                    BudgetTile(title: gain < 0 ? "It lost" : "It grew", amount: abs(gain), surface: tint.surface,
                               ink: tint.ink, label: tint.ink, currency: account.currency)
                }
                HStack(alignment: .firstTextBaseline) {
                    if let dividends { AmountSentenceText(dividends) }
                    Spacer(minLength: Metrics.s)
                    if let share = holdings.totalGainFraction {
                        Text(verbatim: words.gainShare(share)).privacySensitiveInFeedback()
                    }
                }
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
            }
            .calmCard()
        } else if let dividends {
            AmountSentenceText(dividends)
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
        }
    }

    // MARK: What it holds

    private static let cash = "cash"

    private func blocks(_ holdings: TradeHoldings) -> [Block] {
        var blocks = holdings.rows.compactMap { row -> Block? in
            guard let amount = row.amount, amount > 0 else { return nil }
            let instrument = library.library.instruments[row.instrument]
            return Block(id: row.instrument.rawValue, name: instrument?.ticker ?? row.name,
                         emoji: HoldingWords.emoji(instrument), tint: BlockTint(HoldingWords.color(instrument)),
                         area: amount.doubleValue, value: .amount(amount, account.currency), isPersonal: true)
        }
        if let cash = holdings.cash, cash >= 0.5 {
            blocks.append(Block(id: Self.cash, name: "Cash", emoji: "💶", tint: .neutral, area: cash.doubleValue,
                                value: .amount(cash, account.currency)))
        }
        return blocks
    }

    private func rows(_ holdings: TradeHoldings) -> some View {
        VStack(spacing: Metrics.xs) {
            ForEach(holdings.rows) { row in
                NavigationLink(value: AccountsPage.holding(account.id, row.instrument)) { self.row(row) }
                    .buttonStyle(.plain)
            }
        }
        .calmCard()
    }

    private func row(_ row: AccountHoldingRow) -> some View {
        let instrument = library.library.instruments[row.instrument]
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: HoldingWords.emoji(instrument), tint: BlockTint(HoldingWords.color(instrument)))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: row.name)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                AmountSentenceText(words.pieces(row))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .privacySensitiveInFeedback()
            Spacer(minLength: Metrics.s)
            VStack(alignment: .trailing, spacing: 2) {
                if let amount = row.amount {
                    AmountText(amount, currency: account.currency)
                        .font(.app(.body).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                }
                if let share = row.gainFraction {
                    Text(verbatim: words.gainShare(share))
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
            }
            .lineLimit(1)
            .layoutPriority(1)
        }
        .frame(minHeight: Calm.touchTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    // MARK: Its trades

    @ViewBuilder
    private var trades: some View {
        let list = TradeList(account: account.id, library: library.library, valuator: library.valuator, locale: locale)
        if list.isEmpty {
            Text("No trades yet. Add one, or bring in a file from your broker.")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .calmCard()
        } else {
            TradesCard(items: Array(list.items.prefix(5)), currency: account.currency)
            if list.totalCount > 5 {
                NavigationLink(value: AccountsPage.details(account.id)) {
                    Text(verbatim: "All \(list.totalCount) Trades").frame(maxWidth: .infinity)
                }
                .buttonStyle(.calm(.quiet))
            }
        }
    }
}

/// A card of trades, newest first.
struct TradesCard: View {
    let items: [TradeListItem]
    let currency: CurrencyCode

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text("Trades")
                .font(.app(.title3).bold())
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(items) { item in
                TradeListRowView(item: item, currency: currency)
            }
        }
        .calmCard()
    }
}

#Preview("A trades account") {
    NavigationStack { AccountPage(id: "directa").appDestinations() }.previewEnvironment()
}
