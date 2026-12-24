import Model
import SwiftUI
import Tracker

/// Typing what an account is worth (UI.md, "Typing a balance"): the balance
/// and what was put in, each to type or drag, and what that leaves for the
/// markets.
struct AccountBalanceScreen: View {
    let id: AccountID
    /// The day to start with, for a month's end; today otherwise.
    var date: CalendarDate?
    /// What it's estimated to be worth then, for one that loses value.
    var estimate: Decimal?

    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var form: TypedValueForm?
    /// The balance the page opened with, which the slider goes around.
    @State private var start: Decimal = 0
    /// What stopped *Save*.
    @State private var problems: [String] = []
    @State private var isSaving = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let account = library.account(id), account.acceptsTypedValues {
                    if let form = Binding($form) { content(form, account: account) }
                } else {
                    ContentUnavailableView("This account takes no typed balance", systemImage: "questionmark.folder")
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Balance")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
        .onAppear(perform: load)
    }

    @ViewBuilder
    private func content(_ binding: Binding<TypedValueForm>, account: Account) -> some View {
        let form = binding.wrappedValue
        let previous = library.valuator.previousValuation(for: account.id, before: form.date)
        header(form, account: account, previous: previous)
        amounts(binding, account: account)
        if let rest = form.rest(since: previous, locale: locale) { self.rest(rest, form, account: account) }
        day(binding, account: account)
        AccountMonthsCard(values: months(form), currency: account.currency, tint: tint(account))
        ForEach(problems, id: \.self) { problem in
            Text(verbatim: problem)
                .font(.app(.callout))
                .foregroundStyle(Palette.critical)
                .fixedSize(horizontal: false, vertical: true)
        }
        Button { save(form, account: account) } label: {
            Text("Save").frame(maxWidth: .infinity)
        }
        .buttonStyle(.calm(.main))
        .disabled(!library.canEdit || isSaving)
    }

    private func tint(_ account: Account) -> BlockTint { BlockTint(AccountsHomeWords.color(account.kind)) }

    private func header(_ form: TypedValueForm, account: Account, previous: Valuation?) -> some View {
        let words = AccountsHomeWords(currency: account.currency, locale: locale)
        let typed = form.typedBalance(locale: locale)
        return AccountHeader(emoji: AccountsHomeWords.emoji(account.kind), tint: tint(account), title: account.name,
                             isPersonal: true) {
            AmountText(typed ?? 0, currency: account.currency, tabular: false)
                .font(.app(.largeTitle).bold())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let typed, let previous, let before = previous.balance {
                AmountSentenceText(words.change(of: account, by: typed - before, since: previous.date, on: form.date))
                    .font(.app(.callout))
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            }
        }
    }

    // MARK: The amounts

