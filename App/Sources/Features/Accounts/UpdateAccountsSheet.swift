import Model
import SwiftUI
import Tracker

/// Bringing accounts up to date, one after the other (UI.md, "Update"):
/// each asks only what the app can't know (``Tracker/AccountUpdate``).
///
/// - What it holds is known: *Any transactions?*, since prices move its
///   value on their own.
/// - A plain balance: *What's the balance now?*, with the one it had filled
///   in, so *Still …* is one tap.
/// - Only its total is known, and markets move it: *What is it worth now?*,
///   or no new value yet.
/// - A current account or a card: its bank's file, or its totals.
///
/// Every answer can be taken back from what's to do (``ToDoCard``).
struct UpdateAccountsSheet: View {
    let accounts: [AccountID]

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0

    var body: some View {
        NavigationStack {
            // One account's page at a time, each with what's typed in it.
            Group {
                if let account = accounts.indices.contains(index) ? library.account(accounts[index]) : nil,
                   let update = library.valuator.accountUpdate(of: account.id, on: .today(), in: library.library) {
                    AccountUpdatePage(update: update, account: account, next: next)
                        .id(account.id)
                } else {
                    ContentUnavailableView("This account isn’t open anymore", systemImage: "questionmark.folder")
                }
            }
            .background(Palette.page)
            .navigationTitle(accounts.count > 1 ? "\(index + 1) of \(accounts.count)" : "Update")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(index == 0 ? "Cancel" : "Close") { dismiss() }
                }
                if accounts.count > 1 {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Skip", action: next)
                    }
                }
            }
        }
        #if os(iOS)
        .presentationDetents([.fraction(0.75), .large])
        #else
        .frame(minWidth: 440, idealWidth: 460, minHeight: 460, idealHeight: 540)
        #endif
    }

    /// Goes on with the account after this one, or closes after the last.
    private func next() {
        if index + 1 < accounts.count { index += 1 } else { dismiss() }
    }
}

// MARK: - One account

