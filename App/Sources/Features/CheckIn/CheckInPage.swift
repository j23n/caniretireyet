import Glance
import Model
import SwiftUI
import Tracker

/// The open check-in (UI.md, "Check-in"). While numbers are missing: the
/// files to add, and every account in one list, those without a number
/// first, each with its last one. Once all are in: your last Monday and the
/// month as they'd be saved now, over the list, or beside it on the Mac and
/// iPad, and *Save*.
struct CheckInPage: View {
    let summary: CheckInSummary
    @Binding var saveError: String?
    @Binding var showsImport: Bool
    @Binding var showsPrices: Bool

    @Environment(CheckInStore.self) private var checkIn
    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale

    /// The number being typed or confirmed.
    @State private var typingNumber: MissingNumber?
    /// Whether the import opens once its sheet is gone: a sheet can't open
    /// over one that's closing.
    @State private var opensImport = false
    /// *Type a Value* for an account that has its number.
    @State private var typing: AccountAction?
    @State private var sorting: SortingMonth?

    /// The month whose transactions are being sorted.
    private struct SortingMonth: Identifiable {
        let id: YearMonth
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                banners
                if left > 0 {
                    filesButton
                    numbers
                } else if layout.isWide {
                    HStack(alignment: .top, spacing: Metrics.xl) {
                        VStack(alignment: .leading, spacing: Metrics.l) {
                            result(showsWhereItWent: true)
                        }
                        .frame(width: 360)
                        VStack(alignment: .leading, spacing: Metrics.l) {
                            numbers
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    result(showsWhereItWent: false)
                    numbers
                }
            }
            .padding(Metrics.l)
            .frame(maxWidth: layout.isWide && left == 0 ? Metrics.wideReadableWidth : Metrics.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .pricesUpdatedNotice()
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if left == 0 || before != nil { netWorthBar }
        }
        .onAppear { checkIn.updateOutlook() }
        .onChange(of: library.revision) { _, _ in checkIn.updateOutlook() }
        .onChange(of: checkIn.priceList) { _, _ in checkIn.updateOutlook() }
        .onChange(of: summary.date) { _, _ in checkIn.updateOutlook() }
        .sheet(item: $typingNumber, onDismiss: openImport) { missing in
            if let account = library.library.accounts[missing.account] {
                CheckInNumberSheet(missing: missing, account: account, from: checkIn.groups?.from) {
                    opensImport = true
                }
            }
        }
        .sheet(item: $typing) { action in
            AccountActionSheet(action: action)
        }
        .sheet(item: $sorting) { month in
            NavigationStack {
                SortScreen(months: [month.id])
            }
            #if os(macOS)
            .frame(minWidth: 480, minHeight: 620)
            #endif
        }
        .navigationDestination(for: MonthRoute.self) { route in
            MonthLinesScreen(route: route)
        }
        .navigationDestination(for: BrokerageRoute.self) { route in
            BrokerageMonthScreen(route: route)
        }
    }

    private func openImport() {
        if opensImport { showsImport = true }
        opensImport = false
    }

    @ViewBuilder
    private var banners: some View {
        // Without a banner it would still take the stack's spacing.
        if LibraryStatusBanners.showsAny(for: library) {
            LibraryStatusBanners()
        }
        if let error = saveError {
            StatusBanner(.error, "Couldn't save the check-in", message: error, personal: .message,
                         actionTitle: "Dismiss") {
                saveError = nil
            }
        }
        // Worked out when the check-in began: the values it saves on its date make it a saved one.
        let kind = checkIn.dateKind ?? CheckInDateMenu.kind(of: summary.date, in: library.library)
        if !layout.isWide {
            if let banner = CheckInDateMenu.shortBanner(for: kind, on: summary.date, locale: locale) {
                StatusBanner(.info, banner, personal: [.title])
            }
        } else if let banner = CheckInDateMenu.banner(for: kind, on: summary.date, latest: library.latestCheckIn,
                                                      locale: locale) {
            StatusBanner(.info, banner.title, message: banner.message, personal: [.title, .message])
        }
    }

    // MARK: The result

    /// How many accounts have no number yet.
    private var left: Int { checkIn.missing?.count ?? 0 }
    private var month: String { AmountFormat.monthName(summary.date, locale: locale) }

    /// Your last Monday, then the month.
    @ViewBuilder
    private func result(showsWhereItWent: Bool) -> some View {
        hero
        if let soFar {
            CheckInSoFarCard(soFar: soFar, title: month, budget: budget, showsDetails: showsWhereItWent)
        }
    }

    @ViewBuilder
    private var hero: some View {
        let outlook = checkIn.outlook
        let title = "If you save \(month) now"
        if let answer = outlook.answer {
            let words = CheckInAnswer.outlook(answer)
            DuskHero(title: title, date: LastMonday(answer)?.date, words: words.title,
                     line: AmountSentence(words.line), isWorking: outlook.isWorking,
                     hasLowHorizon: !layout.isWide) {
                if let move = move(of: answer) {
                    TodayMoveChip(move: move, onDusk: true)
                        .padding(.top, Metrics.s)
                }
            }
        } else if outlook.isWorking {
            DuskHero(title: title, words: "Working out your date…", wordsAreLong: true, isWorking: true)
        }
    }

