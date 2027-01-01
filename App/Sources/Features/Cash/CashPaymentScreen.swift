import Model
import SwiftUI
import Tracker

/// Paying in cash from anywhere in the app (UI.md, "Paid in cash"), in a
/// sheet: from the wallet, the one chosen of several, or one made here.
struct PaidInCashScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var chosen: AccountID?
    @State private var error: String?

    /// The open wallets.
    private var wallets: [Account] {
        library.library.accounts.values.filter { $0.kind == .wallet && !$0.isClosed }
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    var body: some View {
        let wallets = wallets
        if let id = chosen ?? wallets.first?.id {
            CashPaymentScreen(id: id, wallets: wallets.count > 1 ? wallets : [], choose: { chosen = $0 },
                              close: { dismiss() })
                .id(id)
        } else {
            noWallet
        }
    }

    private var noWallet: some View {
        ContentUnavailableView {
            Label("No wallet yet", systemImage: AccountKind.wallet.systemImage)
        } description: {
            Text("A wallet holds your cash. Say what you paid with it as you go, or count what’s left now and then.")
            if let error {
                Text(verbatim: error).foregroundStyle(Palette.critical)
            }
        } actions: {
            Button("Add a Wallet") { addWallet() }
                .buttonStyle(.borderedProminent)
                .disabled(!library.canEdit)
        }
        .background(Palette.page)
        .navigationTitle("Paid in Cash")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 360)
        #endif
    }

    /// Adds a wallet in the base currency, opened today.
    private func addWallet() {
        var form = AccountForm(residence: library.settings.taxResidence, currency: library.baseCurrency,
                               today: .today())
        form.setKind(.wallet)
        form.name = "Wallet"
        let account = form.account(id: library.newAccountID(for: form.name))
        do {
            try library.update { $0.accounts[account.id] = account }
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

/// Something paid in cash (UI.md, "Paid in cash"): the amount, then what it
/// was for, which saves it.
struct CashPaymentScreen: View {
    let id: AccountID
    /// The wallets to choose from; empty with only one.
    var wallets: [Account] = []
    var choose: (AccountID) -> Void = { _ in }
    /// Closes the sheet it's in; `nil` for a page of its own.
    var close: (() -> Void)?

    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var pad = CashPad()
    /// The Mac's field, in place of the keys.
    @State private var text = ""
    @State private var date = CalendarDate.today()
    /// The latest one saved here, to undo.
    @State private var saved: CashPayment?
    @State private var error: String?
    @FocusState private var isFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                if let account = library.account(id), account.kind == .wallet, !account.isClosed {
                    content(account)
                } else {
                    ContentUnavailableView("This wallet isn’t here anymore", systemImage: "questionmark.folder")
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, layout.isWide ? layout.gutter : Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Paid in Cash")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            if let close {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: close)
                }
            } else {
                ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 480)
        #endif
        .sensoryFeedback(.success, trigger: saved) { $1 != nil }
    }

    @ViewBuilder
    private func content(_ account: Account) -> some View {
        let words = CashWords(currency: account.currency, locale: locale)
        Card {
            VStack(spacing: Metrics.xs) {
                typed(account)
                if let left = library.library.expectedBalance(ofWallet: id, on: .today()) {
                    AmountSentenceText(words.inWallet(left))
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .frame(maxWidth: .infinity)
            #if os(iOS)
            CashKeys { pad.press($0) }
            #endif
        }
        Card {
            FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
                ForEach(library.settings.visibleGroups) { group in
                    CategoryChip(category: group, tint: CategoryTint(group), isChosen: false) { save(for: group.id) }
                }
            }
            .disabled(!library.canEdit || amount == nil)
            .opacity(amount == nil ? 0.5 : 1)
        } header: {
            VStack(alignment: .leading, spacing: 2) {
                SectionHeader("What was it for?")
                Text(verbatim: "\(InputWords.tap) one and it’s saved.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
        if let saved, let category = saved.line.category {
            row(saved, library.settings.category(category), words)
        }
        if let error {
            Text(verbatim: error)
                .font(.app(.footnote))
                .foregroundStyle(Palette.critical)
                .fixedSize(horizontal: false, vertical: true)
        }
        CardRows {
            day
            if !wallets.isEmpty {
                PillPicker("From", selection: Binding { id } set: { choose($0) }, value: account.name,
                           isPersonal: true) {
                    ForEach(wallets) { Text(verbatim: $0.name).tag($0.id) }
                }
                .padding(.vertical, Metrics.s)
            }
        }
    }

    // MARK: The amount

    /// What's typed; `nil` for nothing yet.
    private var amount: Decimal? {
        #if os(iOS)
        let amount = pad.amount
        #else
        let amount = AmountInput.parse(text, locale: locale).value ?? 0
        #endif
        return amount > 0 ? amount : nil
    }

    @ViewBuilder
    private func typed(_ account: Account) -> some View {
        #if os(iOS)
        Text(verbatim: pad.text(locale: locale) + " " + AmountFormat.symbol(for: account.currency, locale: locale))
            .font(.app(.largeTitle).bold())
            .monospacedDigit()
            .foregroundStyle(amount == nil ? Palette.mutedInk : Palette.ink)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .privacySensitiveInFeedback()
            .accessibilityLabel("Amount")
            .accessibilityValue(AmountFormat.amount(pad.amount, currency: account.currency, precision: .cents,
                                                    locale: locale))
        #else
        OutlinedAmountField(title: "Amount", text: $text, currency: account.currency, isFocused: $isFocused)
            .onAppear { isFocused = true }
        #endif
    }

    private var day: some View {
        let days = CashPayment.days(from: id, in: library.library, today: .today())
        let selection = Binding<Date> { date.dateValue } set: { date = CalendarDate($0, in: .current) }
        return DatePicker("On", selection: selection, in: days.lowerBound.dateValue...days.upperBound.dateValue,
                          displayedComponents: .date)
            .personalControl()
            .font(.app(.body))
            .foregroundStyle(Palette.ink)
            .padding(.vertical, Metrics.s)
    }

    // MARK: Saving

    private func save(for category: CategoryID) {
        guard let amount else { return }
        change { saved = CashPayment(amount, for: category, from: id, on: date, today: .today(), library: &$0) }
        guard error == nil else { return }
        pad = CashPad()
        text = ""
    }

    private func row(_ payment: CashPayment, _ category: SpendingCategory, _ words: CashWords) -> some View {
        HStack(spacing: Metrics.s) {
            AmountSentenceText(words.paid(payment, for: category))
                .font(.app(.body))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback(!category.isBuiltIn)
            Spacer(minLength: Metrics.s)
            if payment.canUndo(in: library.library) {
                Button("Undo") {
                    change { payment.undo(in: &$0) }
                    if error == nil { saved = nil }
                }
                .buttonStyle(.bordered)
                .disabled(!library.canEdit)
            }
        }
        .onCard()
    }

    private func change(_ edit: (inout Library) -> Void) {
        do {
            error = nil
            try library.update(edit)
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

#if os(iOS)
/// The digits, the separator and a delete key.
private struct CashKeys: View {
    let press: (CashPad.Key) -> Void

    @Environment(\.locale) private var locale

    private static let keys: [CashPad.Key] = (1...9).map(CashPad.Key.digit) + [.separator, .digit(0), .delete]

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Metrics.s), count: 3),
                  spacing: Metrics.s) {
            ForEach(Self.keys, id: \.self) { key in
                Button { press(key) } label: {
                    label(key)
                        .font(.app(.title2).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Palette.page, in: RoundedRectangle(cornerRadius: Metrics.tileRadius,
                                                                     style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
    }

    @ViewBuilder
    private func label(_ key: CashPad.Key) -> some View {
        switch key {
        case .digit(let digit): Text(verbatim: String(digit))
        case .separator: Text(verbatim: locale.decimalSeparator ?? ".").accessibilityLabel("Decimal separator")
        case .delete: Image(systemName: "delete.backward").accessibilityLabel("Delete")
        }
    }
}
#endif

#Preview("Paid in cash") {
    NavigationStack { CashPaymentScreen(id: PreviewLibrary.wallet) }
        .previewEnvironment(PreviewLibrary.withWallet)
}