/// One account's question and its answers.
private struct AccountUpdatePage: View {
    let update: AccountUpdate
    let account: Account
    let next: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(PriceStore.self) private var prices
    @Environment(AppPreferences.self) private var preferences
    @Environment(AccountUpdateStore.self) private var updates
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.locale) private var locale
    @FocusState private var isFocused: Bool
    @State private var form: UpdateForm
    @State private var updater = InstrumentPriceUpdater()
    @State private var typesTotals = false
    @State private var addsTrade = false
    /// The wallet's last value before it's counted, once that's opened.
    @State private var countBefore: Valuation??
    /// How many trades the account had when the page opened.
    @State private var tradesBefore: Int?
    @State private var error: String?

    init(update: AccountUpdate, account: Account, next: @escaping () -> Void) {
        self.update = update
        self.account = account
        self.next = next
        _form = State(initialValue: UpdateForm(update, of: account))
    }

    private var words: UpdateWords { UpdateWords(today: update.date, locale: locale) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                heading
                switch update.question {
                case .transactions: transactions
                case .balance: balance
                case .worth: worth
                case .statement: statement
                case .count: count
                }
                if let error {
                    Text(verbatim: error)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(Metrics.l)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .disabled(!library.canEdit)
        .sheet(isPresented: $addsTrade) { AddTradeSheet(account: account.id) }
        .task { await fetchPrices() }
        .onAppear {
            form.locale = locale
            if tradesBefore == nil { tradesBefore = library.library.trades(for: account.id).count }
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            HStack(spacing: Metrics.s) {
                Circle()
                    .fill(account.group.color)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                Text(verbatim: account.name)
                    .privacySensitiveInFeedback()
            }
            .font(.app(.subheadline))
            .foregroundStyle(Palette.secondaryInk)
            Text(verbatim: words.question(update, of: account))
                .font(.app(.title2).bold())
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            AmountSentenceText(words.detail(update, of: account))
                .font(.app(.subheadline))
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback()
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Transactions

    /// What it holds and what prices did, then whether there's anything to add.
    @ViewBuilder
    private var transactions: some View {
        let added = max(library.library.trades(for: account.id).count - (tradesBefore ?? .max), 0)
        CardRows {
            let held = library.valuator.value(of: account.id, on: update.date, in: .account)
            ForEach(held?.components.filter { $0.value != 0 } ?? [], id: \.self) { part in
                CardRow { Text(verbatim: name(of: part)).privacySensitiveInFeedback() } value: {
                    if let value = part.value {
                        AmountText(value, currency: account.currency)
                    } else {
                        Text("No price")
                    }
                }
            }
            if added == 0, let change = update.pricesChange, change != 0 {
                CardRow("Prices since then") {
                    AmountText(change, currency: account.currency, signed: true)
                }
            }
            if let worth = update.worth {
                CardRow { Text("Worth today").fontWeight(.semibold) } value: {
                    AmountText(worth, currency: account.currency)
                        .fontWeight(.semibold)
                        .foregroundStyle(Palette.ink)
                }
            }
        }
        priceNote
        answers {
            // Without any yet, there's nothing to keep.
            if update.last != nil {
                main(added > 0 ? "Nothing Else" : "No Transactions") {
                    try updates.recordNoTransactions(of: account.id, trades: added)
                }
            }
            HStack(spacing: Metrics.s) {
                if account.recordsTrades {
                    other(added > 0 ? "Add Another" : "Add One") { addsTrade = true }
                }
                fileButton("Add Its File")
            }
        }
    }

    /// The day the prices are from, unless it's today, and whether today's
    /// are on their way.
    @ViewBuilder
    private var priceNote: some View {
        let oldest = library.valuator.oldestPrice(of: account.id, on: update.date)
        if updater.isRunning {
            HStack(spacing: Metrics.s) {
                ProgressView().controlSize(.small)
                Text("Getting today’s prices")
            }
            .font(.app(.footnote))
            .foregroundStyle(Palette.secondaryInk)
        } else if let oldest, oldest < update.date {
            Text(verbatim: "Prices from \(words.date(oldest)).")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback()
        }
    }

    private func name(of part: ValueComponent) -> String {
        switch part.kind {
        case .balance: "Balance"
        case .cash: "Cash"
        case .position(let id): library.library.instruments[id].map { $0.ticker ?? $0.name } ?? id.rawValue
        }
    }

    private func fetchPrices() async {
        guard update.question == .transactions, preferences.fetchPricesOnCheckIn else { return }
        await updater.updateHeld(by: account.id, library: library, prices: prices)
    }

    // MARK: A balance

    @ViewBuilder
    private var balance: some View {
        let isSame = form.change == 0
        amountField(account.kind.isLiability ? "What you owe" : "Balance", text: $form.balance)
        if let rest = form.rest, !isSame {
            CardRows {
                if form.asksInterest {
                    row("Interest", text: $form.interest)
                }
                CardRow { Text(verbatim: words.moved(rest, of: account)) } value: {
                    AmountText(abs(rest), currency: account.currency, precision: .cents)
                }
            }
        }
        answers {
            main(isSame ? unchangedTitle : saveTitle, isReady: form.isReady, saveBalance)
            if account.kind.hasStatements { fileButton("Add Its File Instead") }
        }
    }

    private var unchangedTitle: String {
        guard !redactionReasons.hidesAmounts, let balance = form.typedBalance else { return "Still the Same" }
        return "Still \(words.amount(balance, of: account))"
    }

    private var saveTitle: String {
        guard !redactionReasons.hidesAmounts, let balance = form.typedBalance else { return "Save" }
        return "Save \(words.amount(balance, of: account))"
    }

    private func saveBalance() throws {
        guard let balance = form.typedBalance, let paidIn = form.paidInAmount, let interest = form.interestAmount
        else { return }
        try updates.recordBalance(balance, change: form.change, paidIn: paidIn, interest: interest, of: account.id)
    }

    // MARK: What it's worth

    @ViewBuilder
    private var worth: some View {
        amountField("Worth now", text: $form.balance)
        if form.asksPaidIn {
            CardRows {
                row(words.paidIn(account), text: Binding(get: { form.paidInText }, set: { form.paidIn = $0 }))
                if let rest = form.rest {
                    CardRow { Text(verbatim: words.rest(account)) } value: {
                        AmountText(rest, currency: account.currency, precision: .cents, signed: true)
                    }
                }
            }
        }
        answers {
            main(saveTitle, isReady: form.isReady, saveBalance)
            other("No New Value Yet, Ask Next Month") {
                run { try updates.askAgain(about: account.id) }
            }
        }
    }

    // MARK: A bank's file, or the totals

    @ViewBuilder
    private var statement: some View {
        if typesTotals {
            CardRows {
                row("Balance today", text: $form.balance)
                row("Came in", text: $form.cameIn)
                row("Moved to your other accounts", text: $form.movedOut)
                if let spent = form.spent {
                    CardRow { Text("So you spent").fontWeight(.semibold) } value: {
                        AmountText(spent, currency: account.currency, precision: .cents)
                            .fontWeight(.semibold)
                            .foregroundStyle(spent < 0 ? Palette.critical : Palette.ink)
                    }
                }
            }
            note("Your budget won’t know what it was spent on. A file added later says it.")
            answers {
                main("Save", isReady: form.totalsAreReady) {
                    guard let balance = form.typedBalance, let spent = form.spent else { return }
                    try updates.recordTotals(balance: balance, cameIn: form.cameInAmount, spent: spent, of: account.id)
                }
                fileButton("Add the Bank’s File")
            }
        } else {
            if update.hasLines {
                note("Some of them are here already. Its file adds the rest, and the bank’s balance.")
            }
            answers {
                Button { addFile() } label: { Text("Add the Bank’s File").frame(maxWidth: .infinity) }
                    .buttonStyle(.borderedProminent)
                if !update.hasLines, update.before != nil {
                    HStack(spacing: Metrics.s) {
                        other("No Transactions") {
                            run { try updates.recordNoTransactions(of: account.id) }
                        }
                        if account.kind.recordsMoneyInOut {
                            other("Type the Totals") { typesTotals = true }
                        }
                    }
                }
            }
        }
    }

    // MARK: A wallet

    private var count: some View {
        answers {
            NavigationLink {
                let before = library.library.valuations(for: account.id).last
                CashCountScreen(id: account.id)
                    .onAppear { if countBefore == nil { countBefore = .some(before) } }
                    .onDisappear {
                        // Going back without saving counts nothing.
                        guard let countBefore, library.library.valuations(for: account.id).last != countBefore
                        else { return }
                        updates.counted(account.id)
                        next()
                    }
            } label: {
                Text("Count Your Cash").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
        }
    }

    // MARK: Pieces

    /// The answers, the one that fits most first.
    private func answers(@ViewBuilder _ buttons: () -> some View) -> some View {
        VStack(spacing: Metrics.s) { buttons() }
            .buttonStyle(.bordered)
            .controlSize(.large)
            .padding(.top, Metrics.xs)
    }

    private func main(_ title: String, isReady: Bool = true, _ record: @escaping () throws -> Void) -> some View {
        Button { run(record) } label: { Text(verbatim: title).frame(maxWidth: .infinity) }
            .buttonStyle(.borderedProminent)
            .disabled(!isReady)
            .privacySensitiveInFeedback()
    }

    private func other(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Text(verbatim: title).frame(maxWidth: .infinity) }
    }

    private func fileButton(_ title: String) -> some View {
        other(title) { addFile() }
    }

    /// The import, in this sheet's place.
    private func addFile() {
        navigation.leaveSheet { $0.startImport() }
    }

    /// Records an answer, then goes on.
    private func run(_ record: () throws -> Void) {
        do {
            try record()
            next()
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.app(.footnote))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func row(_ title: String, text: Binding<String>) -> some View {
        UpdateAmountRow(title: title, text: text, currency: account.currency)
    }

    /// The one amount asked for, large.
    private func amountField(_ title: String, text: Binding<String>) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
            Text(verbatim: AmountFormat.symbol(for: account.currency, locale: locale))
                .foregroundStyle(Palette.secondaryInk)
            TextField(title, text: text, prompt: Text(verbatim: "0"))
                .labelsHidden()
                .textFieldStyle(.plain)
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                #if os(iOS)
                .numberKeyboard(.numbersAndPunctuation)
                #endif
                .focused($isFocused)
        }
        .font(.app(.title).weight(.semibold))
        .typedFieldOutline(isFocused: isFocused)
        .background(Palette.card, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

/// An amount typed on a card's row: its name, then the field.
private struct UpdateAmountRow: View {
    let title: String
    @Binding var text: String
    let currency: CurrencyCode

    @FocusState private var isFocused: Bool

    var body: some View {
        LineOrStack(Text(verbatim: title).accessibilityHidden(true),
                    OutlinedAmountField(title: title, text: $text, currency: currency, isFocused: $isFocused),
                    spread: true)
            .font(.app(.body))
            .foregroundStyle(Palette.ink)
            .padding(.vertical, Metrics.s)
    }
}

// MARK: - A finished update

/// An account brought up to date today: a green check and what it got, or a
/// gray clock when there's nothing new yet, and *Undo*.
struct AccountUpdateRow: View {
    let done: AccountUpdateStore.Done

    @Environment(LibraryStore.self) private var library
    @Environment(AccountUpdateStore.self) private var updates
    @Environment(\.locale) private var locale

    var body: some View {
        let today = CalendarDate.today()
        if let account = library.account(done.account) {
            HStack(spacing: Metrics.m) {
                Image(systemName: done.isWaiting ? "clock" : "checkmark")
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(done.isWaiting ? Palette.secondaryInk : Palette.good)
                    .frame(width: EmojiDisc.size, height: EmojiDisc.size)
                    .background(done.isWaiting ? CategoryTint.neutral.surface : CategoryTint(.green).surface, in: Circle())
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: account.name)
                        .font(.app(.body))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback()
                    AmountSentenceText(UpdateWords(today: today, locale: locale).done(
                        done.result, of: account,
                        pricedOn: library.valuator.oldestPrice(of: account.id, on: today)))
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Metrics.s)
                if done.record != nil {
                    Button("Undo", action: undo)
                        .buttonStyle(.plain)
                        .font(.app(.subheadline).weight(.medium))
                        .foregroundStyle(Palette.accent)
                        .disabled(!library.canEdit)
                }
            }
            .padding(.vertical, Metrics.m)
        }
    }

    private func undo() {
        do {
            try updates.undo(done)
        } catch {
            library.reportError(LibraryStore.describe(error))
        }
    }
}

#Preview("A plain balance") {
    UpdateAccountsSheet(accounts: ["savings", "brokerage", "401k", "checking"])
        .previewEnvironment(PreviewLibrary.us)
}
