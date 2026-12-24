import Model
import SwiftUI
import Tracker

/// Typing a trade (UI.md, "Adding a trade"): what it is, the pieces to type
/// or drag, and what you pay or get for them.
struct AddTradeScreen: View {
    let account: AccountID

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var draft: TradeDraft
    @State private var quantityText = ""
    @State private var priceText = ""
    @State private var feesText = ""
    @State private var amountText = ""
    /// The price the page filled in, which another day or thing replaces.
    @State private var filledPrice = ""
    @State private var newInstrument: InstrumentEditTarget?
    /// The instruments before *Something New…*, to choose the one it adds.
    /// The instruments there were when *Something New…* was chosen.
    @State private var instrumentsBefore: Set<InstrumentID>?
    @State private var isLoaded = false
    @State private var isSaving = false
    @State private var error: String?

    init(account: AccountID, instrument: InstrumentID? = nil) {
        self.account = account
        _draft = State(initialValue: TradeDraft(date: .today(), instrument: instrument))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let account = library.account(account) {
                    content(account)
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
        .navigationTitle("Add a Trade")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .instrumentEditorSheet(item: $newInstrument, currency: library.account(account)?.currency)
        .onAppear(perform: load)
        .onChange(of: draft.instrument) { fillPrice() }
        .onChange(of: draft.date) { fillPrice() }
        .onChange(of: library.library.instruments.count) {
            // An instrument made with *Something New…* is the one chosen.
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
        ChipRow {
            ForEach(Self.types, id: \.self) { type in
                Chip(title: HoldingWords.title(type), isChosen: draft.type == type) { draft.type = type }
            }
        }
        header(account)
        if draft.needsInstrument { what(account) }
        if draft.isSecurity { pieces(account) }
        details(account)
        if let error {
            Text(verbatim: error)
                .font(.app(.callout))
                .foregroundStyle(Palette.critical)
                .fixedSize(horizontal: false, vertical: true)
        }
        Button { save() } label: {
            Text(verbatim: HoldingWords.button(draft.type)).frame(maxWidth: .infinity)
        }
        .buttonStyle(.calm(.main))
        .disabled(trade == nil || !library.canEdit || isSaving)
    }

    private static let types: [TradeType] = [.buy, .sell, .dividend, .deposit, .withdrawal, .interest, .fee, .tax]

    // MARK: What it is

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

    private func header(_ account: Account) -> some View {
        let words = HoldingWords(currency: account.currency, locale: locale)
        let shown = draft.needsInstrument ? instrument : nil
        let tint = draft.needsInstrument ? BlockTint(HoldingWords.color(instrument)) : .neutral
        return AccountHeader(emoji: draft.needsInstrument ? HoldingWords.emoji(instrument) : "💶", tint: tint,
                             title: shown?.name ?? account.name, isPersonal: true) {
            Text(verbatim: HoldingWords.verb(draft.type))
                .font(.app(.callout).weight(.semibold))
            if let cash = typed.cashEffect(at: rate(account)) {
                AmountText(abs(cash), currency: account.currency, precision: .cents, tabular: false)
                    .font(.app(.largeTitle).bold())
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            } else {
                Text(verbatim: "–")
                    .font(.app(.largeTitle).bold())
                    .accessibilityLabel("Not known yet")
            }
            if draft.isSecurity, let quantity = typed.quantity {
                AmountSentenceText(words.afterwards(held + (draft.type == .buy ? quantity : -quantity),
                                                    unit: instrument?.unit))
                    .font(.app(.callout))
            }
        }
    }

    /// The day's rate from the price's currency to the account's.
    private func rate(_ account: Account) -> FXQuote? {
        library.valuator.fx.quote(from: instrument?.currency ?? account.currency, to: account.currency,
                                  on: draft.date)
    }

    private func what(_ account: Account) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            LineOrStack(Text("What"), PillPicker("What", selection: $draft.instrument,
                                                 value: instrument?.name ?? "Choose…", showsTitle: false,
                                                 isPersonal: true) {
                Text("Choose…").tag(InstrumentID?.none)
                ForEach(instruments) { instrument in
                    Text(verbatim: instrument.name).tag(InstrumentID?.some(instrument.id))
                }
            }, spread: true)
            Button("Something New…") {
                instrumentsBefore = Set(library.library.instruments.keys)
                newInstrument = InstrumentEditTarget(instrument: nil)
            }
            .buttonStyle(.calm(.quiet))
            .disabled(!library.canEdit)
        }
        .font(.app(.body))
        .foregroundStyle(Palette.ink)
        .calmCard()
    }

