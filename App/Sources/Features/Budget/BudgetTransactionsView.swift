import Model
import SwiftUI
import Tracker

/// A month's transactions on ``BudgetScreen``: a search, chips for what to
/// show, and the transactions by day, each opening its page
/// (``TransactionScreen``).
struct BudgetTransactionsView: View {
    let month: BudgetMonth
    /// Whether the one chosen is beside the list (``BudgetTransactionBeside``).
    var isBesideOne = false

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    private var words: TransactionWords {
        TransactionWords(settings: library.settings, accounts: library.library.accounts, locale: locale)
    }

    var body: some View {
        let words = self.words
        let place = navigation.budgetPlace
        let filter = words.shown(place.filter, in: month)
        let lines = words.lines(place.filter, search: place.search, in: month)
        if month.lines.isEmpty {
            empty
        } else {
            @Bindable var navigation = navigation
            TransactionSearch(text: $navigation.budgetPlace.search)
            VStack(alignment: .leading, spacing: Metrics.s) {
                chips(words.filters(month), filter, words)
                let categories = words.categories(filter, in: month)
                if !categories.isEmpty { categoryChips(categories, filter, words) }
            }
            if lines.isEmpty {
                nothingFound
            } else {
                AmountSentenceText(words.summary(lines, currency: month.currency))
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                let unsorted = SortQueue.unsorted(month).count
                if filter == .notSorted, unsorted > 0 {
                    NavigationLink(value: BudgetPage.sort(month.month)) {
                        Text(verbatim: unsorted == 1 ? "Sort It" : "Sort the \(unsorted)")
                    }
                    .buttonStyle(.calm(.main))
                }
                TransactionDays(lines: lines, words: words, choice: isBesideOne ? choice(in: lines) : nil)
            }
        }
        if month.lines.isEmpty || [.all, .notSorted].contains(filter), navigation.budgetPlace.search.isEmpty,
           let note = words.withoutLine(month.spentWithoutLine, currency: month.currency) {
            withoutLine(note)
        }
    }

    private func choice(in lines: [BudgetLine]) -> TransactionChoice {
        TransactionChoice(chosen: SideChoice.line(navigation.budgetPlace.line, in: lines)) {
            navigation.budgetPlace.line = $0
        }
    }

    // MARK: Chips

    private func chips(_ filters: [BudgetLineFilter], _ shown: BudgetLineFilter, _ words: TransactionWords)
        -> some View {
        // A category's chip is in the row below, and its group's is chosen here.
        let group = category(shown).map { BudgetLineFilter.category(month.spending.group(of: $0.id)) } ?? shown
        return ChipRow {
            ForEach(filters, id: \.self) { filter in
                let category = self.category(filter)
                Chip(title: words.title(filter), emoji: category?.effectiveEmoji, isChosen: filter == group,
                     isPersonal: category.map { !$0.isBuiltIn } ?? false) {
                    navigation.budgetPlace.filter = filter == group ? .all : filter
                }
            }
        }
    }

    private func category(_ filter: BudgetLineFilter) -> SpendingCategory? {
        guard case .category(let id) = filter else { return nil }
        return library.settings.category(id)
    }

    private func categoryChips(_ ids: [CategoryID], _ shown: BudgetLineFilter, _ words: TransactionWords)
        -> some View {
        ChipRow {
            ForEach(ids, id: \.self) { id in
                let category = library.settings.category(id)
                let group = month.spending.group(of: id)
                // What names only the group has no chip of its own to tell from it.
                if id != group {
                    let isChosen = shown == .category(id)
                    Chip(title: category.name, emoji: category.effectiveEmoji, isChosen: isChosen,
                         isPersonal: !category.isBuiltIn, tint: BlockTint(library.settings.category(group))) {
                        navigation.budgetPlace.filter = .category(isChosen ? group : id)
                    }
                }
            }
        }
    }

    // MARK: Nothing to show

    private var empty: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text("No transactions in this month")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
            Text("They come from your bank’s files.")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
            Button("Bring In Files…") { navigation.startImport() }
                .buttonStyle(.calm(.quiet))
                .disabled(!library.canEdit)
        }
        .calmCard()
    }

    private var nothingFound: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text("Nothing found")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
            Button("Show All") {
                navigation.budgetPlace.search = ""
                navigation.budgetPlace.filter = .all
            }
            .buttonStyle(.calm(.quiet))
        }
        .calmCard()
    }

    private func withoutLine(_ note: AmountSentence) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            AmountSentenceText(note)
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Button("Money In and Out") { navigation.budgetPath.append(AccountsPage.months) }
                .buttonStyle(.calm(.quiet))
        }
        .calmCard()
    }
}

/// The transaction chosen in ``BudgetTransactionsView``, beside the list.
struct BudgetTransactionBeside: View {
    let month: BudgetMonth

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        let words = TransactionWords(settings: library.settings, accounts: library.library.accounts, locale: locale)
        let place = navigation.budgetPlace
        if let key = SideChoice.line(place.line, in: words.lines(place.filter, search: place.search, in: month)) {
            TransactionBeside(key: key).id(key)
        }
    }
}

/// Which transaction of a list is beside it, and what choosing another does.
struct TransactionChoice {
    let chosen: BankLineKey?
    let choose: (BankLineKey) -> Void
}

