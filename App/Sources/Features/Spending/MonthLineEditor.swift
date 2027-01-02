import Importer
import Model
import SwiftUI
import Tracker

/// One line of a month (UI.md, "A month's lines"): the bank's text, its
/// amount and date, and what it is, chosen from buttons. Money moved asks
/// to which of your accounts: it's saved at once, not spent. The same can
/// go to the month's other lines with the same words and be remembered for
/// the next statement. Spending can be sorted into a category
/// (``CategoryChoice``) or split over several
/// (``SplitScreen``). A note, *Remove Line* for a line listed twice (or
/// *Restore Line*), and *Confirm*, which checks it.
struct MonthLineEditor: View {
    let line: BankLine
    let account: Account
    /// The days whose lines like it can change with it.
    let after: CalendarDate?
    let through: CalendarDate
    /// Closes the editor, after a change is saved.
    let done: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var edit: MonthLineEdit
    @State private var errorMessage: String?
    @State private var newCategory: NewCategoryDraft?
    @State private var isSplitting = false
    @FocusState private var isEditingNote: Bool

    init(line: BankLine, account: Account, after: CalendarDate?, through: CalendarDate, done: @escaping () -> Void) {
        self.line = line
        self.account = account
        self.after = after
        self.through = through
        self.done = done
        _edit = State(initialValue: MonthLineEdit(line))
    }

    init(line: BankLine, month: AccountMonth, account: Account, done: @escaping () -> Void) {
        self.init(line: line, account: account, after: month.from, through: month.through, done: done)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.l) {
            header
            StatementClassButtons(selection: Binding { edit.statementClass } set: { kind in
                if let kind { edit.statementClass = kind }
            }, classes: LineText.classes(recordsInterest: account.kind.recordsInterest))
            if edit.statementClass == .transfer {
                OtherAccountPicker(other: $edit.other, line: line)
            }
            if edit.statementClass == .spending {
                categoryPicker
                split
            }
            if edit.offersSimilar {
                similarToggles
            }
            TextField("Note (optional)", text: $edit.note, axis: .vertical)
                .textFieldStyle(.plain)
                .focused($isEditingNote)
                .typedFieldOutline(isFocused: isEditingNote)
            if let errorMessage {
                Text(errorMessage)
                    .font(.app(.caption))
                    .foregroundStyle(Palette.critical)
            }
            HStack(spacing: Metrics.s) {
                Button(line.isRemoved ? "Restore Line" : "Remove Line", role: line.isRemoved ? nil : .destructive) {
                    toggleRemoved()
                }
                Spacer(minLength: Metrics.s)
                Button(line.isConfirmed ? "Save" : "Confirm") {
                    save()
                }
                .buttonStyle(.borderedProminent)
                .disabled(line.isRemoved)
            }
            .disabled(!library.canEdit)
        }
        .newCategoryAlert($newCategory) { edit.category = $0 }
        .sheet(isPresented: $isSplitting) {
            NavigationStack {
                SplitScreen(key: line.key)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel") { isSplitting = false }
                        }
                    }
            }
            .fullHeightSheet()
        }
        .onChange(of: line) { old, line in
            guard line.countedParts != old.countedParts else { return }
            // It was split on its page. What's typed here and not saved yet stays.
            let note = edit.note
            let isTyped = edit.note != MonthLineEdit(old).note
            edit = MonthLineEdit(line)
            if isTyped { edit.note = note }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            HStack(alignment: .firstTextBaseline) {
                Text(line.text.isEmpty ? "No text" : line.text)
                    .font(.app(.headline))
                    .privacySensitiveInFeedback()
                Spacer(minLength: Metrics.s)
                AmountText(line.amount, currency: account.currency, precision: .cents, signed: true)
                    .font(.app(.title3).bold())
            }
            Text("\(AmountFormat.mediumDate(line.date, locale: locale)) · \(account.name)")
                .font(.app(.subheadline))
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback()
            if !line.isConfirmed, !line.isRemoved {
                Text("Suggested by the import: check it, or choose what it is.")
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
    }

    /// The categories to choose from, the line's own among them even when
    /// it's hidden.
    private var categoryPicker: some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            Text("Category")
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.secondaryInk)
            CategoryChoice(selection: $edit.category, keeping: line.category, add: { newCategory = NewCategoryDraft() })
                .disabled(!library.canEdit)
            if edit.category == nil {
                Text("It has no category yet, and still counts as spent.")
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// What it's split into, and the page that splits it.
    @ViewBuilder
    private var split: some View {
        if edit.isSplit {
            VStack(alignment: .leading, spacing: Metrics.s) {
                ForEach(edit.parts, id: \.self) { part in
                    let category = library.settings.category(part.category)
                    HStack(spacing: Metrics.s) {
                        CategoryBadge(category: category)
                        Spacer(minLength: Metrics.s)
                        AmountText(abs(part.amount), currency: account.currency, precision: .cents)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("Choosing one category above puts all of it there.")
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if line.amount != 0, !line.isRemoved {
            Button(edit.isSplit ? "Change the Split…" : "Split…") { isSplitting = true }
                .buttonStyle(.bordered)
                .disabled(!library.canEdit)
        }
    }

    @ViewBuilder
    private var similarToggles: some View {
        let similar = similarCount
        let phrase = edit.phrase.trimmingCharacters(in: .whitespaces)
        if !phrase.isEmpty, similar > 0 || library.library.statementProfile(for: account.id) != nil {
            VStack(alignment: .leading, spacing: Metrics.s) {
                if similar > 0 {
                    Toggle(isOn: $edit.appliesToSimilar) {
                        Text("The same for the other \(Wording.count(similar, "line")) from “\(phrase)”")
                            .privacySensitiveInFeedback()
                    }
                }
                if library.library.statementProfile(for: account.id) != nil {
                    Toggle(isOn: $edit.remembers) {
                        Text("Remember it for every line from “\(phrase)” in the next statements")
                            .privacySensitiveInFeedback()
                    }
                }
            }
        }
    }

    /// The month's other lines with the line's words that aren't checked yet.
    private var similarCount: Int {
        library.library.lines(of: account.id, matching: edit.phrase, after: after, through: through)
            .filter { $0.key != line.key && !$0.isConfirmed }
            .count
    }

    // MARK: Saving

    private func save() {
        let edit = self.edit
        let (after, through) = (self.after, self.through)
        let line = self.line
        do {
            try library.update { edit.apply(to: line, after: after, through: through, library: &$0) }
            done()
        } catch {
            errorMessage = LibraryStore.describe(error)
        }
    }

    private func toggleRemoved() {
        var changed = line
        changed.removed = line.isRemoved ? nil : true
        do {
            try library.update { $0.save([changed]) }
            done()
        } catch {
            errorMessage = LibraryStore.describe(error)
        }
    }
}

/// What a line is, to choose from buttons: "Income", "Spending", "Tax".
struct StatementClassButtons: View {
    @Binding var selection: StatementClass?
    let classes: [StatementClass]

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            Text("What is it?")
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.secondaryInk)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Metrics.s), count: 3),
                      spacing: Metrics.s) {
                ForEach(classes, id: \.self) { button($0) }
            }
        }
    }

    private func button(_ kind: StatementClass) -> some View {
        let isChosen = selection == kind
        return Button {
            selection = kind
        } label: {
            Text(LineText.kind(kind, other: nil))
                .font(.app(.subheadline).weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: Self.height)
                .foregroundStyle(isChosen ? Palette.accentDeep : Palette.ink)
                .background(isChosen ? Palette.accent.opacity(0.15) : Palette.card,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .strokeBorder(isChosen ? Palette.accent : Palette.border, lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    #if os(macOS)
    private static let height: CGFloat = 32
    #else
    private static let height: CGFloat = Metrics.touchTarget
    #endif
}

/// Where money moved went, or came from: one of the person's other
/// accounts, or none of them.
struct OtherAccountPicker: View {
    @Binding var other: AccountID?
    let line: BankLine

    @Environment(LibraryStore.self) private var library

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            PillPicker("To", selection: $other, value: name ?? "Not one of mine", isPersonal: true) {
                Text("Not one of mine").tag(AccountID?.none)
                ForEach(library.library.accountsToMoveMoney(of: line)) { account in
                    Text(account.name).tag(AccountID?.some(account.id))
                }
            }
            .personalControl()
            Text(verbatim: note)
                .font(.app(.caption))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback(name != nil)
        }
    }

    private var name: String? { other.flatMap { library.library.accounts[$0]?.name } }

    private var note: String {
        let name = name ?? ""
        return switch library.library.effect(ofMoving: line, to: other) {
        case .neither: "Moved between your own accounts: neither came in nor spent."
        case .saved: "Not spent. This counts as saved right away, even before \(name) shows the money."
        case .spent: "Paying off \(name) counts as spent."
        case .paidCard: "Counts as spent, unless the purchases on \(name) are in the app too."
        case .tax: "Counts as tax, not as spent."
        }
    }
}

/// A category typed in the line's editor, before it's added.
struct NewCategoryDraft: Hashable, Sendable {
    var name = ""
    var emoji = ""
    /// The category it goes inside; `nil` for one of its own.
    var group: CategoryID?

    /// The name without spaces around it; `nil` when it's empty.
    var trimmedName: String? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return name.isEmpty ? nil : name
    }

    /// The emoji's first character, if it's typed.
    var trimmedEmoji: String? {
        emoji.trimmingCharacters(in: .whitespacesAndNewlines).first.map(String.init)
    }
}

