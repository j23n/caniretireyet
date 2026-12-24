import Model
import SwiftUI
import Tracker

/// What's paid every month and once a year (UI.md, "Paid every month"),
/// found in the bank lines.
struct RegularPaymentsScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons

    private var words: RegularPaymentWords {
        RegularPaymentWords(settings: library.settings, currency: library.baseCurrency, locale: locale)
    }

    var body: some View {
        let payments = budgets.regularPayments
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if payments.isEmpty {
                    Text("Nothing is paid regularly yet. It takes three months of transactions to see it.")
                        .font(.app(.headline))
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .calmCard()
                } else {
                    header(payments)
                    if !payments.monthly.isEmpty {
                        BlockMap(blocks: payments.monthly.map(block), height: 290) { block in
                            if let payment = payments.monthly.first(where: { id($0) == block.id }) { open(payment) }
                        }
                        list(payments.monthly)
                    }
                    if !payments.yearly.isEmpty { yearly(payments) }
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Regular Payments")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }

    private func header(_ payments: RegularPayments) -> some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            Text(verbatim: RegularPaymentWords.title(payments))
                .font(.app(.largeTitle).bold())
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            AmountSentenceText(words.summary(payments))
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: The blocks

    private func id(_ payment: RegularPayment) -> String { "\(payment.id.account)|\(payment.id.date)|\(payment.id.id)" }

    private func tint(_ payment: RegularPayment) -> BlockTint { words.group(payment).map(BlockTint.init) ?? .neutral }

    private func block(_ payment: RegularPayment) -> Block {
        Block(id: id(payment), name: payment.name, emoji: words.emoji(payment), tint: tint(payment),
              area: payment.amount.doubleValue, value: .amount(payment.amount), isPersonal: true)
    }

    /// The latest one, whose page has the others.
    private func open(_ payment: RegularPayment) {
        navigation.budgetPath.append(BudgetPage.transaction(payment.last.line.key))
    }

    // MARK: The lists

    @ViewBuilder
    private func yearly(_ payments: RegularPayments) -> some View {
        if !payments.monthly.isEmpty {
            LineOrStack(Text("Once a year").font(.app(.title2).bold()).accessibilityAddTraits(.isHeader),
                        AmountSentenceText(words.perYear(payments)).font(.app(.callout)), spread: true)
                .foregroundStyle(Palette.ink)
        }
        list(payments.yearly)
    }

    /// The largest first, or by name while amounts are hidden, since an
    /// order by them gives them away.
    private func list(_ payments: [RegularPayment]) -> some View {
        let shown = redactionReasons.hidesAmounts ? payments.sorted { ($0.name, $0.id) < ($1.name, $1.id) } : payments
        return VStack(alignment: .leading, spacing: Metrics.xs) {
            ForEach(shown) { payment in
                Button { open(payment) } label: { row(payment) }
                    .buttonStyle(.plain)
            }
        }
        .calmCard()
        .privacySensitiveInFeedback()
    }

    private func row(_ payment: RegularPayment) -> some View {
        HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: words.emoji(payment), tint: tint(payment))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: payment.name)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                AmountSentenceText(words.detail(payment))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            AmountText(payment.amount, currency: library.baseCurrency)
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Palette.ink)
        }
        .padding(.vertical, Metrics.s)
        .frame(minHeight: Calm.touchTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

#Preview("Regular payments") {
    NavigationStack { RegularPaymentsScreen() }.previewEnvironment(PreviewLibrary.us)
}
