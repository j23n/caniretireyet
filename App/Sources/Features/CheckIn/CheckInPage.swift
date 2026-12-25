import Glance
import Model
import SwiftUI
import Tracker

/// The open check-in (UI.md, "Check-in"), the result first: your last
/// Monday and the month as they'd be saved now, with the estimates still
/// standing; the files to add; then every account in one list, an estimate
/// in a dashed outline until a file or you give it its number. *Save* waits
/// until none is left. On the Mac and iPad the result is beside the list.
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

    /// The estimate being confirmed or typed over.
    @State private var confirming: AccountEstimate?
    /// What its sheet opens once it's gone: a sheet can't open over one
    /// that's closing.
    @State private var opensNext: OpensNext?
    /// *Update Value* for an account that has its number.
    @State private var typing: AccountAction?
    @State private var sorting: SortingMonth?
    /// A trades account's month, opened from its estimate.
    @State private var openedTrades: BrokerageRoute?

    private enum OpensNext {
        case importing
        case trades(BrokerageRoute)
    }

    /// The month whose transactions are being sorted.
    private struct SortingMonth: Identifiable {
        let id: YearMonth
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                banners
                if layout.isRoomy {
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
            .frame(maxWidth: layout.isRoomy ? Metrics.wideReadableWidth : Metrics.readableWidth)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            netWorthBar
        }
        .onAppear { checkIn.updateOutlook() }
        .onChange(of: library.revision) { _, _ in checkIn.updateOutlook() }
        .onChange(of: checkIn.priceList) { _, _ in checkIn.updateOutlook() }
        .onChange(of: summary.date) { _, _ in checkIn.updateOutlook() }
        .sheet(item: $confirming, onDismiss: openNext) { estimate in
            if let account = library.library.accounts[estimate.account] {
                CheckInNumberSheet(estimate: estimate, account: account,
                                   addFile: { opensNext = .importing }, openTrades: { opensNext = .trades($0) })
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
        .navigationDestination(item: $openedTrades) { route in
            BrokerageMonthScreen(route: route)
        }
    }

    private func openNext() {
        defer { opensNext = nil }
        switch opensNext {
        case .importing: showsImport = true
        case .trades(let route): openedTrades = route
        case nil: break
        }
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

    private var left: Int { checkIn.estimates?.count ?? 0 }
    private var month: String { AmountFormat.monthName(summary.date, locale: locale) }

    /// Your last Monday, then the month.
    @ViewBuilder
    private func result(showsWhereItWent: Bool) -> some View {
        hero
        if let soFar {
            CheckInSoFarCard(soFar: soFar, title: CheckInWording.monthTitle(month, left: left), isEstimated: left > 0,
                             budget: budget, showsDetails: showsWhereItWent)
        }
    }

    @ViewBuilder
    private var hero: some View {
        let outlook = checkIn.outlook
        let title = left > 0 ? "If \(month) went as usual" : "If you save \(month) now"
        if let answer = outlook.answer {
            let words = CheckInAnswer.outlook(answer)
            DuskHero(title: title, date: LastMonday(answer)?.date, words: words.title,
                     line: AmountSentence(words.line), isWorking: outlook.isWorking,
                     hasLowHorizon: !layout.isRoomy) {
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

    /// What the month did, estimates included: from the check-in before
    /// through this one's date.
    private var soFar: CheckInSoFar? {
        guard let from = checkIn.groups?.from, let valuator = checkIn.estimatedValuator else { return nil }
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

    @ViewBuilder
    private var numbers: some View {
        files
        if let groups = checkIn.groups, !groups.accounts.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.s) {
                Text(verbatim: CheckInWording.left(checkIn.estimates, of: groups.accounts.count))
                    .font(.app(.headline))
                    .foregroundStyle(left == 0 ? Palette.good : Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.horizontal, Metrics.xs)
                if left > 0 {
                    Text(verbatim: "Save waits until each has its real number: from its file, typed, or confirmed.")
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, Metrics.xs)
                }
                CardRows {
                    ForEach(groups.accounts, id: \.self) { id in
                        if let account = library.library.accounts[id] {
                            row(account, groups)
                        }
                    }
                }
            }
        }
        unsortedRow
    }

    /// *Add December's Files…*, and the prices' status under it.
    private var files: some View {
        let list = CheckInPriceList.make(date: summary.date, fetched: checkIn.priceList, library: library.library,
                                         locale: locale)
        let status = CheckInPriceStatus.make(list, isFetching: checkIn.isFetchingPrices, locale: locale)
        return VStack(alignment: .leading, spacing: Metrics.s) {
            Button {
                showsImport = true
            } label: {
                Label("Add \(month)'s Files…", systemImage: AppSymbol.importData)
                    .fontWeight(.semibold)
                    .frame(maxWidth: .infinity)
                    .privacySensitiveInFeedback()
            }
            .modifier(CheckInFilesButtonStyle(isProminent: left > 0))
            .controlSize(.large)
            .disabled(!library.canEdit)
            .accessibilityHint("Imports this month's statements and exports, each with a backup")
            if let status {
                Button {
                    showsPrices = true
                } label: {
                    Label {
                        Text(verbatim: status.shortTitle)
                            .foregroundStyle(status.kind == .updated ? Palette.good : Palette.ink)
                    } icon: {
                        CheckInPriceStatusIcon(kind: status.kind)
                    }
                    .font(.app(.subheadline))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, Metrics.xs)
                .accessibilityLabel(Text(verbatim: status.title))
                .accessibilityHint("Opens the prices and exchange rates")
            }
        }
    }

    /// An account: its estimate to confirm, else its number, which opens
    /// its month, its trades, or the value typed.
    @ViewBuilder
    private func row(_ account: Account, _ groups: CheckInGroups) -> some View {
        let words = CheckInRowWords(account, groups: groups, estimate: checkIn.estimates?[account.id],
                                    valuator: library.valuator, locale: locale)
        let label = CheckInAccountRow(name: account.name, words: words, amount: worth(of: account),
                                      currency: account.currency)
        if let estimate = checkIn.estimates?[account.id] {
            Button {
                confirming = estimate
            } label: {
                label
            }
            .buttonStyle(.plain)
            .disabled(!library.canEdit)
            .accessibilityHint("Confirms or changes the estimate")
        } else if let month = groups.money.first(where: { $0.account == account.id }) {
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
        if let estimate = checkIn.estimates?[account.id] { return estimate.worth }
        return checkIn.valuator(on: summary.date).value(of: account.id, on: summary.date, in: .account)?.knownValue ?? 0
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
                            Text(verbatim: "\(Wording.count(unsorted.count, "transaction")) to look at")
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

    /// "Net worth, estimated 336.850 € ▲ +4.395 €", and under it on the Mac
    /// and iPad what moved it: "saved +984 € · markets +1.307 €".
    /// Pinned to the bottom.
    private var netWorthBar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                Text(left > 0 ? "Net worth, estimated" : "Net worth")
                    .foregroundStyle(Palette.secondaryInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: Metrics.s)
                AmountText(summary.netWorth.total, tabular: false)
                    .font(.app(.headline))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .fixedSize()
                if let change = summary.change {
                    DeltaText(change.total.change)
                        .font(.app(.subheadline))
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            if let soFar, summary.change != nil, layout.isWide {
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

/// *Add December's Files…* is the page's one filled button while numbers
/// are missing.
private struct CheckInFilesButtonStyle: ViewModifier {
    let isProminent: Bool

    func body(content: Content) -> some View {
        if isProminent {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

/// An account in the check-in: its name over what its number stands on,
/// and the number on the right, in the accent and a dashed outline while
/// it's an estimate.
private struct CheckInAccountRow: View {
    let name: String
    let words: CheckInRowWords
    let amount: Decimal
    let currency: CurrencyCode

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
            if words.standing == .estimated {
                AmountText(amount, currency: currency)
                    .foregroundStyle(Palette.accent)
                    .lineLimit(1)
                    .fixedSize()
                    .typedFieldOutline(isFocused: false, isEstimate: true)
                    .layoutPriority(1)
            } else {
                AmountText(amount, currency: currency)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .fixedSize()
                    .layoutPriority(1)
            }
            Image(systemName: words.standing == .done ? "checkmark.circle.fill" : "chevron.right")
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(words.standing == .done ? Palette.good : Palette.mutedInk)
                .accessibilityHidden(true)
        }
        .padding(.vertical, Metrics.m)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(words.standing == .estimated ? Text("Estimated") : Text(verbatim: ""))
    }

    private var color: Color {
        switch words.standing {
        case .toFix: Palette.warning
        case .estimated, .done, .kept: Palette.secondaryInk
        }
    }
}
