import Model
import SwiftUI
import Tracker

/// Counting what's left in a wallet (UI.md, "Counting your cash"): what's
/// gone since the last count was spent, spread over what it's usually for.
struct CashCountScreen: View {
    let id: AccountID

    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let account = library.account(id), account.kind == .wallet, !account.isClosed {
                    CashCountEditor(account: account, count: CashCount(id, on: .today(), library: library.library))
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
        .navigationTitle("Count Your Cash")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }
}

private struct CashCountEditor: View {
    let account: Account

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons
    @FocusState private var isFocused: Bool
    @State private var count: CashCount
    /// As it was when a slider was taken hold of, so that dragging it back
    /// gives the others back what they had.
    @State private var held: CashCount?
    @State private var text = ""
    @State private var error: String?
    /// Whether it's saved, and the page is closing.
    @State private var isDone = false

    init(account: Account, count: CashCount) {
        self.account = account
        _count = State(initialValue: count)
    }

    private var words: CashWords { CashWords(currency: account.currency, locale: locale) }

    var body: some View {
        header
            .onAppear {
                if text.isEmpty { text = AmountInput.text(for: count.counted ?? 0, locale: locale) }
            }
            .onChange(of: text) { _, text in count.count(AmountInput.parse(text, locale: locale).value) }
            .onChange(of: library.revision) {
                if !isDone { count = count.renewed(in: library.library) }
            }
        amount
        if let spent = words.spent(count) {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                AmountSentenceText(spent)
                    .font(.app(.title2).bold())
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                if let note = words.note(count) {
                    AmountSentenceText(note)
                        .font(.app(.callout))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        if count.missing > 0 { parts }
        if let error {
            Text(verbatim: error)
                .font(.app(.callout))
                .foregroundStyle(Palette.critical)
                .fixedSize(horizontal: false, vertical: true)
        }
        Button { save() } label: { Text("Looks Right").frame(maxWidth: .infinity) }
            .buttonStyle(.calm(.main))
            .disabled(!library.canEdit || (count.counted ?? -1) < 0)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            Text("How much cash is left in your wallet?")
                .font(.app(.title2).bold())
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if let since = words.since(count) {
                AmountSentenceText(since)
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: What's left

    private var amount: some View {
        // Up to what should be there, and at least to 100.
        let dial = SplitDial(total: max(count.expected ?? 0, 100))
        return VStack(alignment: .leading, spacing: Metrics.xs) {
            LineOrStack(Text("Left").accessibilityHidden(true),
                        OutlinedAmountField(title: "Left", text: $text, currency: account.currency,
                                            isFocused: $isFocused),
                        spread: true)
            Slider(value: Binding { dial.position(of: count.counted) } set: {
                isFocused = false
                text = AmountInput.text(for: dial.amount(at: $0), locale: locale)
            }, in: dial.range) { Text("Left") }
                .labelsHidden()
                .tint(BlockTint(AccountsHomeWords.color(account.kind)).solid)
                // The field above says and takes the same amount.
                .accessibilityHidden(true)
        }
        .font(.app(.body))
        .foregroundStyle(Palette.ink)
        .calmCard()
        .disabled(!library.canEdit)
    }

    // MARK: What it was for

    private var parts: some View {
        VStack(alignment: .leading, spacing: Metrics.l) {
            ForEach(count.parts) { part($0) }
            if count.notSorted > 0 {
                row("Not sorted", emoji: "❔", tint: .neutral, amount: count.notSorted)
                    .accessibilityElement(children: .combine)
            }
            Menu("Add a Category") {
                ForEach(others) { category in
                    Button { count.add(category.id) } label: {
                        Text(verbatim: "\(category.effectiveEmoji) \(category.name)")
                    }
                }
            }
            .personalControl()
            .font(.app(.callout))
            .tint(Calm.link)
            .frame(minHeight: Calm.touchTarget)
        }
        .calmCard()
        .disabled(!library.canEdit)
    }

    private var others: [SpendingCategory] {
        library.settings.visibleGroups.filter { group in !count.parts.contains { $0.category == group.id } }
    }

    private func part(_ part: CashCount.Part) -> some View {
        let settings = library.settings
        let category = settings.category(part.category)
        let tint = BlockTint(settings.category(settings.group(of: part.category)))
        return VStack(alignment: .leading, spacing: Metrics.xs) {
            row(category.name, emoji: category.effectiveEmoji, tint: tint, amount: part.amount)
                .privacySensitiveInFeedback(!category.isBuiltIn)
            // Where a slider stands would say what's hidden.
            if !redactionReasons.hidesAmounts {
                let dial = SplitDial(total: count.missing)
                Slider(value: Binding { dial.position(of: part.amount) } set: {
                    set(dial.amount(at: $0), for: part.category)
                }, in: dial.range) {
                    Text(verbatim: category.name)
                } onEditingChanged: { isHeld in
                    held = isHeld ? count : nil
                }
                .labelsHidden()
                .tint(tint.solid)
                .accessibilityValue(AmountFormat.amount(part.amount, currency: account.currency, locale: locale))
                .privacySensitiveInFeedback()
            }
        }
    }

    private func set(_ amount: Decimal, for category: CategoryID) {
        var next = held ?? count
        next.set(amount, for: category)
        count = next
    }

    private func row(_ title: String, emoji: String, tint: BlockTint, amount: Decimal) -> some View {
        let isWhole = amount == amount.rounded(scale: 0)
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: emoji, tint: tint)
            Text(verbatim: title)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            AmountText(amount, currency: account.currency, precision: isWhole ? .whole : .cents)
        }
        .font(.app(.body).weight(.semibold))
        .foregroundStyle(Palette.ink)
    }

    private func save() {
        do {
            isDone = true
            try library.update { count.save(to: &$0) }
            dismiss()
        } catch {
            isDone = false
            self.error = LibraryStore.describe(error)
        }
    }
}

#Preview("Counting your cash") {
    NavigationStack { CashCountScreen(id: PreviewLibrary.wallet) }
        .previewEnvironment(PreviewLibrary.withWallet)
}
