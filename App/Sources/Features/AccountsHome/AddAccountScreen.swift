import Model
import SwiftUI
import Tracker

/// Adding an account in the new design, as a sheet (UI.md, "Adding an
/// account"): what it is, then its name and what it's worth.
struct AddAccountScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                Text("What are you adding?")
                    .font(.app(.title).bold())
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6),
                                         count: dynamicTypeSize.isAccessibilitySize ? 1 : 3), spacing: 6) {
                    ForEach(NewAccountChoice.allCases) { choice in
                        NavigationLink(value: choice) { tile(choice) }
                            .buttonStyle(.plain)
                    }
                }
                NavigationLink {
                    NewAccountScreen(close: { dismiss() })
                } label: {
                    Text("Something Else…").frame(maxWidth: .infinity)
                }
                .buttonStyle(.calm(.quiet))
                Button { startFromFile() } label: {
                    Text("Start from a File…").frame(maxWidth: .infinity)
                }
                .buttonStyle(.calm(.quiet))
            }
            .disabled(!library.canEdit)
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle("New Account")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        .navigationDestination(for: NewAccountChoice.self) { choice in
            AddAccountDetailsScreen(choice: choice, close: { dismiss() })
        }
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 480, minHeight: 520, idealHeight: 640)
        #endif
    }

    private func startFromFile() {
        // On the phone the import takes this sheet's place.
        if navigation.layout == .sidebar { dismiss() }
        navigation.startImport()
    }

    private func tile(_ choice: NewAccountChoice) -> some View {
        let tint = BlockTint(AccountsHomeWords.color(choice.kind))
        let shape = RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous)
        return VStack(alignment: .leading, spacing: Metrics.xs) {
            Text(verbatim: AccountsHomeWords.emoji(choice.kind))
                .font(.app(.largeTitle))
                .accessibilityHidden(true)
            Spacer(minLength: Metrics.s)
            Text(verbatim: choice.title)
                .font(.app(.callout).weight(.semibold))
            Text(verbatim: AccountsHomeWords.budgetTitle(isOn: choice.kind.isOnBudgetByDefault))
                .font(.app(.caption))
        }
        .multilineTextAlignment(.leading)
        .foregroundStyle(tint.ink)
        .padding(Metrics.m)
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
        .background(tint.surface, in: shape)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

/// A new account's name, bank and what it's worth. Adding it opens its page.
struct AddAccountDetailsScreen: View {
    let choice: NewAccountChoice
    /// Closes the sheet.
    let close: () -> Void
    /// What goes on in the sheet with the new account; without it, the sheet
    /// closes and the account's page opens.
    let added: ((AccountID) -> Void)?

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    @State private var draft: AddAccountDraft
    @State private var problems: [String] = []
    @State private var isSaving = false
    /// Whether the library's currency and country are in the draft.
    @State private var isLoaded = false
    @FocusState private var isTypingBalance: Bool

    init(choice: NewAccountChoice, close: @escaping () -> Void, added: ((AccountID) -> Void)? = nil) {
        self.choice = choice
        self.close = close
        self.added = added
        _draft = State(initialValue: AddAccountDraft(choice, residence: nil, currency: .eur, today: .today()))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                AccountHeader(emoji: AccountsHomeWords.emoji(draft.form.kind),
                              tint: BlockTint(AccountsHomeWords.color(draft.form.kind)), title: draft.name,
                              isPersonal: true) {
                    Text(verbatim: AccountsHomeWords.budgetNote(isOn: draft.form.kind.isOnBudgetByDefault))
                        .font(.app(.callout))
                        .fixedSize(horizontal: false, vertical: true)
                }
                names
                worth
                ForEach(problems, id: \.self) { problem in
                    Text(verbatim: problem)
                        .font(.app(.callout))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button { add() } label: {
                    Text("Add It").frame(maxWidth: .infinity)
                }
                .buttonStyle(.calm(.main))
                .disabled(!library.canEdit || isSaving)
            }
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle(choice.title)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .onAppear(perform: load)
        .interactiveDismissDisabled(!draft.balance.isEmpty || !draft.form.name.isEmpty)
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            field("Name", text: $draft.form.name, prompt: draft.defaultName)
            if draft.asksBank { field("Bank", text: $draft.form.institution, prompt: "Optional") }
            if choice == .loan {
                Toggle("It’s on my home", isOn: $draft.isMortgage)
                    .toggleStyle(.switch)
                    .tint(Calm.accent)
                    .frame(minHeight: Calm.touchTarget)
            }
        }
        .font(.app(.body))
        .calmCard()
    }

    private func field(_ title: String, text: Binding<String>, prompt: String) -> some View {
        HStack(spacing: Metrics.m) {
            Text(verbatim: title)
                .foregroundStyle(Palette.secondaryInk)
                .accessibilityHidden(true)
            TextField(title, text: text, prompt: Text(verbatim: prompt))
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .foregroundStyle(Palette.ink)
                .privacySensitiveInFeedback()
        }
        .frame(minHeight: Calm.touchTarget)
    }

    private var worth: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            LineOrStack(Text("Currency"), PillPicker("Currency", selection: $draft.form.currency,
                                                     value: draft.form.currency.rawValue, showsTitle: false) {
                ForEach(CurrencyChoices.common.including(draft.form.currency), id: \.self) { code in
                    Text(CurrencyChoices.name(of: code, locale: locale)).tag(code)
                }
            }, spread: true)
            if draft.form.offersTypedValues {
                Picker("Its value", selection: $draft.form.values) {
                    Text("I type it").tag(ValueEntry.typed)
                    Text("From its files").tag(ValueEntry.imported)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
            }
            if draft.asksBalance {
                let title = draft.form.kind.isLiability ? "Still to pay" : "Worth today"
                LineOrStack(Text(verbatim: title).accessibilityHidden(true),
                            OutlinedAmountField(title: title, text: $draft.balance, currency: draft.form.currency,
                                                isFocused: $isTypingBalance), spread: true)
            }
            Text(verbatim: draft.note)
                .font(.app(.subheadline))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.app(.body))
        .foregroundStyle(Palette.ink)
        .calmCard()
    }

    private func load() {
        guard !isLoaded else { return }
        isLoaded = true
        draft = AddAccountDraft(choice, residence: library.settings.taxResidence, currency: library.baseCurrency,
                                today: .today())
    }

    private func add() {
        problems = draft.problems(locale: locale)
        guard problems.isEmpty else { return }
        let account = draft.account(id: library.newAccountID(for: draft.name), locale: locale)
        isSaving = true
        Task {
            do {
                try await library.addAccount(account, value: draft.value(of: account, locale: locale))
                if let added {
                    added(account.id)
                } else {
                    close()
                    navigation.showAccount(account.id)
                }
            } catch {
                problems = [LibraryStore.describe(error)]
            }
            isSaving = false
        }
    }
}

#Preview("New account, in the new design") {
    NavigationStack { AddAccountScreen() }.previewEnvironment()
}

#Preview("A new pension fund") {
    NavigationStack { AddAccountDetailsScreen(choice: .pension, close: {}) }.previewEnvironment()
}
