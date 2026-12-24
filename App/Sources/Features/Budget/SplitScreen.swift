import Model
import SwiftUI
import Tracker

/// Splitting a transaction over two categories (UI.md, "Splitting a
/// transaction"), for a shop that sells more than one thing.
struct SplitScreen: View {
    let key: BankLineKey

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(\.pageLayout) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let line = library.library.line(key), let account = library.library.accounts[key.account],
                   line.amount != 0, !line.isRemoved {
                    SplitEditor(line: line, currency: account.currency,
                                draft: SplitDraft(line, month: budgets.month(key.date.yearMonth),
                                                  settings: library.settings))
                } else {
                    Text("This transaction isn’t here anymore.")
                        .font(.app(.headline))
                        .foregroundStyle(Palette.ink)
                        .calmCard()
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Split It")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }
}

private struct SplitEditor: View {
    let line: BankLine
    let currency: CurrencyCode

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.hidesPersonalData) private var hidesPersonalData
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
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
        title
            .onAppear { fill() }
            .onChange(of: text) { _, text in draft.amount = AmountInput.parse(text, locale: locale).value }
        blocks
        VStack(alignment: .leading, spacing: Metrics.l) {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                LineOrStack(Text("First part").accessibilityHidden(true),
                            OutlinedAmountField(title: "First part", text: $text, currency: currency,
                                                isFocused: $isFocused),
                            spread: true)
                Slider(value: dragged, in: dial.range) { Text("First part") }
                    .labelsHidden()
                    .tint(Calm.link)
                    // The field above says and takes the same amount.
                    .accessibilityHidden(true)
            }
            picker("First part is for", $draft.first)
            picker("The rest is for", $draft.second)
        }
        .font(.app(.body))
        .foregroundStyle(Palette.ink)
        .calmCard()
        .disabled(!library.canEdit)
        if let problem = error ?? draft.problem ?? draft.note {
            Text(verbatim: problem)
                .font(.app(.callout))
                .foregroundStyle(error == nil ? Palette.secondaryInk : Palette.critical)
                .fixedSize(horizontal: false, vertical: true)
        }
        buttons
    }

    private var title: some View {
        let amount = AmountFormat.amount(abs(line.amount), currency: currency, precision: .cents, locale: locale)
        let name = TransactionWords.title(of: line, in: library.library.accounts)
        return AmountSentenceText("\(name) was \(amount: amount)")
            .font(.app(.title2).bold())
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

    /// As wide as their amounts, or the same while amounts are hidden.
    @ViewBuilder
    private var blocks: some View {
        if dynamicTypeSize.isAccessibilitySize {
            VStack(spacing: 6) {
                block(draft.first, draft.amount)
                block(draft.second, draft.rest)
            }
        } else {
            let isEven = redactionReasons.hidesAmounts || hidesPersonalData
            GeometryReader { proxy in
                let width = max(0, proxy.size.width - 6)
                HStack(spacing: 6) {
                    block(draft.first, draft.amount).frame(width: width * (isEven ? 0.5 : draft.share))
                    block(draft.second, draft.rest)
                }
            }
            .frame(height: 190)
            .animation(reduceMotion ? nil : .snappy, value: draft.share)
        }
    }

    private func block(_ id: CategoryID, _ amount: Decimal?) -> some View {
        let category = library.settings.category(id)
        let tint = BlockTint(library.settings.category(library.settings.group(of: id)))
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: category.effectiveEmoji)
                .font(.app(.largeTitle))
                .accessibilityHidden(true)
            Spacer(minLength: Metrics.s)
            Text(verbatim: category.name)
                .font(.app(.callout).weight(.semibold))
                .lineLimit(2)
                .privacySensitiveInFeedback(!category.isBuiltIn)
            AmountText(max(0, amount ?? 0), currency: currency, precision: .cents, tabular: false)
                .font(.app(.title).bold())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .foregroundStyle(tint.ink)
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .background(tint.surface, in: RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous))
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
        .frame(minHeight: Calm.touchTarget)
    }

    private func option(_ category: SpendingCategory) -> some View {
        Text(verbatim: "\(category.effectiveEmoji) \(category.name)").tag(category.id)
    }

    // MARK: Saving

    private var buttons: some View {
        HStack(spacing: Metrics.s) {
            Button("Split It") {
                if let parts = draft.parts { save(parts) }
            }
            .buttonStyle(.calm(.main))
            .disabled(draft.parts == nil || draft.parts == line.countedParts)
            Spacer(minLength: Metrics.s)
            if !line.countedParts.isEmpty {
                Button("Don’t Split It") { save([]) }
                    .buttonStyle(.calm(.quiet))
            }
        }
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
