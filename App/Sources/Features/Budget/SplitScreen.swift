import Model
import SwiftUI
import Tracker

/// Splitting a transaction over two categories (UI.md, "Splitting a
/// transaction"), for a shop that sells more than one thing.
struct SplitScreen: View {
    let key: BankLineKey

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                if let line = library.library.line(key), let account = library.library.accounts[key.account],
                   line.amount != 0, !line.isRemoved {
                    SplitEditor(line: line, currency: account.currency,
                                draft: SplitDraft(line, month: budgets.month(key.date.yearMonth),
                                                  settings: library.settings))
                } else {
                    Card { Text("This transaction isn’t here anymore.").foregroundStyle(Palette.secondaryInk) }
                }
            }
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle("Split")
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
}

private struct SplitEditor: View {
    let line: BankLine
    let currency: CurrencyCode

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @FocusState private var isFocused: Bool
    @State private var draft: SplitDraft
    @State private var text = ""
    @State private var error: String?

    init(line: BankLine, currency: CurrencyCode, draft: SplitDraft) {
        self.line = line
        self.currency = currency
        _draft = State(initialValue: draft)
    }

    private var dial: SplitDial { SplitDial(total: draft.total) }

    var body: some View {
        Card {
            title
            BudgetStrip(pieces: pieces, whole: draft.total)
            part(draft.first, draft.amount)
            Divider()
            part(draft.second, draft.rest)
        }
        .onAppear { fill() }
        .onChange(of: text) { _, text in draft.amount = AmountInput.parse(text, locale: locale).value }
        Card {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                LineOrStack(Text("First part").accessibilityHidden(true),
                            OutlinedAmountField(title: "First part", text: $text, currency: currency,
                                                isFocused: $isFocused),
                            spread: true)
                Slider(value: dragged, in: dial.range) { Text("First part") }
                    .labelsHidden()
                    .tint(Palette.accent)
                    // The field above says and takes the same amount.
                    .accessibilityHidden(true)
            }
            picker("First part is for", $draft.first)
            Divider()
            picker("The rest is for", $draft.second)
        }
        .foregroundStyle(Palette.ink)
        .disabled(!library.canEdit)
        if let problem = error ?? draft.problem ?? draft.note {
            Text(verbatim: problem)
                .font(.app(.footnote))
                .foregroundStyle(error == nil ? Palette.secondaryInk : Palette.critical)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, Metrics.l)
        }
        buttons
    }

    private var title: some View {
        let amount = AmountFormat.amount(abs(line.amount), currency: currency, precision: .cents, locale: locale)
        let name = TransactionWords.title(of: line, in: library.library.accounts)
        return AmountSentenceText("\(name) was \(amount: amount)")
            .font(.app(.headline))
            .foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .privacySensitiveInFeedback()
            .accessibilityAddTraits(.isHeader)
    }

    private func fill() {
        guard text.isEmpty, let amount = draft.amount else { return }
        text = AmountInput.text(for: amount, locale: locale)
    }

    // MARK: The two parts

    private var pieces: [BudgetStrip.Piece] {
        let first = tint(draft.first), second = tint(draft.second)
        return [
            BudgetStrip.Piece(id: "first", amount: draft.amount ?? 0, color: first.accent),
            // Both can go into the same color.
            BudgetStrip.Piece(id: "second", amount: draft.rest ?? 0,
                              color: first == second ? second.accent.opacity(0.5) : second.accent),
        ]
    }

    private func tint(_ id: CategoryID) -> CategoryTint {
        CategoryTint(library.settings.category(library.settings.group(of: id)))
    }

    private func part(_ id: CategoryID, _ amount: Decimal?) -> some View {
        let category = library.settings.category(id)
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: category.effectiveEmoji, tint: tint(id))
            Text(verbatim: category.name)
                .font(.app(.subheadline).weight(.semibold))
                .privacySensitiveInFeedback(!category.isBuiltIn)
            Spacer(minLength: Metrics.s)
            AmountText(max(0, amount ?? 0), currency: currency, precision: .cents)
        }
        .foregroundStyle(Palette.ink)
        .accessibilityElement(children: .combine)
    }

    private var dragged: Binding<Double> {
        Binding { dial.position(of: draft.amount) } set: {
            isFocused = false
            text = AmountInput.text(for: dial.amount(at: $0), locale: locale)
        }
    }

    /// Every group, each with its categories.
    private func picker(_ title: String, _ selection: Binding<CategoryID>) -> some View {
        let settings = library.settings
        let chosen = settings.category(selection.wrappedValue)
        return PillPicker(title, selection: selection, value: chosen.name, isPersonal: !chosen.isBuiltIn) {
            ForEach(MonthLineEdit.categories(settings, keeping: settings.group(of: chosen.id))) { group in
                Section {
                    option(group)
                    ForEach(settings.categories(in: group.id).filter { !$0.isHidden || $0.id == chosen.id }) {
                        option($0)
                    }
                }
            }
        }
        .frame(minHeight: Metrics.touchTarget)
    }

    private func option(_ category: SpendingCategory) -> some View {
        Text(verbatim: "\(category.effectiveEmoji) \(category.name)").tag(category.id)
    }

    // MARK: Saving

    private var buttons: some View {
        HStack(spacing: Metrics.s) {
            if !line.countedParts.isEmpty {
                Button { save([]) } label: { Text("Don’t Split It").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
            }
            Button {
                if let parts = draft.parts { save(parts) }
            } label: {
                Text("Split It").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(draft.parts == nil || draft.parts == line.countedParts)
        }
        .controlSize(.large)
        .disabled(!library.canEdit)
    }

    /// Saves the parts, or none for the whole in its largest one's category.
    private func save(_ parts: [LinePart]) {
        var edit = MonthLineEdit(line)
        edit.statementClass = .spending
        edit.parts = parts
        let month = line.date.yearMonth
        do {
            try library.update {
                edit.apply(to: line, after: month.previous.lastDay, through: month.lastDay, library: &$0)
            }
            dismiss()
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

#Preview("Splitting a transaction") {
    let library = PreviewLibrary.library
    let line = library.months["2026-09"]?.lines.first { $0.text == "Amazon EU" }
    NavigationStack {
        if let line { SplitScreen(key: line.key) }
    }
    .previewEnvironment()
}
