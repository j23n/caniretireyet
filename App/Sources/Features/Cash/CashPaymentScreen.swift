import Model
import SwiftUI
import Tracker

/// Something paid in cash (UI.md, "Paid in cash"): the amount, then what it
/// was for, which saves it.
struct CashPaymentScreen: View {
    let id: AccountID
    /// Closes the sheet it's in; `nil` for a page of its own.
    var close: (() -> Void)?

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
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
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let account = library.account(id), account.kind == .wallet, !account.isClosed {
                    content(account)
                } else {
                    ContentUnavailableView("This wallet isn’t here anymore", systemImage: "questionmark.folder")
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Paid in Cash")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
        .sensoryFeedback(.success, trigger: saved) { $1 != nil }
    }

    @ViewBuilder
    private func content(_ account: Account) -> some View {
        let words = CashWords(currency: account.currency, locale: locale)
        VStack(spacing: Metrics.xs) {
            typed(account)
            if let left = library.library.expectedBalance(ofWallet: id, on: .today()) {
                AmountSentenceText(words.inWallet(left))
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
        .frame(maxWidth: .infinity)
        if let saved, let category = saved.line.category {
            row(saved, library.settings.category(category), words)
        }
        GroupTiles(groups: library.settings.visibleGroups) { save(for: $0) }
            .disabled(!library.canEdit || amount == nil)
        #if os(iOS)
        CashKeys { pad.press($0) }
        #endif
        Text("Tap what it was for and it’s saved.")
            .font(.app(.callout))
            .foregroundStyle(Palette.secondaryInk)
            .frame(maxWidth: .infinity)
        day
        if let error {
            Text(verbatim: error)
                .font(.app(.callout))
                .foregroundStyle(Palette.critical)
                .fixedSize(horizontal: false, vertical: true)
        }
        Button {
            if let close { close() } else { dismiss() }
        } label: { Text("Done").frame(maxWidth: .infinity) }
            .buttonStyle(.calm(.quiet))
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

    /// From the day after the wallet's first count: before it, nothing says
    /// what was in it.
    private var day: some View {
        let today = CalendarDate.today()
        let first = library.library.valuations(for: id).first.map { min($0.date.adding(days: 1), today) } ?? today
        let selection = Binding<Date> { date.dateValue } set: { date = CalendarDate($0, in: .current) }
        return DatePicker("On", selection: selection, in: first.dateValue...today.dateValue,
                          displayedComponents: .date)
            .personalControl()
            .font(.app(.body))
            .frame(minHeight: Calm.touchTarget)
            .calmCard()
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
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback(!category.isBuiltIn)
            Spacer(minLength: Metrics.s)
            if payment.canUndo(in: library.library) {
                Button("Undo") {
                    change { payment.undo(in: &$0) }
                    if error == nil { saved = nil }
                }
                .buttonStyle(.calm(.quiet))
                .disabled(!library.canEdit)
            }
        }
        .calmCard()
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
                        .background(Calm.quiet, in: RoundedRectangle(cornerRadius: Calm.blockRadius,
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