    /// How the date moved since the check-in before.
    private func move(of answer: RetirementAnswer) -> LastMondayMove? {
        guard let before = CheckInAnswer.previousHeadline(before: summary.date, in: library.library) else {
            return nil
        }
        return LastMondayMove(answer: answer, history: [AnswerPoint(before)], latestCheckIn: summary.date)
    }

    /// What the month did: from the check-in before through this one's date.
    private var soFar: CheckInSoFar? {
        guard let from = checkIn.groups?.from else { return nil }
        let valuator = checkIn.valuator(on: summary.date)
        return CheckInSoFar(rate: valuator.savingsRate(from: from.adding(days: 1), through: summary.date),
                            split: summary.change.map { valuator.savedSplit(of: $0) },
                            longer: valuator.longerSavings(after: from, through: summary.date))
    }

    /// The month against its budget: "93 $ left over", and what it's of.
    private var budget: CheckInSoFarCard.Budget? {
        guard let counted = checkIn.budgetMonth,
              let result = budgets.result(counting: counted, plan: library.mainPlan) else { return nil }
        let words = BudgetWords(settings: library.settings, currency: library.baseCurrency, locale: locale,
                                spending: library.mainPlan?.spending)
        return CheckInSoFarCard.Budget(title: words.leftOver(result.leftOver), line: words.summary(result))
    }

    // MARK: Files and accounts

    /// The accounts, those without a number first, under how many are left;
    /// the prices, when one needs a look; and the transactions to sort.
    @ViewBuilder
    private var numbers: some View {
        if let groups = checkIn.groups, !groups.accounts.isEmpty {
            let missing = (checkIn.missing ?? []).map(\.account)
            VStack(alignment: .leading, spacing: Metrics.s) {
                HStack(alignment: .firstTextBaseline) {
                    Text(verbatim: left > 0 ? CheckInWording.toGo(left, of: groups.accounts.count) : "Accounts")
                        .font(.app(.headline))
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    if left == 0 {
                        Spacer(minLength: Metrics.s)
                        Button("Add Files…") { showsImport = true }
                            .textButtonStyle()
                            .disabled(!library.canEdit)
                            .accessibilityHint("Imports this month's statements and exports, each with a backup")
                    }
                }
                .padding(.horizontal, Metrics.xs)
                CardRows {
                    ForEach(missing + groups.accounts.filter { !missing.contains($0) }, id: \.self) { id in
                        if let account = library.library.accounts[id] {
                            row(account, groups)
                        }
                    }
                }
            }
        }
        pricesRow
        unsortedRow
    }

    /// *Add December's Files…*, while numbers are missing.
    private var filesButton: some View {
        Button {
            showsImport = true
        } label: {
            Label("Add \(month)'s Files…", systemImage: AppSymbol.importData)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
                .privacySensitiveInFeedback()
        }
        .buttonStyle(.borderedProminent)
        .controlSize(.large)
        .disabled(!library.canEdit)
        .accessibilityHint("Imports this month's statements and exports, each with a backup")
    }