    private var instruments: [Instrument] {
        library.library.instruments.values.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    // MARK: How much

    private func pieces(_ account: Account) -> some View {
        let dial = draft.type == .sell ? PieceDial(selling: held) : PieceDial(buying: usual)
        return VStack(alignment: .leading, spacing: Metrics.xs) {
            TypedNumberRow(title: "Pieces", text: $quantityText, unit: QuantityFormat.unit(of: instrument))
            Slider(value: Binding {
                dial.position(of: typed.quantity)
            } set: {
                quantityText = AmountInput.text(for: dial.quantity(at: $0), maxDigits: 8, locale: locale)
            }, in: 0...1) {
                Text("Pieces")
            }
            .labelsHidden()
            .tint(BlockTint(HoldingWords.color(instrument)).solid)
            .disabled(draft.type == .sell && held <= 0)
            // The field above says and takes the same number.
            .accessibilityHidden(true)
        }
        .calmCard()
    }

    /// The pieces last bought of it.
    private var usual: Decimal? {
        library.valuator.ledger(for: account)?.entries
            .last { $0.type == .buy && $0.trade.instrument == draft.instrument }?.trade.quantity
    }

    private func details(_ account: Account) -> some View {
        let latest = TypedValueForm.latestDate(of: account, today: .today())
        return VStack(alignment: .leading, spacing: Metrics.m) {
            DatePicker("Day", selection: $draft.date.planDate, in: ...latest.dateValue, displayedComponents: .date)
                .personalControl()
                .frame(minHeight: Calm.touchTarget)
            if draft.isSecurity {
                TypedAmountRow(title: "Price that day", text: $priceText,
                               currency: instrument?.currency ?? account.currency)
                TypedAmountRow(title: "Fee", text: $feesText, currency: account.currency)
            } else {
                TypedAmountRow(title: "Amount", text: $amountText, currency: account.currency)
            }
            if draft.type.canSettleExternally {
                Toggle(HoldingWords.paidOutside(draft.type), isOn: $draft.isPaidOutside)
                    .toggleStyle(.switch)
                    .tint(Calm.accent)
                    .frame(minHeight: Calm.touchTarget)
            }
        }
        .font(.app(.body))
        .foregroundStyle(Palette.ink)
        .calmCard()
    }

    // MARK: Filling in and saving

    private func load() {
        guard !isLoaded else { return }
        isLoaded = true
        let last = library.valuator.ledger(for: account)?.entries.last { $0.type == .buy }?.trade
        if draft.instrument == nil { draft.instrument = last?.instrument }
        draft.isPaidOutside = last?.isSettledExternally ?? false
        if let account = library.account(account) {
            draft.date = TypedValueForm.latestDate(of: account, today: .today())
        }
        fillPrice()
    }

    /// The day's latest known price, unless one was typed.
    private func fillPrice() {
        guard priceText.isEmpty || priceText == filledPrice else { return }
        let price = draft.instrument.flatMap { library.valuator.prices.latest(for: $0, onOrBefore: draft.date) }
        filledPrice = price.map { AmountInput.text(for: $0.price, locale: locale) } ?? ""
        priceText = filledPrice
    }

    private func save() {
        guard let trade else { return }
        isSaving = true
        Task {
            do {
                try await library.commit { $0.upsert(trade) }
                dismiss()
            } catch {
                self.error = LibraryStore.describe(error)
            }
            isSaving = false
        }
    }
}

/// An amount to type, with its title.
private struct TypedAmountRow: View {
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

/// A number to type, with its title and unit.
private struct TypedNumberRow: View {
    let title: String
    @Binding var text: String
    let unit: String?

    @FocusState private var isFocused: Bool

    var body: some View {
        LineOrStack(Text(verbatim: title).font(.app(.body)).foregroundStyle(Palette.ink).accessibilityHidden(true),
                    field, spread: true)
    }

    private var field: some View {
        HStack(spacing: Metrics.xs) {
            TextField(title, text: $text, prompt: Text(verbatim: "0"))
                .labelsHidden()
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                #if os(iOS)
                .numberKeyboard(.numbersAndPunctuation)
                #endif
                .focused($isFocused)
            if let unit {
                Text(verbatim: unit).foregroundStyle(Palette.secondaryInk)
            }
        }
        .frame(width: 136)
        .typedFieldOutline(isFocused: isFocused)
    }
}

#Preview("Adding a trade") {
    NavigationStack { AddTradeScreen(account: "directa", instrument: "vwce") }.previewEnvironment()
}
