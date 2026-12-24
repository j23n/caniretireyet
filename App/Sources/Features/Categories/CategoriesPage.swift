import Importer
import Model
import SwiftUI

/// Categories and rules in the new design (UI.md, "Categories and rules"):
/// a card for each group with its categories, what's hidden, and what the
/// app remembers for the next transactions. Settings pushes it.
struct CategoriesPage: View {
    /// A name being typed, for a category of `group` or for a new group.
    private struct Naming: Hashable {
        var group: SpendingCategory?
        var draft = NewCategoryDraft()
    }

    @Environment(LibraryStore.self) private var library
    @State private var naming: Naming?
    @State private var error: String?

    var body: some View {
        let cards = CategoryCards(library.settings)
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let error {
                    Text(verbatim: error)
                        .font(.app(.callout))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(cards.cards) { card in
                    CategoryGroupCard(card: card) { naming = Naming(group: card.group) }
                }
                Button { naming = Naming() } label: { Text("New Group").frame(maxWidth: .infinity) }
                    .buttonStyle(.calm(.quiet))
                    .disabled(!library.canEdit)
                if !cards.hidden.isEmpty { hidden(cards.hidden) }
                rules
            }
            .padding(Metrics.l)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Categories")
        .alert(naming?.group == nil ? "New Group" : "New Category", isPresented: isNaming, presenting: naming) { _ in
            TextField("Name", text: Binding { naming?.draft.name ?? "" } set: { naming?.draft.name = $0 })
            TextField("Emoji (optional)",
                      text: Binding { naming?.draft.emoji ?? "" } set: { naming?.draft.emoji = $0 })
            Button("Cancel", role: .cancel) { naming = nil }
            Button("Add") { add() }
        } message: { naming in
            Text(verbatim: naming.group.map { "It’s added to \($0.name)." }
                ?? "A group has a color, a budget and categories of its own.")
        }
    }

    private var isNaming: Binding<Bool> {
        Binding { naming != nil } set: { if !$0 { naming = nil } }
    }

    private func add() {
        let added = naming
        naming = nil
        guard let added, let name = added.draft.trimmedName else { return }
        do {
            try library.update {
                $0.settings.addCategory(name: name, emoji: added.draft.trimmedEmoji, color: nil,
                                        parent: added.group?.id)
            }
            error = nil
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }

    private func hidden(_ categories: [SpendingCategory]) -> some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            title("Hidden")
            FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
                ForEach(categories) { category in
                    CategoryPill(category: category, background: Calm.quiet)
                }
            }
            note("Not offered when you sort. What’s in them stays there.")
        }
        .calmCard()
    }

    private var rules: some View {
        let rules = library.library.rememberedRules
        return VStack(alignment: .leading, spacing: Metrics.s) {
            title("Rules")
            note(rules.isEmpty
                 ? "“Always do this” on a transaction makes one. The next ones like it are sorted by it."
                 : "They sort the next transactions you bring in.")
            ForEach(rules) { rule in
                NavigationLink { RulePage(rule: rule) } label: { RuleRow(rule: rule) }
                    .buttonStyle(.plain)
            }
        }
        .calmCard()
    }

    private func title(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.app(.headline))
            .foregroundStyle(Palette.ink)
            .accessibilityAddTraits(.isHeader)
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.app(.subheadline))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A group in its color, with its categories and a button to add one.
private struct CategoryGroupCard: View {
    let card: CategoryCards.Card
    let add: () -> Void

    @Environment(LibraryStore.self) private var library

