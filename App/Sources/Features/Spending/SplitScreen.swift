import Model
import SwiftUI
import Tracker

/// Splitting a transaction over several categories (UI.md, "Splitting a
/// transaction"), for a shop that sells more than one thing.
struct SplitScreen: View {
    let key: BankLineKey
    /// What the first part is for at first, when it isn't the line's own.
    var category: CategoryID?
    /// Saves the split and leaves the page; without one, it's saved here.
    var save: ((MonthLineEdit) throws -> Void)?

    @Environment(LibraryStore.self) private var library
    @Environment(SpendingStore.self) private var spendingStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                if let line = library.library.line(key), let account = library.library.accounts[key.account],
                   line.amount != 0, !line.isRemoved {
                    SplitEditor(line: line, currency: account.currency,
                                draft: SplitDraft(line, category: category,
                                                  month: spendingStore.month(key.date.yearMonth),
                                                  settings: library.settings),
                                save: save)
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
    }
}

private struct SplitEditor: View {
    let line: BankLine
    let currency: CurrencyCode
    let save: ((MonthLineEdit) throws -> Void)?

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @FocusState private var focused: SplitDraft.Part.ID?
    @State private var draft: SplitDraft
    /// What's typed for each part.
    @State private var texts: [SplitDraft.Part.ID: String] = [:]
    @State private var error: String?

    init(line: BankLine, currency: CurrencyCode, draft: SplitDraft, save: ((MonthLineEdit) throws -> Void)?) {
        self.line = line
        self.currency = currency
        self.save = save
        _draft = State(initialValue: draft)
    }

