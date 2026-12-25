import Model
import SwiftUI
import Tracker

/// All of an account's transactions, or every account's together, to search
/// (UI.md, "Searching transactions"): how many there are and what they add
/// up to, and each by its day, newest first.
struct AccountTransactionsScreen: View {
    /// `nil` for every account's.
    let id: AccountID?

    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var search = ""
    /// All of them, worked out once and not at every letter of a search.
    @State private var all: [BudgetLine]?
    /// How many are listed; *Show More* lists as many again.
    @State private var shownCount = Self.page

    private static let page = 50

    var body: some View {
        let words = TransactionWords(settings: library.settings, accounts: library.library.accounts, locale: locale)
        let lines = words.found(search, in: all ?? [])
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                if !lines.isEmpty {
                    summary(lines)
                    // A long list, drawn as it's scrolled to.
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(lines.prefix(shownCount)) { line in
                            if line.id != lines.first?.id { Divider() }
                            NavigationLink(value: line.id) {
                                AccountLineRow(line: line, words: words, currency: currency(of: line),
                                               namesAccount: id == nil)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, Metrics.l)
                    .cardSurface()
                    if let more = words.more(lines, after: shownCount) { rest(more) }
                } else if all != nil {
                    ContentUnavailableView(search.isEmpty ? "No transactions yet" : "Nothing found",
                                           systemImage: "magnifyingglass")
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .searchable(text: $search, prompt: "Shop, note or category")
        .onChange(of: search) { shownCount = Self.page }
        .task(id: library.revision) {
            all = id.map { library.valuator.lines(of: $0, in: library.library) }
                ?? library.valuator.lines(in: library.library)
        }
        .navigationDestination(for: BankLineKey.self) { BankLineScreen(key: $0) }
        .personalNavigationTitle(id.flatMap { library.account($0)?.name } ?? "Transactions", hidden: "Transactions")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }

    private func currency(of line: BudgetLine) -> CurrencyCode {
        library.account(line.line.account)?.currency ?? library.baseCurrency
    }

    /// What they add up to only when they're all in one currency.
    private func summary(_ lines: [BudgetLine]) -> some View {
        let currencies = Set(lines.map { currency(of: $0) })
        return LineOrStack(Text(verbatim: Wording.count(lines.count, "transaction"))
            .foregroundStyle(Palette.secondaryInk), Group {
                if currencies.count == 1, let currency = currencies.first {
                    AmountText(lines.reduce(0) { $0 + $1.line.amount }, currency: currency, precision: .cents,
                               signed: true)
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.ink)
                }
            }, spread: true)
            .font(.app(.footnote))
            .padding(.horizontal, Metrics.xs)
            .accessibilityElement(children: .combine)
    }

    private func rest(_ text: String) -> some View {
        VStack(spacing: Metrics.s) {
            Text(verbatim: text)
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback()
            Button("Show More") { shownCount += Self.page }
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
    }
}

/// A transaction: its category's emoji, the bank's text, its day and
/// category, or its account, and what came in or went out.
struct AccountLineRow: View {
    let line: BudgetLine
    let words: TransactionWords
    let currency: CurrencyCode
    /// Whether it names its account and not its category.
    var namesAccount = false

    private var detail: String {
        let account = namesAccount ? words.accounts[line.line.account]?.name : nil
        return "\(AmountFormat.mediumDate(line.line.date, locale: words.locale)) · \(account ?? words.detail(line))"
    }

    var body: some View {
        HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: words.emoji(line.kind), tint: words.group(line.kind).map { CategoryTint($0) } ?? .neutral)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: TransactionWords.title(of: line.line, in: words.accounts))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                Text(verbatim: detail)
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .multilineTextAlignment(.leading)
            Spacer(minLength: Metrics.s)
            AmountText(line.line.amount, currency: currency, precision: .cents, signed: true)
                .font(.app(.subheadline))
                .foregroundStyle(Palette.ink)
        }
        .padding(.vertical, Metrics.s)
        .frame(minHeight: Metrics.touchTarget)
        .contentShape(Rectangle())
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
    }
}

#Preview("An account's transactions") {
    NavigationStack { AccountTransactionsScreen(id: "conto-fineco").appDestinations() }.previewEnvironment()
}