    /// The prices, only when one couldn't be fetched or has no source. That
    /// they're updated is said in passing (`pricesUpdatedNotice()`).
    @ViewBuilder
    private var pricesRow: some View {
        let list = CheckInPriceList.make(date: summary.date, fetched: checkIn.priceList, library: library.library,
                                         locale: locale)
        if let status = CheckInPriceStatus.make(list, isFetching: checkIn.isFetchingPrices),
           status.kind == .needsAttention || status.kind == .notFetched {
            CardRows {
                Button {
                    showsPrices = true
                } label: {
                    CardRow(opens: true) {
                        Label {
                            Text(verbatim: status.title)
                        } icon: {
                            CheckInPriceStatusIcon(kind: status.kind)
                        }
                    } value: {
                        EmptyView()
                    } below: {
                        Text(verbatim: status.subtitle ?? "")
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.secondaryInk)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the prices and exchange rates")
            }
        }
    }

    /// An account: its number to type or confirm, else the one it has, which
    /// opens its month, its trades, or the value typed.
    @ViewBuilder
    private func row(_ account: Account, _ groups: CheckInGroups) -> some View {
        let missing = checkIn.missing?.first { $0.account == account.id }
        let words = CheckInRowWords(account, groups: groups, missing: missing,
                                    valuator: library.valuator, locale: locale)
        let label = CheckInAccountRow(name: account.name, words: words, amount: worth(of: account),
                                      currency: account.currency, confirms: missing?.asks == .holdings)
        if let missing {
            Button {
                typingNumber = missing
            } label: {
                label
            }
            .buttonStyle(.plain)
            .disabled(!library.canEdit)
        } else if let month = groups.month(of: account.id) {
            NavigationLink(value: MonthRoute(account: month.account, through: month.through)) { label }
                .buttonStyle(.plain)
        } else if let month = groups.investments.first(where: { $0.account == account.id }) {
            NavigationLink(value: BrokerageRoute(account: month.account, from: month.from, through: month.through)) {
                label
            }
            .buttonStyle(.plain)
        } else if account.acceptsTypedValues {
            Button {
                typing = AccountAction(.updateValue, account.id, date: summary.date)
            } label: {
                label
            }
            .buttonStyle(.plain)
            .disabled(!library.canEdit)
        } else {
            label
        }
    }

    /// What an account is worth on the date, in its own currency.
    private func worth(of account: Account) -> Decimal {
        checkIn.valuator(on: summary.date).value(of: account.id, on: summary.date, in: .account)?.knownValue ?? 0
    }

    /// The month's transactions without a category. They don't hold up *Save*.
    @ViewBuilder
    private var unsortedRow: some View {
        if let counted = checkIn.budgetMonth {
            let unsorted = SortQueue.unsorted(counted)
            if !unsorted.isEmpty {
                let words = BudgetWords(settings: library.settings, currency: library.baseCurrency, locale: locale)
                CardRows {
                    Button {
                        sorting = SortingMonth(id: counted.month)
                    } label: {
                        CardRow(opens: true) {
                            Text(verbatim: "\(Wording.count(unsorted.count, "transaction")) to sort")
                                .privacySensitiveInFeedback()
                        } value: {
                            Text("Sort")
                                .foregroundStyle(Palette.accent)
                        } below: {
                            if let line = words.notSorted([counted]) {
                                AmountSentenceText(line)
                                    .font(.app(.subheadline))
                                    .foregroundStyle(Palette.secondaryInk)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(!library.canEdit)
                }
            }
        }
    }

    // MARK: Net worth

    /// Net worth at the check-in before, while numbers are missing: "Net
    /// worth on Nov 30". `nil` once they're in, or before the first check-in.
    private var before: (title: String, amount: Decimal)? {
        guard left > 0, let date = library.valuator.previousCheckIn(before: summary.date) else { return nil }
        return ("Net worth on \(AmountFormat.shortDate(date, locale: locale))",
                library.valuator.netWorth(on: date).total)
    }

    /// "Net worth 336.850 € ▲ +4.395 €", and under it on the Mac and iPad
    /// what moved it: "saved +984 € · markets +1.307 €". While numbers are
    /// missing, the net worth of the check-in before alone, and no bar at
    /// the first check-in. Pinned to the bottom.
    private var netWorthBar: some View {
        let before = before
        return VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                Text(verbatim: before?.title ?? "Net worth")
                    .foregroundStyle(Palette.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: Metrics.s)
                AmountText(before?.amount ?? summary.netWorth.total, tabular: false)
                    .font(.app(.headline))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .fixedSize()
                if left == 0, let change = summary.change {
                    DeltaText(change.total.change)
                        .font(.app(.subheadline))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            if left == 0, let soFar, summary.change != nil, layout.isWide {
                AmountSentenceText(soFar.split(currency: library.baseCurrency, locale: locale))
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .multilineTextAlignment(.trailing)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, Metrics.xl)
        .padding(.vertical, Metrics.m)
        .frame(maxWidth: .infinity)
        .background(.bar)
        .overlay(alignment: .top) {
            Divider()
        }
        .accessibilityElement(children: .combine)
    }
}

/// An account in the check-in: its name over where its number stands, and
/// the number on the right with a check; without one yet, its last number
/// under the name and *Enter* or *Confirm* on the right.
private struct CheckInAccountRow: View {
    let name: String
    let words: CheckInRowWords
    let amount: Decimal
    let currency: CurrencyCode
    /// Whether what it holds is known, so there's only something to confirm.
    let confirms: Bool

    var body: some View {
        HStack(alignment: .center, spacing: Metrics.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: name)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .privacySensitiveInFeedback()
                AmountSentenceText(words.detail)
                    .font(.app(.subheadline))
                    .foregroundStyle(color)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            }
            Spacer(minLength: Metrics.s)
            if words.standing == .missing {
                Text(confirms ? "Confirm" : "Enter")
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.accent)
                    .padding(.horizontal, Metrics.m)
                    .padding(.vertical, 6)
                    .background(Palette.accent.opacity(0.12), in: Capsule())
                    .fixedSize()
            } else {
                AmountText(amount, currency: currency)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .fixedSize()
                    .layoutPriority(1)
                Image(systemName: words.standing == .done ? "checkmark.circle.fill" : "chevron.right")
                    .font(.app(.footnote).weight(.semibold))
                    .foregroundStyle(words.standing == .done ? Palette.good : Palette.mutedInk)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, Metrics.m)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var color: Color {
        switch words.standing {
        case .toFix: Palette.warning
        case .missing, .done, .kept: Palette.secondaryInk
        }
    }
}