    var body: some View {
        title
        CategoryStrip(pieces: pieces, whole: abs(draft.total))
        Card {
            VStack(spacing: Metrics.s) {
                ForEach($draft.typed) { $part in
                    partRow($part)
                    Divider()
                }
                restRow
            }
        }
        .foregroundStyle(Palette.ink)
        .disabled(!library.canEdit)
        .onAppear(perform: fill)
        LineOrStack(
            Button { draft.add(library.settings) } label: { Label("Add a Part", systemImage: "plus") }
                .textButtonStyle()
                .frame(minHeight: Metrics.touchTarget)
                .disabled(!library.canEdit),
            Text("The last one takes the rest.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk),
            spread: true)
        if let problem = error ?? draft.problem {
            Text(verbatim: problem)
                .font(.app(.footnote))
                .foregroundStyle(Palette.critical)
                .fixedSize(horizontal: false, vertical: true)
        }
        buttons
    }

    private var title: some View {
        LineOrStack(
            Text(verbatim: TransactionWords.title(of: line, in: library.library.accounts))
                .font(.app(.headline))
                .fixedSize(horizontal: false, vertical: true),
            AmountText(abs(line.amount), currency: currency, precision: .cents)
                .font(.app(.title3).bold()),
            spread: true)
            .foregroundStyle(Palette.ink)
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
    }

    /// Shows the amounts of a line that's split already.
    private func fill() {
        for part in draft.typed where texts[part.id] == nil {
            texts[part.id] = part.amount.map { AmountInput.text(for: $0, locale: locale) }
        }
    }

    // MARK: The parts

    private var pieces: [CategoryStrip.Piece] {
        let parts = draft.typed.map { (category: $0.category, amount: $0.amount ?? 0) }
            + [(category: draft.restCategory, amount: max(0, draft.rest))]
        var used: Set<CategoryColor> = []
        return parts.enumerated().map { index, part in
            let group = library.settings.category(library.settings.group(of: part.category))
            let accent = CategoryTint(group).accent
            // Two parts can have the same color.
            let isNew = used.insert(group.effectiveColor).inserted
            return CategoryStrip.Piece(id: String(index), amount: part.amount,
                                     color: isNew ? accent : accent.opacity(0.5))
        }
    }

    private func partRow(_ part: Binding<SplitDraft.Part>) -> some View {
        let id = part.wrappedValue.id
        let number = (draft.typed.firstIndex { $0.id == id } ?? 0) + 1
        return HStack(spacing: Metrics.s) {
            picker("Part \(number) is for", part.category)
            Spacer(minLength: 0)
            PartAmountField(title: "Amount of part \(number)", text: text(id), currency: currency, id: id,
                            focused: $focused)
            if draft.typed.count > 1 {
                Button {
                    draft.remove(id)
                    texts[id] = nil
                } label: {
                    Image(systemName: "minus")
                        .fontWeight(.bold)
                        .foregroundStyle(Palette.critical)
                        .frame(width: PartAmountField.removeWidth, height: Metrics.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "Remove part \(number)"))
            }
        }
    }

    private var restRow: some View {
        HStack(spacing: Metrics.s) {
            picker("The rest is for", $draft.restCategory)
            Spacer(minLength: 0)
            AmountText(draft.rest, currency: currency, precision: .cents)
                .foregroundStyle(draft.rest > 0 ? Palette.ink : Palette.critical)
                // As high as the fields above it (`typedFieldOutline`).
                .padding(.horizontal, Metrics.s)
                .padding(.vertical, 6)
                .frame(width: PartAmountField.width, alignment: .trailing)
                .background(Palette.gridline.opacity(0.5),
                            in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityLabel("The rest")
            if draft.typed.count > 1 {
                Color.clear.frame(width: PartAmountField.removeWidth, height: 1).accessibilityHidden(true)
            }
        }
    }

    private func text(_ id: SplitDraft.Part.ID) -> Binding<String> {
        Binding { texts[id] ?? "" } set: { text in
            texts[id] = text
            guard let index = draft.typed.firstIndex(where: { $0.id == id }) else { return }
            draft.typed[index].amount = AmountInput.parse(text, locale: locale).value
        }
    }

    /// Every group, each with its categories.
    private func picker(_ title: String, _ selection: Binding<CategoryID>) -> some View {
        let settings = library.settings
        let chosen = settings.category(selection.wrappedValue)
        return PillPicker(title, selection: selection, value: "\(chosen.effectiveEmoji) \(chosen.name)",
                          showsTitle: false, isPersonal: !chosen.isBuiltIn) {
            ForEach(MonthLineEdit.categories(settings, keeping: settings.group(of: chosen.id))) { group in
                Section {
                    option(group)
                    ForEach(settings.categories(in: group.id).filter { !$0.isHidden || $0.id == chosen.id }) {
                        option($0)
                    }
                }
            }
        }
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityValue(Text(verbatim: chosen.name))
        .frame(minHeight: Metrics.touchTarget)
    }

    private func option(_ category: SpendingCategory) -> some View {
        Text(verbatim: "\(category.effectiveEmoji) \(category.name)").tag(category.id)
    }

    // MARK: Saving

    private var buttons: some View {
        VStack(spacing: Metrics.s) {
            Button {
                if let parts = draft.parts { split(into: parts) }
            } label: {
                Text(verbatim: "Split \(draft.ways) Ways").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .disabled(draft.parts == nil || draft.parts == line.countedParts)
            if !line.countedParts.isEmpty {
                Button { split(into: []) } label: { Text("Don’t Split It").frame(maxWidth: .infinity) }
                    .buttonStyle(.bordered)
            }
        }
        .controlSize(.large)
        .disabled(!library.canEdit)
    }

    /// Saves the parts, or none for the whole in its largest one's category.
    private func split(into parts: [LinePart]) {
        var edit = MonthLineEdit(line)
        edit.statementClass = .spending
        edit.parts = parts
        let month = line.date.yearMonth
        do {
            if let save {
                try save(edit)
            } else {
                try library.update {
                    edit.apply(to: line, after: month.previous.lastDay, through: month.lastDay, library: &$0)
                }
                dismiss()
            }
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

/// The amount typed for one part.
private struct PartAmountField: View {
    let title: String
    @Binding var text: String
    let currency: CurrencyCode
    let id: SplitDraft.Part.ID
    var focused: FocusState<SplitDraft.Part.ID?>.Binding

    @Environment(\.locale) private var locale

    static let width: CGFloat = 116
    static let removeWidth: CGFloat = 32

    var body: some View {
        HStack(spacing: Metrics.xs) {
            Text(verbatim: AmountFormat.symbol(for: currency, locale: locale))
                .foregroundStyle(Palette.secondaryInk)
            TextField(title, text: $text, prompt: Text(verbatim: "0"))
                .labelsHidden()
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                #if os(iOS)
                .numberKeyboard(.decimalPad)
                #endif
                .focused(focused, equals: id)
        }
        .typedFieldOutline(isFocused: focused.wrappedValue == id)
        .frame(width: Self.width)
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
