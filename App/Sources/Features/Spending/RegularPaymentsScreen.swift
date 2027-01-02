import Model
import SwiftUI
import Tracker

/// What's paid every month and once a year (UI.md, "Regular payments"),
/// found in the bank's transactions. One opens its latest transaction.
struct RegularPaymentsScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(SpendingStore.self) private var spendingStore
    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.dismiss) private var dismiss

    private var words: RegularPaymentWords {
        RegularPaymentWords(settings: library.settings, currency: library.baseCurrency, locale: locale)
    }

    var body: some View {
        let payments = spendingStore.regularPayments
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                if payments.isEmpty {
                    Card {
                        Text("Nothing is paid regularly yet. It takes three months of transactions to see it.")
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else {
                    if !payments.monthly.isEmpty {
                        list("Every month", total: "\(amount: total(payments.perMonth)) a month", payments.monthly)
                    }
                    if !payments.yearly.isEmpty {
                        list("Once a year", total: words.perYear(payments), payments.yearly)
                    }
                    Text("Found in your bank’s transactions: the same amount, or nearly, at a steady interval.")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Metrics.l)
                }
            }
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle("Regular Payments")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Done") { dismiss() }
            }
        }
        .navigationDestination(for: BankLineKey.self) { BankLineScreen(key: $0) }
    }

    private func total(_ amount: Decimal) -> String {
        AmountFormat.amount(amount, currency: library.baseCurrency, locale: locale)
    }

    /// The largest first, or by name while amounts are hidden, since an
    /// order by them gives them away.
    private func list(_ title: String, total: AmountSentence, _ payments: [RegularPayment]) -> some View {
        let shown = redactionReasons.hidesAmounts ? payments.sorted { ($0.name, $0.id) < ($1.name, $1.id) } : payments
        return Card {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(shown) { payment in
                    if payment.id != shown.first?.id { Divider() }
                    NavigationLink(value: payment.last.line.key) { row(payment) }
                        .buttonStyle(.plain)
                }
            }
            .privacySensitiveInFeedback()
        } header: {
            SectionHeader(title) {
                AmountSentenceText(total)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
    }

    private func row(_ payment: RegularPayment) -> some View {
        HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: words.emoji(payment), tint: words.group(payment).map(CategoryTint.init) ?? .neutral)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: payment.name)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                AmountSentenceText(words.detail(payment))
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            AmountText(payment.amount, currency: library.baseCurrency)
                .font(.app(.subheadline))
                .foregroundStyle(Palette.ink)
            RowChevron()
        }
        .padding(.vertical, Metrics.s)
        .frame(minHeight: Metrics.touchTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#Preview("Regular payments") {
    NavigationStack { RegularPaymentsScreen() }.previewEnvironment(PreviewLibrary.us)
}