/// A search for transactions, by the bank's text or their category.
struct TransactionSearch: View {
    @Binding var text: String

    var body: some View {
        HStack(spacing: Metrics.s) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Palette.secondaryInk)
                .accessibilityHidden(true)
            TextField("Shop or category", text: $text)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .foregroundStyle(Palette.ink)
                .privacySensitiveInFeedback()
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Palette.secondaryInk)
                        .frame(width: Calm.touchTarget, height: Calm.touchTarget)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Clear")
            }
        }
        .font(.app(.body))
        .padding(.leading, Metrics.l)
        .padding(.trailing, Metrics.xs)
        .frame(minHeight: Calm.touchTarget)
        .background(Palette.card, in: Capsule(style: .continuous))
    }
}

/// Transactions by day, newest first, each opening its page.
struct TransactionDays: View {
    let lines: [BudgetLine]
    let words: TransactionWords
    /// Set for a list of several years, whose days then say theirs.
    var today: CalendarDate?
    /// Set where the chosen one is beside the list.
    var choice: TransactionChoice?

    var body: some View {
        LazyVStack(alignment: .leading, spacing: Metrics.l) {
            ForEach(TransactionWords.days(lines)) { day in
                self.day(day)
            }
        }
    }

    private func day(_ day: TransactionWords.Day) -> some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: words.day(day.date, today: today))
                    .privacySensitiveInFeedback()
                Spacer(minLength: Metrics.s)
                if day.spent != 0 {
                    AmountText(day.spent)
                }
            }
            .font(.app(.callout))
            .foregroundStyle(Palette.secondaryInk)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            TransactionRows(lines: day.lines, words: words, choice: choice)
        }
    }
}

/// A card of transactions, each opening its page, or shown beside the list.
struct TransactionRows: View {
    let lines: [BudgetLine]
    let words: TransactionWords
    var choice: TransactionChoice?

    var body: some View {
        VStack(spacing: Metrics.xs) {
            ForEach(lines) { line in
                if let choice {
                    let isChosen = line.id == choice.chosen
                    Button { choice.choose(line.id) } label: {
                        TransactionRow(line: line, words: words)
                            .background {
                                if isChosen {
                                    RoundedRectangle(cornerRadius: Calm.blockRadius, style: .continuous)
                                        .fill(Calm.quiet)
                                        .padding(.horizontal, -Metrics.s)
                                }
                            }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(isChosen ? .isSelected : [])
                } else {
                    NavigationLink(value: BudgetPage.transaction(line.id)) {
                        TransactionRow(line: line, words: words)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .calmCard()
    }
}

/// A transaction: its emoji, the bank's text, its category and its amount.
struct TransactionRow: View {
    let line: BudgetLine
    let words: TransactionWords

    var body: some View {
        HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: words.emoji(line.kind), tint: words.group(line.kind).map(BlockTint.init) ?? .neutral)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: TransactionWords.title(of: line.line, in: words.accounts))
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: words.detail(line))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .lineLimit(1)
            .privacySensitiveInFeedback()
            Spacer(minLength: Metrics.s)
            TransactionAmount(amount: line.amount, currency: words.accounts[line.line.account]?.currency)
                .font(.app(.body).weight(.semibold))
        }
        .opacity(line.kind == .removed ? 0.6 : 1)
        .frame(minHeight: Calm.touchTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// A transaction's amount: money out as it is, money in with a plus.
struct TransactionAmount: View {
    /// Money in positive.
    let amount: Decimal
    let currency: CurrencyCode?
    /// The color of money out, and on a colored card of money in too.
    var ink: Color?

    var body: some View {
        AmountText(abs(amount), currency: currency, precision: .cents, signed: amount > 0)
            .foregroundStyle(ink ?? (amount > 0 ? Calm.link : Palette.ink))
            .lineLimit(1)
            .layoutPriority(1)
    }
}

/// Chips in a row that scrolls sideways.
struct ChipRow<Chips: View>: View {
    @ViewBuilder let chips: Chips

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: Metrics.s) { chips }
        }
        .scrollClipDisabled()
    }
}

/// One choice of several, as a capsule: with a group's color, or the app's.
struct Chip: View {
    let title: String
    var emoji: String?
    let isChosen: Bool
    /// Whether the title is the person's own, such as a category's name.
    var isPersonal = false
    var tint: BlockTint?
    let choose: () -> Void

    var body: some View {
        Button(action: choose) {
            HStack(spacing: Metrics.xs) {
                if let emoji {
                    Text(verbatim: emoji).accessibilityHidden(true)
                }
                Text(verbatim: title)
                    .privacySensitiveInFeedback(isPersonal)
            }
            .font(.app(.callout).weight(.semibold))
            .lineLimit(1)
            .foregroundStyle(isChosen ? chosenInk : tint?.ink ?? Palette.ink)
            .padding(.horizontal, Metrics.l)
            .frame(minHeight: Calm.touchTarget)
            .background(isChosen ? tint?.ink ?? Calm.accent : tint?.surface ?? Palette.card,
                        in: Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// A chosen chip swaps its color's surface and ink.
    private var chosenInk: Color { tint?.surface ?? .white }
}
