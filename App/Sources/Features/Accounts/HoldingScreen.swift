import Charts
import Model
import SwiftUI
import Tracker

/// One thing an account holds (UI.md, "One holding"): what it's worth, how
/// its price moved against what was paid, what's held of it, and its trades.
struct HoldingScreen: View {
    let account: AccountID
    let instrument: InstrumentID

    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout

    var body: some View {
        let instrument = library.library.instruments[instrument]
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                if let account = library.account(account), let instrument {
                    HoldingCards(account: account, instrument: instrument)
                } else {
                    ContentUnavailableView("This no longer exists", systemImage: "questionmark.folder")
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, layout.isWide ? layout.gutter : Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .personalNavigationTitle(instrument.map { $0.ticker ?? $0.name } ?? "Holding", hidden: "Holding")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                if let instrument {
                    NavigationLink {
                        InstrumentEditor(instrumentID: instrument.id)
                    } label: {
                        Label("Edit Instrument", systemImage: "pencil")
                    }
                }
                HideAmountsButton()
            }
        }
    }
}

private struct HoldingCards: View {
    let account: Account
    let instrument: Instrument

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var priceTarget: SetPriceTarget?
    @State private var addsTrade = false
    @State private var deleting: TradeKey?
    @State private var error: String?

    private var words: HoldingWords { HoldingWords(locale: locale) }

    var body: some View {
        let date = min(account.closed ?? .today(), .today())
        let trades = TradeList(account: account.id, library: library.library, valuator: library.valuator,
                               filter: TradeListFilter(instrument: instrument.id), locale: locale).items
        let row = library.valuator.holdings(of: account.id, on: date).first { $0.instrument == instrument.id }
            .map { AccountHoldingRow(holding: $0, name: instrument.name, unit: instrument.unit) }
        value(row, PriceLine(row, prices: library.library.prices(for: instrument.id), trades: trades.map(\.trade),
                             currency: account.currency, through: date))
        if let row { facts(row, today: .today()) }
        buttons
        if !trades.isEmpty { tradesCard(trades) }
    }

    // MARK: What it's worth