    private func amounts(_ form: Binding<TypedValueForm>, account: Account) -> some View {
        let tint = tint(account).solid, currency = account.currency
        return VStack(alignment: .leading, spacing: Metrics.l) {
            TypedAmountSlider(title: account.kind.isLiability ? "Still to pay" : "Balance", text: form.balance,
                              currency: currency, dial: AmountDial(around: abs(start)), tint: tint)
            if form.wrappedValue.asksWhatMoved {
                let moved = AmountDial(upTo: abs(start) / 20)
                switch form.wrappedValue.whatMoved {
                case .nothing:
                    EmptyView()
                case .added:
                    TypedAmountSlider(title: form.wrappedValue.addedLabel, text: form.added, currency: currency,
                                      dial: moved, tint: tint)
                case .moneyInOut:
                    TypedAmountSlider(title: "Came in", text: form.cameIn, currency: currency, dial: moved, tint: tint)
                    TypedAmountSlider(title: "Went out", text: form.wentOut, currency: currency, dial: moved,
                                      tint: tint)
                    TypedAmountSlider(title: "Interest", text: form.interest, currency: currency, dial: moved,
                                      tint: tint)
                }
                Text(verbatim: TypedValueText.whatMovedFooter(form.wrappedValue.whatMoved))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .calmCard()
    }

    private func rest(_ amount: Decimal, _ form: TypedValueForm, account: Account) -> some View {
        LineOrStack(Text(verbatim: AccountsHomeWords.rest(form.whatMoved, of: account.kind)),
                    AmountText(amount, currency: account.currency, signed: true)
                        .font(.app(.body).weight(.semibold)), spread: true)
            .font(.app(.body))
            .foregroundStyle(Palette.ink)
            .accessibilityElement(children: .combine)
            .calmCard()
    }

    private func day(_ form: Binding<TypedValueForm>, account: Account) -> some View {
        let latest = TypedValueForm.latestDate(of: account, today: .today())
        return VStack(alignment: .leading, spacing: Metrics.s) {
            DatePicker("On", selection: form.dateValue, in: ...latest.dateValue, displayedComponents: .date)
                .personalControl()
                .frame(minHeight: Calm.touchTarget)
            if form.wrappedValue.replacesValue(in: library.library) {
                note("There’s already a value on this day. Saving replaces it.")
            }
            if let text = AccountValueNotes.openingMove(date: form.wrappedValue.date, account: account,
                                                        locale: locale) {
                note(text)
            }
        }
        .font(.app(.body))
        .calmCard()
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.app(.subheadline))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .privacySensitiveInFeedback()
    }

    /// The months until the day, with what's typed as the last.
    private func months(_ form: TypedValueForm) -> [MonthValue] {
        var values = library.valuator.monthValues(of: id, through: form.date, count: 12, in: .account)
        if let typed = form.typedBalance(locale: locale), !values.isEmpty { values[values.count - 1].value = typed }
        return values
    }

    // MARK: Loading and saving

    private func load() {
        guard form == nil, let account = library.account(id) else { return }
        let date = TypedValueForm.latestDate(of: account, today: self.date ?? .today())
        let previous = library.valuator.latestValuation(for: id, onOrBefore: date)
        if self.date != nil {
            // Typed for that day already, it's changed.
            form = CheckInTypedValue.form(for: account, on: date, valuator: library.valuator,
                                          estimate: estimate, locale: locale)
        } else {
            form = TypedValueForm(new: account, on: date, previous: previous,
                                  firstValue: TypedValueForm.firstValue(of: id, in: library.library), locale: locale)
        }
        start = previous?.balance ?? 0
    }

    private func save(_ form: TypedValueForm, account: Account) {
        problems = form.problems(for: account, today: .today(), locale: locale)
        guard problems.isEmpty, let valuation = form.valuation(locale: locale) else { return }
        isSaving = true
        Task {
            do {
                try await library.saveTypedValue(valuation)
                dismiss()
            } catch {
                problems = [LibraryStore.describe(error)]
            }
            isSaving = false
        }
    }
}

/// An amount to type, with a slider under it for a rough one.
struct TypedAmountSlider: View {
    let title: String
    @Binding var text: String
    let currency: CurrencyCode
    let dial: AmountDial
    var tint: Color = Calm.link

    @FocusState private var isFocused: Bool
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            LineOrStack(Text(verbatim: title).font(.app(.body)).foregroundStyle(Palette.ink).accessibilityHidden(true),
                        OutlinedAmountField(title: title, text: $text, currency: currency, isFocused: $isFocused),
                        spread: true)
            // Without `step`, which draws a mark at every step on the Mac.
            Slider(value: dragged, in: dial.range) {
                Text(verbatim: title)
            }
            .labelsHidden()
            .tint(tint)
            // The field above says and takes the same amount.
            .accessibilityHidden(true)
        }
    }

    private var dragged: Binding<Double> {
        Binding {
            dial.position(of: AmountInput.parse(text, locale: locale).value)
        } set: {
            isFocused = false
            text = AmountInput.text(for: dial.amount(at: $0), locale: locale)
        }
    }
}

#Preview("Typing a balance") {
    NavigationStack { AccountBalanceScreen(id: "casa") }.previewEnvironment()
}
