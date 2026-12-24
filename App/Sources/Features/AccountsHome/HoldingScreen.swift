import Charts
import Model
import Prices
import SwiftUI
import Tracker

/// One thing an account holds (UI.md, "One holding"): what it's worth, how
/// its price moved against what was paid, and its trades.
struct HoldingScreen: View {
    let account: AccountID
    let instrument: InstrumentID

    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let account = library.account(account), let instrument = library.library.instruments[instrument] {
                    HoldingContent(account: account, instrument: instrument)
                } else {
                    ContentUnavailableView("This no longer exists", systemImage: "questionmark.folder")
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Holding")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }
}

private struct HoldingContent: View {
    let account: Account
    let instrument: Instrument

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var priceTarget: SetPriceTarget?

    private var tint: BlockTint { BlockTint(HoldingWords.color(instrument)) }
    private var words: HoldingWords { HoldingWords(currency: account.currency, locale: locale) }

    var body: some View {
        let date = min(account.closed ?? .today(), .today())
        let trades = TradeList(account: account.id, library: library.library, valuator: library.valuator,
                               filter: TradeListFilter(instrument: instrument.id), locale: locale).items
        let row = library.valuator.holdings(of: account.id, on: date).first { $0.instrument == instrument.id }
            .map { AccountHoldingRow(holding: $0, name: instrument.name, unit: instrument.unit) }
        header(row)
        if let row {
            let line = PriceLine(row, prices: library.library.prices(for: instrument.id), trades: trades.map(\.trade),
                                 currency: account.currency, through: date)
            growth(row, line)
            facts(row, today: date)
            note(line)
        }
        buttons
        if !trades.isEmpty { TradesCard(items: trades, currency: account.currency) }
    }

    private func header(_ row: AccountHoldingRow?) -> some View {
        AccountHeader(emoji: HoldingWords.emoji(instrument), tint: tint, title: instrument.name, isPersonal: true) {
            if let row {
                if let amount = row.amount {
                    AmountText(amount, currency: account.currency, tabular: false, animatesChanges: true)
                        .font(.app(.largeTitle).bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                } else {
                    Text("Its price or exchange rate isn’t known yet.")
                        .font(.app(.callout))
                }
            } else {
                Text("You don’t hold it any more.")
                    .font(.app(.callout))
            }
            Text(verbatim: HoldingWords.kind(instrument))
                .font(.app(.callout))
                .privacySensitiveInFeedback()
        }
        .setPriceSheet(item: $priceTarget)
    }

    // MARK: How it did

    @ViewBuilder
    private func growth(_ row: AccountHoldingRow, _ line: PriceLine) -> some View {
        if row.gain != nil || line.points.count > 1 {
            VStack(alignment: .leading, spacing: Metrics.m) {
                if let gain = row.gain {
                    LineOrStack(AmountSentenceText(words.gain(gain))
                        .font(.app(.title3).bold())
                        .foregroundStyle(Palette.ink), Text(verbatim: line.since.map { "since \($0.year)" } ?? "")
                        .font(.app(.callout))
                        .foregroundStyle(Palette.secondaryInk), spread: true)
                        .accessibilityElement(children: .combine)
                }
                if line.points.count > 1 { chart(line) }
            }
            .privacySensitiveInFeedback()
            .calmCard()
        }
    }

    private func chart(_ line: PriceLine) -> some View {
        Chart {
            if let paid = line.paid {
                RuleMark(y: .value("Paid", paid))
                    .foregroundStyle(Palette.mutedInk)
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [2, 5]))
            }
            ForEach(line.points) { point in
                LineMark(x: .value("Date", point.date), y: .value("Price", point.value))
                    .foregroundStyle(tint.solid)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
            }
        }
        .chartYScale(domain: line.range)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).year(.twoDigits).locale(locale))
            }
        }
        .chartLegend(.hidden)
        .frame(height: 140)
        .accessibilityChartDescriptor(ChartSummary(
            title: "Its price", summary: "The price over time", xTitle: "Date",
            yTitle: "Price in \(instrument.currency.rawValue)",
            series: [.init(name: "Price", points: line.points.map {
                (AmountFormat.mediumDate(CalendarDate($0.date, in: .current), locale: locale), $0.value)
            })],
            describeValue: ChartStyle.spokenAmount(currency: instrument.currency, hidden: false)))
    }

    private func note(_ line: PriceLine) -> some View {
        let price = PriceNeeds.isFetched(instrument.priceSource) ? "Its price is looked up for you."
            : "Set its price when it changes."
        return Text(verbatim: line.paid == nil || line.points.count < 2 ? price
            : price + " The dotted line is what you paid on average.")
            .font(.app(.subheadline))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Facts

    private func facts(_ row: AccountHoldingRow, today: CalendarDate) -> some View {
        VStack(spacing: Metrics.m) {
            fact("Pieces", AmountSentenceText(QuantityFormat.quantitySentence(
                row.quantity, unit: QuantityFormat.unit(of: instrument), locale: locale)))
            if let cost = row.averageCost {
                fact("Paid on average", AmountSentenceText(.amount(
                    QuantityFormat.unitPrice(cost, currency: account.currency, locale: locale))))
            }
            if let price = row.price {
                fact(price.date == today ? "Price today"
                    : "Price on \(AmountFormat.shortDate(price.date, relativeTo: today, locale: locale))",
                     Text(verbatim: QuantityFormat.unitPrice(price.price, currency: price.currency, locale: locale)))
            }
            if let tax = HoldingWords.taxIfSold(row, rate: library.mainPlan?.tax.investmentRate) {
                fact("Tax if you sold", AmountText(tax, currency: account.currency))
            }
        }
        .privacySensitiveInFeedback()
        .calmCard()
    }

    private func fact(_ title: String, _ value: some View) -> some View {
        LineOrStack(Text(verbatim: title), value.fontWeight(.semibold), spread: true)
            .font(.app(.body))
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
    }

    private var buttons: some View {
        HStack(spacing: Metrics.s) {
            if !account.isClosed {
                NavigationLink(value: AccountsPage.trade(account.id, instrument.id)) {
                    Text("Add a Trade").frame(maxWidth: .infinity)
                }
                .buttonStyle(.calm(.main))
            }
            Button { priceTarget = SetPriceTarget(instrument: instrument.id) } label: {
                Text("Set a Price…").frame(maxWidth: .infinity)
            }
            .buttonStyle(.calm(.quiet))
        }
        .disabled(!library.canEdit)
    }
}

#Preview("A holding") {
    NavigationStack { HoldingScreen(account: "directa", instrument: "vwce").appDestinations() }.previewEnvironment()
}
