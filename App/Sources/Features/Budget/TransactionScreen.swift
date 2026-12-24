import Importer
import Model
import SwiftUI
import Tracker

/// One transaction (UI.md, "One transaction"): what it is, its group and
/// category, whether others like it follow, and a note.
struct TransactionScreen: View {
    let key: BankLineKey

    @Environment(\.dismiss) private var dismiss
    @Environment(\.pageLayout) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                TransactionContent(key: key) { dismiss() }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Transaction")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }
}

/// A transaction beside the list it was chosen in. It stays there once it's
/// saved, for as long as the list has it.
struct TransactionBeside: View {
    let key: BankLineKey

    /// How often it was saved: each time it starts from what's saved.
    @State private var saves = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.l) {
            TransactionContent(key: key) { saves += 1 }
        }
        .id(saves)
    }
}

private struct TransactionContent: View {
    let key: BankLineKey
    /// Called once a change is saved.
    let saved: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets

    var body: some View {
        if let line = library.library.line(key), let account = library.library.accounts[key.account] {
            TransactionEditor(line: line, account: account, month: budgets.month(key.date.yearMonth), saved: saved)
        } else {
            Text("This transaction isn’t here anymore.")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
                .calmCard()
        }
    }
}

/// What's changed on a transaction, saved with one button.
private struct TransactionEditor: View {
    let line: BankLine
    let account: Account
    /// The calendar month it's in.
    let month: BudgetMonth
    let saved: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.locale) private var locale
    @State private var edit: MonthLineEdit
    /// What it was before it was left out of the budget.
    @State private var counted: StatementClass
    @State private var newGroup: NewCategoryDraft?
    @State private var error: String?
    /// What the month would count it as, once what it is has changed.
    @State private var changedKind: BudgetLine.Kind?

    init(line: BankLine, account: Account, month: BudgetMonth, saved: @escaping () -> Void) {
        self.line = line
        self.account = account
        self.month = month
        self.saved = saved
        _edit = State(initialValue: MonthLineEdit(line))
        _counted = State(initialValue: line.statementClass != .ignore ? line.statementClass
            : line.amount > 0 ? .income : .spending)
    }

    private var words: TransactionWords {
        TransactionWords(settings: library.settings, accounts: library.library.accounts, locale: locale)
    }
    private var isIn: Bool { line.amount > 0 }
    private var isLeftOut: Bool { edit.statementClass == .ignore }

    var body: some View {
        header
            .onChange(of: What(edit)) { _, _ in changedKind = kindOnceSaved }
            .onChange(of: line) { old, line in
                guard line.countedParts != old.countedParts else { return }
                // It was split on its page. What's typed here and not saved yet stays.
                let note = edit.note
                let isTyped = edit.note != MonthLineEdit(old).note
                edit = MonthLineEdit(line)
                if isTyped { edit.note = note }
            }
        if line.isRemoved {
            Text("You removed this transaction, so nothing counts it.")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
        } else {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if edit.statementClass == .spending {
                    categories
                    split
                }
                options
                note
            }
            .disabled(!library.canEdit)
        }
        others
        if let error {
            Text(verbatim: error)
                .font(.app(.callout))
                .foregroundStyle(Palette.critical)
                .fixedSize(horizontal: false, vertical: true)
        }
        buttons
    }

    // MARK: What it is

    /// The part of an edit that says what it is.
    private struct What: Equatable {
        var statementClass: StatementClass
        var category: CategoryID?
        var other: AccountID?
        var parts: [LinePart]

        init(_ edit: MonthLineEdit) {
            (statementClass, category, other, parts) = (edit.statementClass, edit.category, edit.other, edit.parts)
        }
    }

    /// What it counts as with the changes made here.
    private var kind: BudgetLine.Kind {
        (What(edit) == What(MonthLineEdit(line)) ? known?.kind : changedKind)
            ?? BudgetLine.Kind(edit.statementClass, category: edit.category, other: edit.other)
    }

    /// What its month counts it as after saving: a payment to a mortgage is
    /// spent, and what leaves a tax pot is tax. `nil` for an account the
    /// month doesn't count.
    private var kindOnceSaved: BudgetLine.Kind? {
        var edit = self.edit, copy = library.library
        edit.isForAll = false
        edit.apply(to: line, after: days.after, through: days.through, library: &copy)
        return Valuator(library: copy).budgetMonth(month.month, in: copy).lines.first { $0.id == line.key }?.kind
    }

    private var known: BudgetLine? { month.lines.first { $0.id == line.key } }

    private var header: some View {
        let kind = self.kind, words = self.words
        let tint = words.group(kind).map(BlockTint.init) ?? .neutral
        return VStack(alignment: .leading, spacing: Metrics.xs) {
            HStack(alignment: .center) {
                Text(verbatim: words.emoji(kind))
                    .font(.app(.largeTitle))
                    .accessibilityHidden(true)
                Spacer(minLength: Metrics.s)
                Text(verbatim: words.day(line.date))
                    .font(.app(.callout).weight(.semibold))
            }
            Text(verbatim: TransactionWords.title(of: line, in: library.library.accounts))
                .font(.app(.title3).weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
            TransactionAmount(amount: line.amount, currency: account.currency, ink: tint.ink)
                .font(.app(.largeTitle).bold())
                .minimumScaleFactor(0.6)
            Text(verbatim: "\(account.name), "
                + (isSplit ? words.names(edit.parts) : words.detail(kind, of: line)))
                .font(.app(.callout))
            if let known, let why = words.whyNotCounted(known, in: month) {
                Text(verbatim: why)
                    .font(.app(.callout))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .privacySensitiveInFeedback()
        .foregroundStyle(tint.ink)
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.surface, in: RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: Its category

    private var chosenGroup: CategoryID? { edit.category.map(library.settings.group(of:)) }

    private var isSplit: Bool { edit.isSplit }

    /// Both of a split one's, else the chosen one.
    private var chosenGroups: Set<CategoryID> {
        isSplit ? Set(edit.parts.map { library.settings.group(of: $0.category) }) : Set(chosenGroup.map { [$0] } ?? [])
    }

    /// What it's split into, and the page that splits it.
    @ViewBuilder
    private var split: some View {
        if isSplit {
            VStack(alignment: .leading, spacing: Metrics.s) {
                ForEach(edit.parts, id: \.self) { part in
                    let category = library.settings.category(part.category)
                    HStack(spacing: Metrics.m) {
                        EmojiDisc(emoji: category.effectiveEmoji,
                                  tint: BlockTint(library.settings.category(library.settings.group(of: category.id))))
                        Text(verbatim: category.name)
                            .privacySensitiveInFeedback(!category.isBuiltIn)
                        Spacer(minLength: Metrics.s)
                        AmountText(abs(part.amount), currency: account.currency, precision: .cents)
                            .font(.app(.body).weight(.semibold))
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("Choosing one category above puts all of it there.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(.app(.body))
            .foregroundStyle(Palette.ink)
            .calmCard()
        }
        if line.amount != 0 {
            NavigationLink(isSplit ? "Change the Split" : "Split It", value: BudgetPage.split(line.key))
                .buttonStyle(.calm(.quiet))
        }
    }

    private var categories: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 6),
                            count: dynamicTypeSize.isAccessibilitySize ? 2 : 5)
        return VStack(alignment: .leading, spacing: Metrics.m) {
            LazyVGrid(columns: columns, spacing: 6) {
                ForEach(MonthLineEdit.categories(library.settings, keeping: chosenGroup)) { group in
                    GroupTile(group: group, isChosen: chosenGroups.contains(group.id)) {
                        choose(group.id)
                    }
                }
                newGroupTile
            }
            if let chosenGroup, !isSplit { chips(chosenGroup) }
        }
        .alert("New Group", isPresented: isNamingGroup) {
            TextField("Name", text: groupName)
            TextField("Emoji (optional)", text: groupEmoji)
            Button("Cancel", role: .cancel) { newGroup = nil }
            Button("Add") { addGroup() }
        } message: {
            Text("A group of spending for this transaction, and for any other.")
        }
    }

    /// Sorts it into `group`, all of a split one, or into none once more.
    private func choose(_ group: CategoryID) {
        if isSplit {
            edit.parts = []
            edit.category = group
        } else {
            edit.category = group == chosenGroup ? nil : group
        }
    }

    /// The categories of the chosen group.
    @ViewBuilder
    private func chips(_ group: CategoryID) -> some View {
        let all = library.settings.categories(in: group)
            .filter { !$0.isHidden || $0.id == edit.category }
        if !all.isEmpty {
            let tint = BlockTint(library.settings.category(group))
            FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
                ForEach(all) { category in
                    let isChosen = edit.category == category.id
                    Chip(title: category.name, emoji: category.effectiveEmoji, isChosen: isChosen,
                         isPersonal: !category.isBuiltIn, tint: tint) {
                        edit.category = isChosen ? group : category.id
                    }
                }
            }
        }
    }

    private var newGroupTile: some View {
        let shape = RoundedRectangle(cornerRadius: Calm.blockRadius, style: .continuous)
        return Button {
            newGroup = NewCategoryDraft()
        } label: {
            VStack(spacing: 2) {
                Image(systemName: "plus").font(.app(.title3))
                Text("New…").font(.app(.caption).weight(.semibold)).lineLimit(1)
            }
            .foregroundStyle(Palette.secondaryInk)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(Palette.card, in: shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("New group")
    }

    private var isNamingGroup: Binding<Bool> {
        Binding { newGroup != nil } set: { if !$0 { newGroup = nil } }
    }

    private var groupName: Binding<String> {
        Binding { newGroup?.name ?? "" } set: { newGroup?.name = $0 }
    }

    private var groupEmoji: Binding<String> {
        Binding { newGroup?.emoji ?? "" } set: { newGroup?.emoji = $0 }
    }

    private func addGroup() {
        let draft = newGroup
        newGroup = nil
        guard let draft, let name = draft.trimmedName else { return }
        change {
            var id: CategoryID?
            try library.update { id = $0.settings.addCategory(name: name, emoji: draft.trimmedEmoji, color: nil) }
            edit.category = id
        }
    }

    // MARK: Options

    private var options: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            if !isLeftOut {
                PillPicker("What it is", selection: $edit.statementClass,
                           value: TransactionWords.choice(edit.statementClass, isIn: isIn)) {
                    ForEach(MonthText.classes(recordsInterest: account.kind.recordsInterest)
                        .filter { $0 != .ignore }, id: \.self) { choice in
                        Text(verbatim: TransactionWords.choice(choice, isIn: isIn)).tag(choice)
                    }
                }
                .frame(minHeight: Calm.touchTarget)
                if edit.statementClass == .transfer { otherAccount }
            }
            if !isSplit, let detail = TransactionWords.always(similar: similar, remembers: remembers) {
                Toggle(isOn: $edit.isForAll) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "Always do this for \(edit.phrase)")
                            .foregroundStyle(Palette.ink)
                            .privacySensitiveInFeedback()
                        Text(verbatim: detail)
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                }
                .frame(minHeight: Calm.touchTarget)
            }
            Toggle("Leave it out of my budget", isOn: leavesOut)
                .frame(minHeight: Calm.touchTarget)
        }
        .font(.app(.body))
        .toggleStyle(.switch)
        .tint(Calm.accent)
        .calmCard()
    }

    private var leavesOut: Binding<Bool> {
        Binding { isLeftOut } set: { leaves in
            if leaves { counted = edit.statementClass }
            edit.statementClass = leaves ? .ignore : counted
        }
    }

    private var otherAccount: some View {
        PillPicker(isIn ? "From" : "To", selection: $edit.other,
                   value: edit.other.flatMap { library.library.accounts[$0]?.name } ?? "Not one of mine",
                   isPersonal: true) {
            Text("Not one of mine").tag(AccountID?.none)
            ForEach(otherAccounts) { other in
                Text(verbatim: other.name).tag(AccountID?.some(other.id))
            }
        }
        .personalControl()
        .frame(minHeight: Calm.touchTarget)
    }

    private var otherAccounts: [Account] {
        library.library.accounts.values
            .filter { $0.id != account.id && ($0.isOpen(on: line.date) || $0.id == line.otherAccount) }
            .sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            Text("Note")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .accessibilityHidden(true)
            TextField("Note", text: $edit.note, prompt: Text("Anything worth remembering"), axis: .vertical)
                .textFieldStyle(.plain)
                .labelsHidden()
                .foregroundStyle(Palette.ink)
                .frame(minHeight: 28)
                .privacySensitiveInFeedback()
        }
        .font(.app(.body))
        .calmCard()
    }

    // MARK: Others like it

    /// The days of its month, as a range after a day.
    private var days: (after: CalendarDate, through: CalendarDate) {
        let month = line.date.yearMonth
        return (month.previous.lastDay, month.lastDay)
    }

    /// The month's others with its words that nobody has checked.
    private var similar: Int {
        library.library.lines(of: account.id, matching: edit.phrase, after: days.after, through: days.through)
            .filter { $0.key != line.key && !$0.isConfirmed }
            .count
    }

    private var remembers: Bool {
        !edit.phrase.isEmpty && library.library.statementProfile(for: account.id) != nil
    }

    /// The month's transactions with its words, which the list then shows.
    @ViewBuilder
    private var others: some View {
        let count = words.found(edit.phrase, in: month.lines(.all)).count
        if !edit.phrase.isEmpty, count > 1 {
            Button {
                navigation.showBudget(BudgetPlace(part: .transactions, month: month.month,
                                                  showsCategories: navigation.budgetPlace.showsCategories,
                                                  search: edit.phrase))
            } label: {
                Text(verbatim: "All \(count) from \(edit.phrase) this month")
                    .privacySensitiveInFeedback()
            }
            .buttonStyle(.calm(.quiet))
        }
    }

    // MARK: Saving

    private var isChanged: Bool { edit != MonthLineEdit(line) }

    private var buttons: some View {
        HStack(spacing: Metrics.s) {
            if !line.isRemoved {
                Button(isChanged || line.isConfirmed ? "Save" : "Looks Right") {
                    change {
                        try library.update {
                            edit.apply(to: line, after: days.after, through: days.through, library: &$0)
                        }
                        saved()
                    }
                }
                .buttonStyle(.calm(.main))
                .disabled(!isChanged && line.isConfirmed)
            }
            Spacer(minLength: Metrics.s)
            Button(line.isRemoved ? "Put It Back" : "Remove") {
                var changed = line
                changed.removed = line.isRemoved ? nil : true
                change {
                    try library.update { $0.save([changed]) }
                    saved()
                }
            }
            .buttonStyle(.calm(.quiet))
            .accessibilityHint(line.isRemoved ? "" : "For one that’s here twice")
        }
        .disabled(!library.canEdit)
    }

    private func change(_ save: () throws -> Void) {
        do {
            try save()
            error = nil
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

/// A group to choose, in its color.
struct GroupTile: View {
    let group: SpendingCategory
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        let tint = BlockTint(group)
        let shape = RoundedRectangle(cornerRadius: Calm.blockRadius, style: .continuous)
        Button(action: choose) {
            VStack(spacing: 2) {
                Text(verbatim: group.effectiveEmoji)
                    .font(.app(.title3))
                    .accessibilityHidden(true)
                Text(verbatim: group.name)
                    .font(.app(.caption).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .privacySensitiveInFeedback(!group.isBuiltIn)
            }
            .foregroundStyle(tint.ink)
            .padding(.horizontal, Metrics.xs)
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(tint.surface, in: shape)
            .overlay {
                if isChosen { shape.strokeBorder(tint.ink, lineWidth: 2.5) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

#Preview("A transaction") {
    let library = PreviewLibrary.library
    let line = library.months["2026-09"]?.lines.first { $0.text == "Amazon EU" }
    NavigationStack {
        if let line { TransactionScreen(key: line.key) }
    }
    .previewEnvironment()
}