    private func value(_ row: AccountHoldingRow?, _ line: PriceLine) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                Text(verbatim: instrument.name)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
                if let row {
                    if let amount = row.amount {
                        AmountText(amount, currency: account.currency, tabular: false, animatesChanges: true)
                            .font(.figure)
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    } else {
                        Text("Its price or exchange rate isn’t known yet.")
                            .foregroundStyle(Palette.secondaryInk)
                    }
                    if let gain = row.gain { self.gain(gain, fraction: row.gainFraction) }
                } else {
                    Text("You don’t hold it any more.")
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            if line.points.count > 1 { chart(line) }
        }
        .setPriceSheet(item: $priceTarget)
        .sheet(isPresented: $addsTrade) {
            AddTradeSheet(account: account.id, instrument: instrument.id)
        }
        .confirmationDialog("Delete this trade?", isPresented: confirmsDeletion, titleVisibility: .visible,
                            presenting: deleting) { key in
            Button("Delete Trade", role: .destructive) { delete(key) }
        } message: { key in
            Text(verbatim: TradeEditNotes.removal(of: key, in: library.library, locale: locale))
        }
    }

    private func gain(_ gain: Decimal, fraction: Double?) -> some View {
        FlowRows(spacing: Metrics.xs, lineSpacing: 2) {
            DeltaText(gain, currency: account.currency)
            if let fraction {
                Text(verbatim: words.gain(fraction))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
        }
        .font(.app(.subheadline))
        .accessibilityElement(children: .combine)
    }

    /// Its price since it was first bought, against what was paid.
    private func chart(_ line: PriceLine) -> some View {
        Chart {
            if let paid = line.paid {
                RuleMark(y: .value("Paid", paid))
                    .foregroundStyle(Palette.secondaryInk)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 2]))
                    .annotation(position: line.labelIsUnder ? .bottom : .top, alignment: .trailing, spacing: 2) {
                        AmountSentenceText("what you paid, \(amount: price(paid))")
                            .font(.app(.caption))
                            .foregroundStyle(Palette.secondaryInk)
                    }
            }
            ForEach(line.points) { point in
                LineMark(x: .value("Date", point.date), y: .value("Price", point.value))
                    .foregroundStyle(Palette.accent)
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
            if let last = line.points.last {
                PointMark(x: .value("Date", last.date), y: .value("Price", last.value))
                    .foregroundStyle(Palette.accent)
                    .symbolSize(40)
            }
        }
        .chartYScale(domain: line.range)
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 3)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).year().locale(locale))
            }
        }
        .chartLegend(.hidden)
        .frame(height: 160)
        .privacySensitiveInFeedback()
        .accessibilityChartDescriptor(ChartSummary(
            title: "Its price", summary: "The price since you first bought it", xTitle: "Date",
            yTitle: "Price in \(instrument.currency.rawValue)",
            series: [.init(name: "Price", points: line.points.map {
                (AmountFormat.mediumDate(CalendarDate($0.date, in: .current), locale: locale), $0.value)
            })],
            describeValue: ChartStyle.spokenAmount(currency: instrument.currency, hidden: false)))
    }

    private func price(_ price: Double) -> String {
        QuantityFormat.unitPrice(Decimal(price), currency: instrument.currency, locale: locale)
    }

    // MARK: Facts

    private func facts(_ row: AccountHoldingRow, today: CalendarDate) -> some View {
        CardRows {
            fact(HoldingWords.pieces(instrument.unit)) {
                AmountSentenceText(words.quantity(row.quantity, unit: instrument.unit))
            }
            if let cost = row.averageCost {
                fact("Average cost") {
                    AmountSentenceText(.amount(
                        QuantityFormat.unitPrice(cost, currency: account.currency, locale: locale)))
                }
            }
            if let price = row.price {
                fact(price.date == today ? "Price today"
                    : "Price on \(AmountFormat.shortDate(price.date, relativeTo: today, locale: locale))") {
                    Text(verbatim: QuantityFormat.unitPrice(price.price, currency: price.currency, locale: locale))
                }
            }
            if let tax = HoldingWords.taxIfSold(row, rate: library.mainPlan?.tax.investmentRate) {
                fact("Tax if you sold it all") { AmountText(tax, currency: account.currency) }
            }
        }
        .privacySensitiveInFeedback()
    }

    private func fact(_ title: String, @ViewBuilder _ value: () -> some View) -> some View {
        let value = value()
        return CardRow {
            Text(verbatim: title)
        } value: {
            value.fontWeight(.semibold).foregroundStyle(Palette.ink)
        }
    }

    private var buttons: some View {
        HStack(spacing: Metrics.s) {
            if !account.isClosed {
                Button { addsTrade = true } label: {
                    Text("Add Trade").frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
            }
            Button { priceTarget = SetPriceTarget(instrument: instrument.id) } label: {
                Text("Set Price…").frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
        }
        .disabled(!library.canEdit)
    }

    // MARK: Its trades

    private func tradesCard(_ trades: [TradeListItem]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(trades) { item in
                    if item.id != trades.first?.id { Divider() }
                    TradeListRowView(item: item, currency: account.currency)
                        .padding(.vertical, Metrics.s)
                        .contextMenu {
                            Button(role: .destructive) {
                                deleting = item.id
                            } label: {
                                Label("Delete Trade…", systemImage: "trash")
                            }
                            .disabled(!library.canEdit)
                        }
                }
            }
            if let error {
                Text(verbatim: error)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.critical)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } header: {
            SectionHeader("Trades") {
                Text(verbatim: "\(trades.count) of this one")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
    }

    private var confirmsDeletion: Binding<Bool> {
        Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })
    }

    private func delete(_ key: TradeKey) {
        Task {
            do {
                try await library.removeTrade(key)
                error = nil
            } catch {
                self.error = LibraryStore.describe(error)
            }
        }
    }
}

#Preview("A holding") {
    NavigationStack { HoldingScreen(account: "directa", instrument: "vwce").appDestinations() }.previewEnvironment()
}
