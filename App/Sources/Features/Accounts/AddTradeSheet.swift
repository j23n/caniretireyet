import Model
import SwiftUI
import Tracker

/// Adding a trade by hand (UI.md, "Adding a trade"): whether you bought or
/// sold, or something else; the pieces, the day, the price and the fee, or
/// an amount; and what you pay or get for it, worked out as it's typed. It's
/// saved with `manual` as its source.
struct AddTradeSheet: View {
    let account: AccountID
    /// Whether it was opened for one instrument, and has nothing to choose.
    private let isForOne: Bool
    /// The days it can be of; `nil` for any the account can have.
    private let days: ClosedRange<CalendarDate>?

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var draft: TradeDraft
    @State private var quantityText = ""
    @State private var priceText = ""
    @State private var feesText = ""
    @State private var amountText = ""
    /// The price the sheet filled in, which another day or instrument replaces.
    @State private var filledPrice = ""
    @State private var newInstrument: InstrumentEditTarget?
    /// The instruments there were when *New Instrument…* was chosen, to
    /// choose the one it adds.
    @State private var instrumentsBefore: Set<InstrumentID>?
    @State private var isLoaded = false
    @State private var error: String?

    init(account: AccountID, instrument: InstrumentID? = nil, days: ClosedRange<CalendarDate>? = nil) {
        self.account = account
        self.days = days
        isForOne = instrument != nil
        _draft = State(initialValue: TradeDraft(date: min(.today(), days?.upperBound ?? .today()),
                                                instrument: instrument))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.m) {
                    if let account = library.account(account) {
                        content(account)
                    } else {
                        ContentUnavailableView("This account no longer exists", systemImage: "questionmark.folder")
                    }
                }
                .padding(Metrics.l)
            }
            .background(Palette.page)
            .navigationTitle("Add a Trade")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 480, minHeight: 520, idealHeight: 600)
        #endif
        .instrumentEditorSheet(item: $newInstrument, currency: library.account(account)?.currency)
        .onAppear(perform: load)
        .onChange(of: draft.instrument) { fillPrice() }
        .onChange(of: draft.date) { fillPrice() }
        .onChange(of: library.library.instruments.count) {
            // An instrument made with *New Instrument…* is the one chosen.
            guard let before = instrumentsBefore,
                  let added = library.library.instruments.keys.first(where: { !before.contains($0) }) else { return }
            draft.instrument = added
            instrumentsBefore = nil
        }
        .onChange(of: newInstrument == nil) { _, isClosed in
            // Canceled, so one that arrives later isn't the one asked for.
            if isClosed, instrumentsBefore == Set(library.library.instruments.keys) { instrumentsBefore = nil }
        }
    }

    @ViewBuilder
    private func content(_ account: Account) -> some View {
        Picker("Type", selection: kind) {
            ForEach(Kind.allCases, id: \.self) { kind in
                Text(verbatim: kind.title).tag(kind)
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        cash(account)
        CardRows {
            if kind.wrappedValue == .more { typeRow }
            if draft.needsInstrument, !isForOne { instrumentRow }
            if draft.isSecurity { piecesRow }
            dayRow(account)
            if draft.isSecurity {
                amountRow("Price that day", text: $priceText, currency: instrument?.currency ?? account.currency)
                amountRow("Fee", text: $feesText, currency: account.currency)
            } else {
                amountRow("Amount", text: $amountText, currency: account.currency)
            }
            if draft.type.canSettleExternally {
                Toggle(HoldingWords.paidOutside(draft.type), isOn: $draft.isPaidOutside)
                    .toggleStyle(.rowSwitch)
                    .padding(.vertical, Metrics.s)
            }
        }
        if let error {
            Text(verbatim: error)
                .font(.app(.footnote))
                .foregroundStyle(Palette.critical)
                .fixedSize(horizontal: false, vertical: true)
        }
        Button { save() } label: {
            Text(verbatim: HoldingWords.button(draft.type)).frame(maxWidth: .infinity)
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(trade == nil || !library.canEdit)
    }

    // MARK: What it is

    private enum Kind: CaseIterable {
        case buy, sell, more

        var title: String {
            switch self {
            case .buy: "Buy"
            case .sell: "Sell"
            case .more: "More"
            }
        }
    }

    private var kind: Binding<Kind> {
        Binding {
            switch draft.type {
            case .buy: .buy
            case .sell: .sell
            default: .more
            }
        } set: { kind in
            switch kind {
            case .buy: draft.type = .buy
            case .sell: draft.type = .sell
            case .more: draft.type = .dividend
            }
        }
    }

    private var instrument: Instrument? { draft.instrument.flatMap { library.library.instruments[$0] } }

    /// The draft with what's typed.
    private var typed: TradeDraft {
        var draft = self.draft
        func read(_ text: String) -> Decimal? { AmountInput.parse(text, locale: locale).value }
        draft.quantity = read(quantityText)
        draft.price = read(priceText)
        draft.fees = read(feesText)
        draft.amount = read(amountText)
        return draft
    }

    private var trade: Trade? { typed.trade(in: account) }

    /// The pieces held before the trade.
    private var held: Decimal {
        guard let id = draft.instrument else { return 0 }
        return library.valuator.ledger(for: account)?.position(of: id, on: draft.date)?.quantity ?? 0
    }

    /// What you pay or get, and what you hold afterwards.
    private func cash(_ account: Account) -> some View {
        let words = HoldingWords(locale: locale)
        return Card {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                Text(verbatim: HoldingWords.verb(draft.type))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                if let cash = typed.cashEffect(at: rate(account)) {
                    AmountText(abs(cash), currency: account.currency, precision: .cents, tabular: false)
                        .font(.figure)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                } else {
                    Text(verbatim: "–")
                        .font(.figure)
                        .foregroundStyle(Palette.mutedInk)
                        .accessibilityLabel("Not known yet")
                }
                Text(verbatim: (draft.needsInstrument ? instrument?.name : nil) ?? account.name)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
                if draft.isSecurity, let quantity = typed.quantity {
                    AmountSentenceText(words.afterwards(held + (draft.type == .buy ? quantity : -quantity),
                                                        unit: instrument?.unit))
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                }
                if draft.isSecurity, let instrument, instrument.currency != account.currency {
                    Text(verbatim: "The price is in \(instrument.currency.rawValue), at that day’s rate.")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The day's rate from the price's currency to the account's.
    private func rate(_ account: Account) -> FXQuote? {
        library.valuator.fx.quote(from: instrument?.currency ?? account.currency, to: account.currency,
                                  on: draft.date)
    }

    private var typeRow: some View {
        LineOrStack(Text("What"), PillPicker("What", selection: $draft.type,
                                             value: HoldingWords.title(draft.type), showsTitle: false) {
            ForEach(TradeDraft.types.filter { $0 != .buy && $0 != .sell }, id: \.self) { type in
                Text(verbatim: HoldingWords.title(type)).tag(type)
            }
        }, spread: true)
            .tradeRow()
    }

    private var instrumentRow: some View {
        LineOrStack(Text("Of"), Menu {
            Picker("Of", selection: $draft.instrument) {
                ForEach(instruments) { instrument in
                    Text(verbatim: instrument.name).tag(InstrumentID?.some(instrument.id))
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
            Button("New Instrument…") {
                instrumentsBefore = Set(library.library.instruments.keys)
                newInstrument = InstrumentEditTarget(instrument: nil)
            }
            .disabled(!library.canEdit)
        } label: {
            PillLabel(instrument?.name ?? "Choose…", isPersonal: true)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .personalControl(), spread: true)
            .tradeRow()
    }

    private var instruments: [Instrument] {
        library.library.instruments.values.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    // MARK: How much

    /// The pieces, typed or a step at a time.
    private var piecesRow: some View {
        let words = HoldingWords(locale: locale)
        let title = HoldingWords.pieces(instrument?.unit)
        return LineOrStack(VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
            if draft.type == .buy, let usual {
                AmountSentenceText(words.lastTime(usual))
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }, TradePieces(title: title, text: $quantityText,
                       step: HoldingWords.step(instrument?.unit, usual: usual ?? held)), spread: true)
            .tradeRow()
    }

    /// The pieces last bought of it.
    private var usual: Decimal? {
        library.valuator.ledger(for: account)?.entries
            .last { $0.type == .buy && $0.trade.instrument == draft.instrument }?.trade.quantity
    }

    private func dayRow(_ account: Account) -> some View {
        let first = days?.lowerBound.dateValue ?? .distantPast
        let last = days?.upperBound ?? TypedValueForm.latestDate(of: account, today: .today())
        return DatePicker("Day", selection: $draft.date.planDate, in: first...last.dateValue,
                          displayedComponents: .date)
            .personalControl()
            .tradeRow()
    }

    private func amountRow(_ title: String, text: Binding<String>, currency: CurrencyCode) -> some View {
        TradeAmountRow(title: title, text: text, currency: currency)
            .tradeRow()
    }

    // MARK: Filling in and saving

    private func load() {
        guard !isLoaded else { return }
        isLoaded = true
        let last = library.valuator.ledger(for: account)?.entries.last { $0.type == .buy }?.trade
        if draft.instrument == nil { draft.instrument = last?.instrument }
        draft.isPaidOutside = last?.isSettledExternally ?? false
        if let account = library.account(account) {
            draft.date = min(draft.date, TypedValueForm.latestDate(of: account, today: .today()))
        }
        fillPrice()
    }

    /// The day's latest known price in the instrument's currency, the one
    /// the field is in, unless one was typed.
    private func fillPrice() {
        guard priceText.isEmpty || priceText == filledPrice else { return }
        let price = draft.instrument.flatMap { library.valuator.prices.latest(for: $0, onOrBefore: draft.date) }
            .flatMap { $0.currency == instrument?.currency ? $0 : nil }
        filledPrice = price.map { AmountInput.text(for: $0.price, locale: locale) } ?? ""
        priceText = filledPrice
    }

    private func save() {
        guard let trade else { return }
        do {
            try library.update { $0.upsert(trade) }
            dismiss()
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

/// How many pieces: − and + around a field to type any number.
private struct TradePieces: View {
    let title: String
    @Binding var text: String
    let step: Decimal

    @Environment(\.locale) private var locale
    @FocusState private var isFocused: Bool

    private var quantity: Decimal { AmountInput.parse(text, locale: locale).value ?? 0 }

    var body: some View {
        HStack(spacing: Metrics.s) {
            button("minus", "Fewer", by: -step)
                .disabled(quantity <= 0)
            TextField(title, text: $text, prompt: Text(verbatim: "0"))
                .labelsHidden()
                .textFieldStyle(.plain)
                .multilineTextAlignment(.center)
                .monospacedDigit()
                #if os(iOS)
                .numberKeyboard(.decimalPad)
                #endif
                .focused($isFocused)
                .frame(width: 72)
                .typedFieldOutline(isFocused: isFocused)
            button("plus", "More", by: step)
        }
    }

    private func button(_ symbol: String, _ name: String, by change: Decimal) -> some View {
        Button {
            isFocused = false
            text = AmountInput.text(for: max(0, quantity + change), maxDigits: 8, locale: locale)
        } label: {
            Image(systemName: symbol)
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: 36, height: 36)
                .background(Palette.page, in: Circle())
                .frame(minHeight: Metrics.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }
}

/// An amount to type, with its title.
private struct TradeAmountRow: View {
    let title: String
    @Binding var text: String
    let currency: CurrencyCode

    @FocusState private var isFocused: Bool

    var body: some View {
        LineOrStack(Text(verbatim: title).accessibilityHidden(true),
                    OutlinedAmountField(title: title, text: $text, currency: currency, isFocused: $isFocused),
                    spread: true)
    }
}

private extension View {
    /// A row of the sheet's card.
    func tradeRow() -> some View {
        font(.app(.body))
            .foregroundStyle(Palette.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.vertical, Metrics.s)
    }
}

#Preview("Adding a trade") {
    AddTradeSheet(account: "directa", instrument: "vwce").previewEnvironment()
}
