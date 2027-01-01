import Importer
import Model
import SwiftUI

/// Settings › Categories, and *Edit* on Budget (UI.md, "Categories"): the
/// categories with a budget, each with the ones inside it, which only say
/// where the money went. One opens to be renamed, recolored or hidden from
/// the lists to choose from. A category isn't deleted, because transactions
/// keep it: hiding it is enough. *What sorting remembers* lists the rules.
struct CategoriesScreen: View {
    @Environment(LibraryStore.self) private var library
    /// The one whose inner categories show.
    @State private var opened: CategoryID?
    @State private var newCategory: NewCategoryDraft?

    var body: some View {
        let cards = CategoryCards(library.settings)
        Form {
            Section {
                ForEach(cards.cards) { card in
                    row(card)
                    if opened == card.id { inside(card) }
                }
                Button("Add Category…") { newCategory = NewCategoryDraft() }
                    .disabled(!library.canEdit)
            } footer: {
                Text("You can set a budget for each of these. What’s inside them only shows where the money went, "
                    + "and you can leave it unused.")
            }
            if !cards.hidden.isEmpty {
                Section {
                    ForEach(cards.hidden) { link($0) }
                } header: {
                    Text("Hidden")
                } footer: {
                    Text("Not offered when you sort. What’s in them stays there.")
                }
            }
            Section {
                NavigationLink {
                    RulesScreen()
                } label: {
                    LabeledContent("What sorting remembers", value: library.library.rememberedRules.count.formatted())
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Categories")
        .newCategoryAlert($newCategory) { _ in }
    }

    /// Opens what's inside it.
    private func row(_ card: CategoryCards.Card) -> some View {
        let isOpen = opened == card.id
        return Button {
            withAnimation(.snappy) { opened = isOpen ? nil : card.id }
        } label: {
            HStack(spacing: Metrics.m) {
                EmojiDisc(emoji: card.group.effectiveEmoji, tint: CategoryTint(card.group))
                Text(verbatim: card.group.name)
                    .foregroundStyle(Palette.ink)
                    .privacySensitiveInFeedback(!card.group.isBuiltIn)
                Spacer(minLength: Metrics.s)
                if !card.categories.isEmpty {
                    Text(verbatim: "\(card.categories.count)")
                        .foregroundStyle(Palette.secondaryInk)
                }
                Image(systemName: "chevron.right")
                    .font(.app(.footnote).weight(.semibold))
                    .foregroundStyle(isOpen ? Palette.accent : Palette.mutedInk)
                    .rotationEffect(.degrees(isOpen ? 90 : 0))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(Text(verbatim: isOpen ? "Open" : "Closed"))
    }

    @ViewBuilder
    private func inside(_ card: CategoryCards.Card) -> some View {
        Group {
            ForEach(card.categories) { link($0) }
            Button("Add to \(card.group.name)…") { newCategory = NewCategoryDraft(group: card.id) }
                .disabled(!library.canEdit)
            NavigationLink("Change \(card.group.name)…") { CategoryEditor(category: card.group) }
                .foregroundStyle(Palette.accent)
        }
        .privacySensitiveInFeedback(!card.group.isBuiltIn)
        .padding(.leading, EmojiDisc.size + Metrics.m)
    }

    private func link(_ category: SpendingCategory) -> some View {
        NavigationLink {
            CategoryEditor(category: category)
        } label: {
            CategoryLabel(category: category)
        }
    }
}

/// A category's emoji and name.
private struct CategoryLabel: View {
    let category: SpendingCategory

    var body: some View {
        HStack(spacing: Metrics.s) {
            Text(verbatim: category.effectiveEmoji).accessibilityHidden(true)
            Text(verbatim: category.name).privacySensitiveInFeedback(!category.isBuiltIn)
        }
    }
}

/// One category: its name, emoji and color, and whether it's offered when
/// you sort. One inside another has the other's color. Opened from Budget
/// it also lists what's inside it. Saved when you leave it.
struct CategoryEditor: View {
    @Environment(LibraryStore.self) private var library
    @State private var draft: SpendingCategory
    @State private var error: String?
    @State private var newCategory: NewCategoryDraft?
    private let original: SpendingCategory
    private let listsInside: Bool

    init(category: SpendingCategory, listsInside: Bool = false) {
        original = category
        self.listsInside = listsInside
        _draft = State(initialValue: category)
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Spacer()
                    CategoryBadge(category: shown)
                    Spacer()
                }
            }
            Section {
                FormTextField(title: "Name", text: $draft.name)
                FormTextField(title: "Emoji", text: emojiBinding, prompt: "🏷️")
                if group == nil {
                    Picker("Color", selection: colorBinding) {
                        ForEach(CategoryTint.choices, id: \.self) { color in
                            Text(CategoryTint.name(color)).tag(color)
                        }
                    }
                } else if let group {
                    LabeledContent("Inside") {
                        Text(verbatim: group.name).privacySensitiveInFeedback(!group.isBuiltIn)
                    }
                }
                Toggle("Offer it when sorting", isOn: shownBinding)
            } footer: {
                Text(SpendingCategory.builtIn.contains { $0.id == original.id }
                     ? "One of the app's categories. Your changes are kept in the library."
                     : "A category of your own.")
            }
            if listsInside, group == nil { inside }
            if let error {
                Text(error)
                    .foregroundStyle(Palette.critical)
            }
        }
        .formStyle(.grouped)
        .personalNavigationTitle(draft.name.isEmpty ? original.name : draft.name, hidden: "Category")
        .disabled(!library.canEdit)
        .newCategoryAlert($newCategory) { _ in }
        .onDisappear(perform: save)
    }

    /// The categories inside it, hidden ones too.
    private var inside: some View {
        Section {
            ForEach(library.settings.categories(in: original.id)) { category in
                NavigationLink {
                    CategoryEditor(category: category)
                } label: {
                    LabeledContent {
                        if category.isHidden { Text("Hidden") }
                    } label: {
                        CategoryLabel(category: category)
                    }
                }
            }
            Button("Add Category…") { newCategory = NewCategoryDraft(group: original.id) }
        } header: {
            Text("Inside it")
        } footer: {
            Text("What’s inside only shows where the money went. It has no budget of its own.")
        }
    }

    /// The one it's inside; `nil` for one with its own budget.
    private var group: SpendingCategory? {
        let id = library.settings.group(of: original.id)
        return id == original.id ? nil : library.settings.category(id)
    }

    /// The draft as its badge shows it.
    private var shown: SpendingCategory {
        guard let group else { return draft }
        var category = draft
        category.color = group.effectiveColor
        return category
    }

    private var emojiBinding: Binding<String> {
        Binding { draft.emoji ?? "" } set: { typed in
            // The one typed last takes the other's place.
            draft.emoji = typed.trimmingCharacters(in: .whitespacesAndNewlines).last.map(String.init)
        }
    }

    private var colorBinding: Binding<CategoryColor> {
        Binding { draft.effectiveColor } set: { draft.color = $0 }
    }

    private var shownBinding: Binding<Bool> {
        Binding { !draft.isHidden } set: { draft.hidden = $0 ? nil : true }
    }

    private func save() {
        var category = draft
        category.name = category.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if category.name.isEmpty { category.name = original.name }
        guard category != original else { return }
        do {
            try library.update { $0.settings.updateCategory(category) }
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

// MARK: - What sorting remembers

/// The rules the app sorts the next transactions by (UI.md, "What sorting
/// remembers"): the words, and what they become.
struct RulesScreen: View {
    @Environment(LibraryStore.self) private var library

    var body: some View {
        let rules = library.library.rememberedRules
        let words = RuleWords(settings: library.settings, accounts: library.library.accounts)
        Form {
            Section {
                ForEach(rules) { rule in
                    NavigationLink { RuleScreen(rule: rule) } label: {
                        LabeledContent {
                            Text(verbatim: "\(words.emoji(rule)) \(words.what(rule))")
                        } label: {
                            Text(verbatim: rule.phrase)
                        }
                        .privacySensitiveInFeedback()
                    }
                }
                if rules.isEmpty { Text("Nothing yet").foregroundStyle(Palette.secondaryInk) }
            } footer: {
                Text(rules.isEmpty
                     ? "“Remember it for the next import” makes a rule while you sort. The next transactions like it are sorted by it."
                     : "The next transactions you import with these words are sorted like this.")
            }
        }
        .formStyle(.grouped)
        .navigationTitle("What Sorting Remembers")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}

/// A rule: another category for its words, or forgetting it.
private struct RuleScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    /// The rule as it is now.
    @State private var rule: RememberedRule
    @State private var error: String?

    init(rule: RememberedRule) { _rule = State(initialValue: rule) }

    var body: some View {
        let words = RuleWords(settings: library.settings, accounts: library.library.accounts)
        Form {
            Section {
                LabeledContent("Words", value: rule.phrase)
                LabeledContent("Become", value: "\(words.emoji(rule)) \(words.what(rule))")
            } footer: {
                Text("A change counts for the next transactions. The ones you have stay as they are.")
            }
            .privacySensitiveInFeedback()
            if rule.statementClass == .spending {
                Section("Category") {
                    CategoryChoice(selection: Binding { rule.category } set: { category in
                        if let category { sort(into: category) }
                    }, keeping: rule.category, allowsNone: false, margin: 0)
                }
            }
            Section {
                Button("Forget This Rule", role: .destructive) {
                    change { $0.forget(rule) }
                    if error == nil { dismiss() }
                }
                if let error { Text(error).foregroundStyle(Palette.critical) }
            }
        }
        .formStyle(.grouped)
        .disabled(!library.canEdit)
        .navigationTitle("Rule")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }

    private func sort(into category: CategoryID) {
        change { $0.sort(rule, into: category) }
        if error == nil { rule.category = category }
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
    NavigationStack { CategoriesScreen() }.previewEnvironment()
}

#Preview("What sorting remembers") {
    NavigationStack { RulesScreen() }.previewEnvironment()
}
