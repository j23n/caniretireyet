import Model
import SwiftUI

/// Settings › Categories (UI.md, "Spending categories"): the categories
/// spending lines can be sorted into, the app's and your own, each with its
/// emoji and color. One opens to be renamed, recolored or hidden from the
/// lists to choose from; *Add Category* adds one of your own. A category
/// isn't deleted, because lines keep it: hiding it is enough.
struct CategoriesScreen: View {
    @Environment(LibraryStore.self) private var library
    @State private var newCategory: NewCategoryDraft?
    @State private var error: String?

    var body: some View {
        let categories = library.settings.allCategories
        Form {
            Section {
                ForEach(categories.filter { !$0.isHidden }) { category in
                    link(category)
                }
                Button("Add Category…") { newCategory = NewCategoryDraft() }
                    .disabled(!library.canEdit)
            } footer: {
                Text("Spending lines are sorted into these on a month's page; So far shows where the money went.")
            }
            let hidden = categories.filter(\.isHidden)
            if !hidden.isEmpty {
                Section {
                    ForEach(hidden) { category in
                        link(category)
                    }
                } header: {
                    Text("Hidden")
                } footer: {
                    Text("Not offered when you sort a line. Lines sorted into them keep them.")
                }
            }
            if let error {
                Text(error)
                    .foregroundStyle(Palette.critical)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("Categories")
        .alert("New Category", isPresented: newCategoryShown, presenting: newCategory) { _ in
            TextField("Name", text: Binding { newCategory?.name ?? "" } set: { newCategory?.name = $0 })
            TextField("Emoji (optional)", text: Binding { newCategory?.emoji ?? "" } set: { newCategory?.emoji = $0 })
            Button("Cancel", role: .cancel) { newCategory = nil }
            Button("Add") { add() }
        }
    }

    private func link(_ category: SpendingCategory) -> some View {
        NavigationLink {
            CategoryEditor(category: category)
        } label: {
            HStack {
                CategoryBadge(category: category)
                Spacer()
            }
        }
    }

    private var newCategoryShown: Binding<Bool> {
        Binding { newCategory != nil } set: { if !$0 { newCategory = nil } }
    }

    private func add() {
        guard let draft = newCategory, let name = draft.trimmedName else {
            newCategory = nil
            return
        }
        newCategory = nil
        do {
            try library.update { $0.settings.addCategory(name: name, emoji: draft.trimmedEmoji, color: nil) }
            error = nil
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

/// One category: its name, emoji and color, and whether it's offered when
/// you sort a line. Saved when you leave it.
private struct CategoryEditor: View {
    @Environment(LibraryStore.self) private var library
    @State private var draft: SpendingCategory
    @State private var error: String?
    private let original: SpendingCategory

    init(category: SpendingCategory) {
        original = category
        _draft = State(initialValue: category)
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Spacer()
                    CategoryBadge(category: draft)
                    Spacer()
                }
            }
            Section {
                FormTextField(title: "Name", text: $draft.name)
                FormTextField(title: "Emoji", text: emojiBinding, prompt: "🏷️")
                Picker("Color", selection: colorBinding) {
                    ForEach(CategoryTint.choices, id: \.self) { color in
                        Text(CategoryTint.name(color)).tag(color)
                    }
                }
                Toggle("Offer when sorting a line", isOn: shownBinding)
            } footer: {
                Text(SpendingCategory.builtIn.contains { $0.id == original.id }
                     ? "One of the app's categories. Your changes are kept in the library."
                     : "A category of your own.")
            }
            if let error {
                Text(error)
                    .foregroundStyle(Palette.critical)
            }
        }
        .formStyle(.grouped)
        .personalNavigationTitle(draft.name.isEmpty ? original.name : draft.name, hidden: "Category")
        .disabled(!library.canEdit)
        .onDisappear(perform: save)
    }

    private var emojiBinding: Binding<String> {
        Binding { draft.emoji ?? "" } set: { typed in
            let first = typed.trimmingCharacters(in: .whitespacesAndNewlines).first.map(String.init)
            draft.emoji = first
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
