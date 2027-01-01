import Model
import Prices
import SwiftUI
import Tracker

/// The check-in's price list (UI.md, "Prices"): every price, exchange rate
/// and inflation value the check-in uses, with its source and time, and why
/// any couldn't be fetched. Read-only: an instrument without a price source
/// gets its price under *Prices*.
struct CheckInPriceListView: View {
    /// Shown in a sheet (Mac): adds a Done button.
    var isSheet = false

    @Environment(CheckInStore.self) private var checkIn
    @Environment(LibraryStore.self) private var library
    @Environment(PriceStore.self) private var prices
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss

    init(isSheet: Bool = false) {
        self.isSheet = isSheet
    }

    var body: some View {
        Group {
            if let date = checkIn.date {
                CheckInPriceListContent(
                    model: CheckInPriceList.make(date: date, fetched: checkIn.priceList, library: library.library,
                                                 locale: locale),
                    isFetching: checkIn.isFetchingPrices, canFetch: prices.canFetch,
                    fetchesOnCheckIn: preferences.fetchPricesOnCheckIn)
            } else {
                ContentUnavailableView("No check-in in progress", systemImage: "tag")
            }
        }
        .navigationTitle("Prices")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .pricesUpdatedNotice()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Fetch Again") { checkIn.fetchPrices(refresh: true) }
                .disabled(!prices.canFetch || checkIn.isFetchingPrices || checkIn.date == nil)
                .help("Fetch every price again")
            }
            if isSheet {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

/// The list itself, from a ``CheckInPriceList``, so it previews with any
/// mix of fetched and failed lines.
struct CheckInPriceListContent: View {
    let model: CheckInPriceList
    let isFetching: Bool
    let canFetch: Bool
    let fetchesOnCheckIn: Bool

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    init(model: CheckInPriceList, isFetching: Bool, canFetch: Bool, fetchesOnCheckIn: Bool) {
        self.model = model
        self.isFetching = isFetching
        self.canFetch = canFetch
        self.fetchesOnCheckIn = fetchesOnCheckIn
    }

    var body: some View {
        Form {
            if showsStatus { Section { statusLine } }
            if !model.instruments.isEmpty {
                Section {
                    ForEach(model.instruments) { line in
                        PriceListRow(line: line, date: model.date)
                    }
                }
            }
            if !model.rates.isEmpty {
                Section {
                    ForEach(model.rates) { line in
                        PriceListRow(line: line, date: model.date)
                    }
                } header: {
                    Text("Exchange rates")
                } footer: {
                    Text(verbatim: "How much of each currency 1 \(library.baseCurrency.rawValue) buys, from the ECB.")
                }
            }
            if !model.indices.isEmpty {
                Section {
                    ForEach(model.indices) { line in
                        PriceListRow(line: line, date: model.date)
                    }
                } header: {
                    Text("Inflation")
                } footer: {
                    Text("Plans use it to show amounts in today's money.")
                }
            }
            if model.isEmpty {
                Section {
                    Text(verbatim: "This check-in needs no prices: every account is a balance in \(library.baseCurrency.rawValue).")
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
        }
        .formStyle(.grouped)
    }

    /// Whether there's something to say besides the prices: once they're
    /// fetched, each says its day and source.
    private var showsStatus: Bool { isFetching || !canFetch || model.fetchedAt == nil && !model.isEmpty }

    @ViewBuilder
    private var statusLine: some View {
        if isFetching {
            HStack(spacing: Metrics.s) {
                ProgressView()
                    .controlSize(.small)
                Text("Fetching prices…")
            }
        } else if !canFetch {
            Label("Prices aren't fetched here. The latest known ones are used.", systemImage: "info.circle")
        } else if !fetchesOnCheckIn {
            Label("Fetching when a check-in opens is off in Settings. Use Fetch Again.", systemImage: "info.circle")
        } else {
            Label("Not fetched yet. The latest known prices are used.", systemImage: "clock")
        }
    }
}

/// One price, rate or index: its name over its day and source, its value,
/// and why it couldn't be fetched.
private struct PriceListRow: View {
    let line: CheckInPriceLine
    /// The check-in's date.
    let date: CalendarDate

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            HStack(alignment: .center, spacing: Metrics.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: line.title)
                        .font(.app(.body).weight(.semibold))
                    if let detail = line.detail(on: date, locale: locale) {
                        Text(verbatim: detail)
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                }
                .privacySensitiveInFeedback()
                Spacer(minLength: Metrics.s)
                Text(verbatim: valueText)
                    .monospacedDigit()
                    .privacySensitiveInFeedback()
            }
            if let problem {
                Label {
                    Text(verbatim: problem)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback()
                } icon: {
                    Image(systemName: "exclamationmark.triangle")
                        .foregroundStyle(Palette.warning)
                }
                .font(.app(.footnote))
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var problem: String? {
        line.failure ?? (line.status == .manual && line.needsAttention
            ? "No price source: set its price under Prices." : nil)
    }

    private var valueText: String {
        guard let value = line.value else { return "—" }
        if let currency = line.currency {
            return QuantityFormat.unitPrice(value, currency: currency, locale: locale)
        }
        return AmountFormat.number(value, maxDigits: 6, locale: locale)
    }
}

#Preview("Price list") {
    let model = CheckInPreviewData.model()
    NavigationStack {
        CheckInPriceListContent(
            model: CheckInPriceList.make(date: CheckInPreviewData.date, fetched: CheckInPreviewData.prices,
                                         library: model.library.library),
            isFetching: false, canFetch: true, fetchesOnCheckIn: true)
            .navigationTitle("Prices")
    }
    .appEnvironment(model)
}