extension View {
    /// Asks for a new category's name and emoji while `draft` has one, adds
    /// it to the library and passes on its ID.
    func newCategoryAlert(_ draft: Binding<NewCategoryDraft?>, added: @escaping (CategoryID) -> Void) -> some View {
        modifier(NewCategoryAlert(draft: draft, added: added))
    }
}

private struct NewCategoryAlert: ViewModifier {
    @Binding var draft: NewCategoryDraft?
    let added: (CategoryID) -> Void

    @Environment(LibraryStore.self) private var library

    func body(content: Content) -> some View {
        content.alert(title, isPresented: isShown) {
            TextField("Name", text: Binding { draft?.name ?? "" } set: { draft?.name = $0 })
            TextField("Emoji (optional)", text: Binding { draft?.emoji ?? "" } set: { draft?.emoji = $0 })
            Button("Cancel", role: .cancel) { draft = nil }
            Button("Add") { add() }
        } message: {
            if let group = draft?.group { Text(verbatim: "It goes inside \(library.settings.category(group).name).") }
        }
    }

    private var title: LocalizedStringKey { draft?.group == nil ? "New Category" : "New Category Inside" }

    private var isShown: Binding<Bool> {
        Binding { draft != nil } set: { if !$0 { draft = nil } }
    }

    private func add() {
        let typed = draft
        draft = nil
        guard let typed, let name = typed.trimmedName, library.canEdit else { return }
        var id: CategoryID?
        // It fails only when the library can't be changed.
        try? library.update {
            id = $0.settings.addCategory(name: name, emoji: typed.trimmedEmoji, color: nil, parent: typed.group)
        }
        if let id { added(id) }
    }
}
