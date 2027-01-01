import Importer
import Model
import SwiftUI
import Tracker

/// Choosing a transaction's category, in a sheet over ``SortScreen``
/// (UI.md, "Sorting"): the transaction, with *Split* and *Not Spending* for
/// what one category doesn't say, the categories, and whether the others
/// like it and the next import's go along.
struct SortCategoryScreen: View {
    let row: SortList.Row
    let account: Account
    let days: SortDays
    /// Saves it and closes the sheet.
    let save: (MonthLineEdit) throws -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    @State private var category: CategoryID?
    /// Whether the others go along, once it's set here.
    @State private var takesOthers: Bool?
    @State private var remembers: Bool?
    @State private var newCategory: NewCategoryDraft?
    @State private var page: Page?
    @State private var error: String?

    private enum Page: Hashable {
        case split, notSpending
    }

    init(row: SortList.Row, account: Account, days: SortDays, save: @escaping (MonthLineEdit) throws -> Void) {
        self.row = row
        self.account = account
        self.days = days
        self.save = save
        let line = row.line
        let own = line.statementClass == .spending && line.countedParts.isEmpty ? line.category : nil
        _category = State(initialValue: own ?? row.suggestion?.category)
    }

    private var line: BankLine { row.line }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                about
                Card {
                    CategoryChoice(selection: $category, keeping: line.category, allowsNone: false,
                                   add: { newCategory = NewCategoryDraft() })
                }
                toggles
                if let error {
                    Text(verbatim: error)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .disabled(!library.canEdit)
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle("Category")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { done() }
                    .disabled(category == nil || !library.canEdit)
            }
        }
        .navigationDestination(item: $page) { page in
            switch page {
            case .split: SplitScreen(key: line.key, category: category, save: save)
            case .notSpending: NotSpendingScreen(line: line, account: account, canRemember: canRemember, save: save)
            }
        }
        .newCategoryAlert($newCategory) { category = $0 }
    }

    // MARK: The transaction

    private var about: some View {
        Card {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                TransactionHead(line: line, account: account)
                LineOrStack(
                    Text(verbatim: "\(AmountFormat.mediumDate(line.date, locale: locale)) · \(account.name)"),
                    Text(verbatim: reason ?? ""),
                    spread: true)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
            HStack(spacing: Metrics.s) {
                Button { page = .split } label: {
                    Label("Split", systemImage: "arrow.triangle.branch").frame(maxWidth: .infinity)
                }
                .disabled(line.amount == 0)
                Button { page = .notSpending } label: {
                    Label("Not Spending", systemImage: "arrow.left.arrow.right").frame(maxWidth: .infinity)
                }
            }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .font(.app(.subheadline).weight(.semibold))
            .lineLimit(1)
        }
    }

    /// Why it's suggested, while the suggestion is chosen.
    private var reason: String? {
        guard let suggestion = row.suggestion, suggestion.category == category else { return nil }
        return SortWords.reason(suggestion, for: line)
    }

    // MARK: The others like it

    @ViewBuilder
    private var toggles: some View {
        let others = others
        if others > 0 || canRemember {
            Card {
                if others > 0 {
                    Toggle(isOn: Binding { goesAlong } set: { takesOthers = $0 }) {
                        Text(verbatim: SortWords.others(others, from: line.suggestedPhrase))
                            .privacySensitiveInFeedback()
                    }
                }
                if others > 0, canRemember { Divider() }
                if canRemember {
                    Toggle("Remember it for the next import",
                           isOn: Binding { isRemembered } set: { remembers = $0 })
                }
            }
            .toggleStyle(.rowSwitch)
        }
    }

    private var others: Int {
        guard !line.suggestedPhrase.isEmpty else { return 0 }
        return library.library.lines(of: line.account, matching: line.suggestedPhrase, after: days.after,
                                     through: days.through)
            .filter { $0.key != line.key && !$0.isConfirmed }
            .count
    }

    private var canRemember: Bool {
        !line.suggestedPhrase.isEmpty && library.library.statementProfile(for: line.account) != nil
    }

    private var goesAlong: Bool {
        takesOthers ?? SortDefaults.takesOthers(line, into: category, suggestion: row.suggestion, in: library.library)
    }

    private var isRemembered: Bool {
        remembers ?? SortDefaults.remembers(line, in: library.library)
    }

    private func done() {
        var edit = MonthLineEdit(line, sortedInto: category)
        edit.appliesToSimilar = goesAlong && others > 0
        edit.remembers = isRemembered && canRemember
        do {
            try save(edit)
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

/// Who a transaction is from and its amount, on top of a sheet about it.
struct TransactionHead: View {
    let line: BankLine
    let account: Account

    @Environment(LibraryStore.self) private var library

    var body: some View {
        LineOrStack(
            Text(verbatim: TransactionWords.title(of: line, in: library.library.accounts))
                .font(.app(.headline))
                .fixedSize(horizontal: false, vertical: true),
            AmountText(line.amount, currency: account.currency, precision: .cents, signed: true)
                .font(.app(.title3).bold()),
            spread: true)
            .foregroundStyle(Palette.ink)
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .combine)
    }
}