    var body: some View {
        let tint = BlockTint(card.group)
        VStack(alignment: .leading, spacing: Metrics.s) {
            HStack(spacing: 0) {
                NavigationLink {
                    CategoryEditorPage(category: card.group)
                } label: {
                    HStack(spacing: Metrics.s) {
                        Text(verbatim: card.group.effectiveEmoji)
                            .font(.app(.title3))
                            .accessibilityHidden(true)
                        Text(verbatim: card.group.name)
                            .font(.app(.body).weight(.semibold))
                            .fixedSize(horizontal: false, vertical: true)
                            .privacySensitiveInFeedback(!card.group.isBuiltIn)
                        Spacer(minLength: Metrics.s)
                    }
                    .frame(minHeight: Calm.touchTarget)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Changes the group")
                Button(action: add) {
                    Image(systemName: "plus")
                        .font(.app(.body).weight(.semibold))
                        .frame(width: Calm.touchTarget, height: Calm.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(!library.canEdit)
                .accessibilityLabel(Text(verbatim: "New category in \(card.group.name)"))
            }
            if !card.categories.isEmpty {
                FlowRows(spacing: 6, lineSpacing: 6) {
                    ForEach(card.categories) { category in
                        CategoryPill(category: category, background: tint.ink.opacity(0.1))
                    }
                }
            }
        }
        .foregroundStyle(tint.ink)
        .padding(Metrics.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.surface, in: RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous))
    }
}

/// A category that opens its page.
private struct CategoryPill: View {
    let category: SpendingCategory
    let background: Color

    var body: some View {
        NavigationLink {
            CategoryEditorPage(category: category)
        } label: {
            HStack(spacing: Metrics.xs) {
                Text(verbatim: category.effectiveEmoji).accessibilityHidden(true)
                Text(verbatim: category.name).privacySensitiveInFeedback(!category.isBuiltIn)
            }
            .font(.app(.callout).weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, Metrics.m)
            .frame(minHeight: Calm.touchTarget)
            .background(background, in: Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

/// The words a rule looks for, and what it makes of them.
private struct RuleRow: View {
    let rule: RememberedRule

    @Environment(LibraryStore.self) private var library

    var body: some View {
        let words = RuleWords(settings: library.settings, accounts: library.library.accounts)
        LineOrStack(
            Text(verbatim: rule.phrase)
                .foregroundStyle(Palette.ink)
                .privacySensitiveInFeedback(),
            RuleBadge(rule: rule, words: words), spread: true)
            .font(.app(.body))
            .frame(minHeight: Calm.touchTarget)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
    }
}

private struct RuleBadge: View {
    let rule: RememberedRule
    let words: RuleWords

    var body: some View {
        let tint = words.group(rule).map { BlockTint($0) } ?? .neutral
        HStack(spacing: Metrics.xs) {
            Text(verbatim: words.emoji(rule)).accessibilityHidden(true)
            Text(verbatim: words.what(rule)).privacySensitiveInFeedback()
        }
        .font(.app(.callout).weight(.semibold))
        .lineLimit(1)
        .foregroundStyle(tint.ink)
        .padding(.horizontal, Metrics.m)
        .frame(minHeight: 32)
        .background(tint.surface, in: Capsule(style: .continuous))
    }
}

// MARK: - One category

/// A group or a category: its name, its emoji, a group's color, and whether
/// it's offered. Saved when you leave it.
struct CategoryEditorPage: View {
    @Environment(LibraryStore.self) private var library
    @State private var draft: SpendingCategory
    private let original: SpendingCategory

    init(category: SpendingCategory) {
        original = category
        _draft = State(initialValue: category)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                AccountHeader(emoji: draft.effectiveEmoji, tint: tint, title: name, isPersonal: !original.isBuiltIn) {
                    if let group {
                        Text(verbatim: "In \(group.name)")
                            .font(.app(.callout))
                            .privacySensitiveInFeedback(!group.isBuiltIn)
                    }
                }
                VStack(alignment: .leading, spacing: Metrics.m) {
                    field("Name", text: $draft.name, prompt: original.name)
                    field("Emoji", text: emoji, prompt: "🏷️")
                    Toggle("Offer it when sorting", isOn: isShown)
                        .tint(Calm.accent)
                        .frame(minHeight: Calm.touchTarget)
                    if draft.isHidden {
                        Text(verbatim: group == nil ? "Its categories aren’t offered either. What’s in them stays there."
                            : "What’s in it stays there.")
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .font(.app(.body))
                .foregroundStyle(Palette.ink)
                .calmCard()
                if group == nil { colors }
            }
            .disabled(!library.canEdit)
            .padding(Metrics.l)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle(group == nil ? "Group" : "Category")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onDisappear(perform: save)
    }

    /// The group it belongs to; `nil` for a group.
    private var group: SpendingCategory? {
        let id = library.settings.group(of: original.id)
        return id == original.id ? nil : library.settings.category(id)
    }

    /// A category has its group's color.
    private var tint: BlockTint { BlockTint(group ?? draft) }

    private var name: String {
        let typed = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
        return typed.isEmpty ? original.name : typed
    }

    private var emoji: Binding<String> {
        Binding { draft.emoji ?? "" } set: { typed in
            // The one typed last takes the other's place.
            draft.emoji = typed.trimmingCharacters(in: .whitespacesAndNewlines).last.map(String.init)
        }
    }

    private var isShown: Binding<Bool> {
        Binding { !draft.isHidden } set: { draft.hidden = $0 ? nil : true }
    }

    private func field(_ title: String, text: Binding<String>, prompt: String) -> some View {
        LineOrStack(
            Text(verbatim: title).accessibilityHidden(true),
            TextField(title, text: text, prompt: Text(verbatim: prompt))
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .frame(minHeight: Calm.touchTarget),
            spread: true)
    }

    private var colors: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text("Color")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
                ForEach(CategoryTint.choices, id: \.self) { color in
                    let isChosen = draft.effectiveColor == color
                    let tint = BlockTint(color)
                    Button { draft.color = color } label: {
                        Image(systemName: "checkmark")
                            .font(.app(.callout).bold())
                            .foregroundStyle(tint.ink)
                            .opacity(isChosen ? 1 : 0)
                            .frame(width: Calm.touchTarget, height: Calm.touchTarget)
                            .background(tint.surface, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: CategoryTint.name(color)))
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                }
            }
        }
        .calmCard()
    }

    private func save() {
        var category = draft
        category.name = name
        guard category != original, library.canEdit else { return }
        // It fails only when the library can't be changed, and then the page is disabled.
        try? library.update { $0.settings.updateCategory(category) }
    }
}

// MARK: - One rule

/// A rule: the words it looks for, what it makes of them, another category
/// for them, and forgetting it.
struct RulePage: View {
    let rule: RememberedRule

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    /// The rule as it is now, once it's changed here.
    @State private var changed: RememberedRule?
    @State private var error: String?

    var body: some View {
        let rule = changed ?? self.rule
        let settings = library.settings
        let words = RuleWords(settings: settings, accounts: library.library.accounts)
        let group = words.group(rule)
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                AccountHeader(emoji: words.emoji(rule), tint: group.map { BlockTint($0) } ?? .neutral,
                              title: rule.phrase, isPersonal: true) {
                    Text(verbatim: words.what(rule))
                        .font(.app(.callout))
                        .privacySensitiveInFeedback()
                }
                Text("The next transactions with these words are sorted like this. The ones you have stay as they are.")
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                if rule.statementClass == .spending { choices(rule, group: group?.id, settings) }
                if let error {
                    Text(verbatim: error)
                        .font(.app(.callout))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("Forget This Rule", role: .destructive) {
                    change { $0.forget(rule) }
                    if error == nil { dismiss() }
                }
                .buttonStyle(.calm(.quiet))
            }
            .disabled(!library.canEdit)
            .padding(Metrics.l)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Rule")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func choices(_ rule: RememberedRule, group: CategoryID?, _ settings: LibrarySettings) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6),
                                     count: dynamicTypeSize.isAccessibilitySize ? 2 : 4), spacing: 6) {
                ForEach(settings.visibleGroups) { choice in
                    GroupTile(group: choice, isChosen: choice.id == group) { sort(rule, into: choice.id) }
                }
            }
            if let group {
                FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
                    ForEach(settings.categories(in: group).filter { !$0.isHidden }) { choice in
                        let isChosen = rule.category == choice.id
                        Chip(title: choice.name, emoji: choice.effectiveEmoji, isChosen: isChosen,
                             isPersonal: !choice.isBuiltIn, tint: BlockTint(settings.category(group))) {
                            sort(rule, into: isChosen ? group : choice.id)
                        }
                    }
                }
            }
        }
    }

    private func sort(_ rule: RememberedRule, into category: CategoryID) {
        change { $0.sort(rule, into: category) }
        guard error == nil else { return }
        var sorted = rule
        sorted.category = category
        changed = sorted
    }

    private func change(_ edit: (inout Library) -> Void) {
        do {
            try library.update { edit(&$0) }
            error = nil
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

#Preview("Categories") {
    NavigationStack { CategoriesPage() }.previewEnvironment()
}

#Preview("A group") {
    NavigationStack { CategoryEditorPage(category: LibrarySettings().category("groceries")) }.previewEnvironment()
}
