import Model
import SwiftUI
import Tracker

/// *Month by month* (UI.md, "Month by month"): where every account stands
/// since the last check-in, then the check-ins before it.
///
/// - *December so far*: each account, up to date or with *Update*, which
///   asks what's new in it (``UpdateAccountsSheet``), and one tap for all
///   those without transactions (``MonthSoFarSection``).
/// - On a wide page, what each account was worth at the last check-ins, with
///   the month a value is from when it's from before
///   (``AccountMonthsTable``).
/// - *Earlier*: a row for each check-in, which opens its cash, savings and
///   brokerage months (``MoneyMonthScreen``), also to fix one: the months
///   after it follow.
/// - *Add Files…* opens the import for as many files as you have, of any
///   month.
struct MonthsScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(CheckInStore.self) private var checkIn
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @State private var showsOlder = false
    /// The month whose lines open, from another screen.
    @State private var opened: MonthRoute?

    /// How many check-ins show before *Show Older Months*.
    private static let recentCount = 6

    var body: some View {
        let shown = library.library.moneyMonths(limit: showsOlder ? nil : Self.recentCount)
        let count = library.library.moneyMonthCount()
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.xl) {
                if !library.hasNoAccounts {
                    MonthSoFarSection(nextCheckIn: nextCheckIn)
                    if layout.isWide {
                        MonthFilesCard()
                        AccountMonthsTable(checkIns: shown.reversed().map { ($0.from, $0.through) })
                    }
                }
                if !shown.isEmpty { EarlierMonths(months: shown) }
                if shown.count < count {
                    Button("Show Older Months") { showsOlder = true }
                }
            }
            .padding(layout.gutter)
            .frame(maxWidth: Metrics.wideReadableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Month by month")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Files…") { navigation.startImport() }
                    .disabled(!library.canEdit)
                    .help("Imports as many files as you have, of any month")
            }
        }
        .navigationDestination(for: MonthRoute.self) { route in
            MonthLinesScreen(route: route)
        }
        .navigationDestination(for: BrokerageRoute.self) { route in
            BrokerageMonthScreen(route: route)
        }
        .navigationDestination(for: MoneyMonthRoute.self) { route in
            MoneyMonthScreen(route: route, next: nextCheckIn)
        }
        .navigationDestination(item: $opened) { route in
            MonthLinesScreen(route: route)
        }
        .onChange(of: navigation.monthRoute, initial: true) { _, route in
            guard let route else { return }
            opened = route
            navigation.monthRoute = nil
        }
        .overlay {
            if library.hasNoAccounts {
                ContentUnavailableView {
                    Label("No months yet", systemImage: "calendar")
                } description: {
                    Text("Add an account, and its months show here.")
                }
            }
        }
    }

    /// The check-in still to come: the one under way, else the next one due.
    private var nextCheckIn: CalendarDate {
        let status = checkIn.status
        return status.openDate ?? status.nextCheckIn
    }
}

extension MonthRoute: Identifiable {
    var id: String { "\(account) \(through)" }
}

/// A check-in's months on iPhone, opened from its row under *Earlier*.
struct MoneyMonthRoute: Hashable, Sendable {
    var through: CalendarDate
}

/// One check-in's months: its title, how many are left to do or what came
/// in, was spent and saved, and a row per account.
private struct MoneyMonthSection: View {
    let month: MoneyMonth
    var showsTitle = true
    let importCSV: (MonthRoute) -> Void
    let typeTotals: (MonthRoute) -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        let brokerage = library.valuator.brokerageMonths(after: month.from, through: month.through,
                                                         in: library.library)
        let allDone = month.toDo.isEmpty && brokerage.allSatisfy(\.status.isDone)
        VStack(alignment: .leading, spacing: Metrics.s) {
            HStack(alignment: .firstTextBaseline) {
                if showsTitle {
                    Text(MonthText.title(month.through, locale: locale))
                        .font(.cardTitle)
                        .privacySensitiveInFeedback()
                }
                Spacer(minLength: Metrics.s)
                Text(MonthText.progress(month, brokerage: brokerage))
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(allDone ? Palette.good : Palette.secondaryInk)
            }
            if month.isCheckedIn, let totals {
                MonthTotalsStrip(cameIn: totals.income, spent: totals.spent, saved: totals.saved)
            }
            CardRows {
                ForEach(month.parts) { accountMonth in
                    MonthAccountRow(month: accountMonth, isPart: accountMonth.through != month.through,
                                    importCSV: { importCSV(route(accountMonth)) },
                                    typeTotals: { typeTotals(route(accountMonth)) })
                }
                ForEach(brokerage) { brokerageMonth in
                    BrokerageMonthRow(month: brokerageMonth)
                }
            }
        }
    }

    private func route(_ accountMonth: AccountMonth) -> MonthRoute {
        MonthRoute(account: accountMonth.account, through: accountMonth.through)
    }

    /// What came in, was spent and saved over the month, as the savings
    /// rate counts them.
    private var totals: SavingsRate? {
        guard let from = month.from else { return nil }
        return library.valuator.savingsRate(from: from.adding(days: 1), through: month.through)
    }
}

/// *Earlier* on iPhone: each check-in before the newest as one row, with
/// how many of its months are left to do or what it saved, and the accounts
/// that had nothing new, opening it.
private struct EarlierMonths: View {
    let months: [MoneyMonth]

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            Text("Earlier")
                .font(.pageHeading)
            CardRows {
                ForEach(months) { month in
                    EarlierMonthRow(month: month)
                }
            }
        }
    }
}

/// "September 2026 · All done · saved 1.346 €", opening the check-in's
/// months.
private struct EarlierMonthRow: View {
    let month: MoneyMonth

    @Environment(LibraryStore.self) private var library
    @Environment(\.baseCurrency) private var baseCurrency
    @Environment(\.locale) private var locale

    var body: some View {
        let brokerage = library.valuator.brokerageMonths(after: month.from, through: month.through,
                                                         in: library.library)
        let toDo = month.toDo.count + brokerage.filter { !$0.status.isDone }.count
        let hasOff = month.parts.contains { if case .off = $0.status { true } else { false } }
            || brokerage.contains { if case .off = $0.status { true } else { false } }
        NavigationLink(value: MoneyMonthRoute(through: month.through)) {
            HStack(spacing: Metrics.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(MonthText.title(month.through, locale: locale))
                        .font(.app(.body).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback()
                    AmountSentenceText(status(toDo: toDo, brokerage: brokerage))
                        .font(.app(.subheadline))
                        .foregroundStyle(toDo == 0 ? Palette.good : hasOff ? Palette.warning : Palette.secondaryInk)
                }
                Spacer(minLength: Metrics.s)
                Text(toDo == 0 ? "Open" : hasOff ? "Fix" : "Check")
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(toDo > 0 && hasOff ? Palette.warning : Palette.accent)
                Image(systemName: "chevron.right")
                    .font(.app(.footnote).weight(.semibold))
                    .foregroundStyle(Palette.mutedInk)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Metrics.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    /// "All done · saved 1.346 €", or "1 of 5 to do".
    private func status(toDo: Int, brokerage: [BrokerageMonth]) -> AmountSentence {
        let progress = AmountSentence(MonthText.progress(month, brokerage: brokerage)) + AmountSentence(notUpdated)
        guard toDo == 0, let from = month.from,
              let rate = library.valuator.savingsRate(from: from.adding(days: 1), through: month.through)
        else { return progress }
        let amount = AmountFormat.amount(rate.saved, currency: baseCurrency, precision: .whole, locale: locale)
        return progress + " · saved \(amount: amount)"
    }

    /// " · Fondo pensione not updated": the accounts besides those counted
    /// whose value was from before the month.
    private var notUpdated: String {
        let names = library.valuator.accountStandings(after: month.from, through: month.through)
            .filter { $0.state == .old && $0.last != nil }
            .compactMap { library.account($0.account) }
            .filter { account in !account.recordsTrades && !month.accounts.contains { $0.account == account.id } }
            .map(\.name)
        if names.isEmpty { return "" }
        return " · \(names.count > 2 ? Wording.count(names.count, "account") : Wording.list(names)) not updated"
    }
}

/// One check-in's months on iPhone, opened from *Earlier*: what came in,
/// was spent and saved, and a row per account.
struct MoneyMonthScreen: View {
    let route: MoneyMonthRoute
    /// The check-in still to come, as *Month by month* has it.
    let next: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var importing: MonthRoute?
    @State private var typing: MonthRoute?
    /// The month whose lines open after its CSV is imported.
    @State private var opened: MonthRoute?

    var body: some View {
        ScrollView {
            if let month = library.library.moneyMonths(next: next).first(where: { $0.through == route.through }) {
                MoneyMonthSection(month: month, showsTitle: false, importCSV: { importing = $0 },
                                  typeTotals: { typing = $0 })
                    .padding(layout.gutter)
            }
        }
        .background(Palette.page)
        .personalNavigationTitle(MonthText.title(route.through, locale: locale), hidden: "Month")
        .navigationDestination(item: $opened) { route in
            MonthLinesScreen(route: route)
        }
        .sheet(item: $importing) { route in
            MonthImportSheet(route: route) { opened = route }
        }
        .sheet(item: $typing) { route in
            MonthTypedTotalsSheet(route: route)
        }
    }
}

/// *Came in*, *Spent* and *Saved*, side by side.
struct MonthTotalsStrip: View {
    let cameIn: Decimal
    let spent: Decimal
    let saved: Decimal
    var currency: CurrencyCode?

    var body: some View {
        HStack(alignment: .top, spacing: Metrics.m) {
            figure("Came in", cameIn)
            figure("Spent", spent)
            figure("Saved", saved)
        }
        .padding(Metrics.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private func figure(_ title: String, _ amount: Decimal) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.app(.caption))
                .foregroundStyle(Palette.secondaryInk)
            AmountText(amount, currency: currency, precision: .cents)
                .font(.app(.body).weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// An account's month: its name and where it stands, with *Import CSV…*
/// and *Type Totals…* while it's not done, and opening its lines otherwise.
/// On iPhone it always opens the month, with one word: *Start*, *Fix*,
/// *Check* or *Open*.
struct MonthAccountRow: View {
    let month: AccountMonth
    /// Whether it ends at a value between two check-ins, so it says its day.
    var isPart = false
    let importCSV: () -> Void
    let typeTotals: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale

    var body: some View {
        if month.status == .notDone, layout.isWide {
            // The buttons go under the label when the line is too narrow
            // for both, so neither is cut short.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Metrics.s) {
                    label
                    Spacer(minLength: Metrics.s)
                    buttons
                }
                VStack(alignment: .leading, spacing: Metrics.s) {
                    label
                    HStack(spacing: Metrics.l) {
                        buttons
                    }
                }
            }
            .textButtonStyle()
            .padding(.vertical, Metrics.m)
        } else {
            NavigationLink(value: MonthRoute(account: month.account, through: month.through)) {
                HStack(spacing: Metrics.s) {
                    label
                    Spacer(minLength: Metrics.s)
                    Text(action)
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(isOff ? Palette.warning : Palette.accent)
                    Image(systemName: "chevron.right")
                        .font(.app(.footnote).weight(.semibold))
                        .foregroundStyle(Palette.mutedInk)
                        .accessibilityHidden(true)
                }
                .padding(.vertical, Metrics.m)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    private var isOff: Bool {
        if case .off = month.status { true } else { false }
    }

    /// The row's one word.
    private var action: String {
        if month.status == .notDone { return "Start" }
        return month.status.isDone ? "Open" : isOff ? "Fix" : "Check"
    }

    @ViewBuilder
    private var buttons: some View {
        // The month still to come shows when its totals can be typed.
        let stillToCome = MonthText.isStillToCome(month.through)
        Button("Type Totals…", action: typeTotals)
            .disabled(!library.canEdit || stillToCome)
            .help(stillToCome ? MonthText.typedTotalsWait(month.through, locale: locale) : "")
        Button("Import CSV…", action: importCSV)
            .disabled(!library.canEdit)
    }

    /// "Through 18 Dec · ", for a part of the month.
    private var day: AmountSentence {
        isPart ? AmountSentence("Through \(AmountFormat.shortDate(month.through, locale: locale)) · ") : AmountSentence()
    }

    private var label: some View {
        let account = library.library.accounts[month.account]
        return VStack(alignment: .leading, spacing: 2) {
            Text(account?.name ?? month.account.rawValue)
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .privacySensitiveInFeedback()
            AmountSentenceText(day + MonthText.status(month, currency: account?.currency ?? .eur, locale: locale))
                .font(.app(.subheadline))
                .foregroundStyle(isOff ? Palette.warning : month.status.isDone ? Palette.good : Palette.secondaryInk)
        }
    }
}

/// A trades account's month: its name and where it stands, opening the
/// brokerage month.
struct BrokerageMonthRow: View {
    let month: BrokerageMonth

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        let account = library.library.accounts[month.account]
        let isOff = if case .off = month.status { true } else { false }
        NavigationLink(value: BrokerageRoute(account: month.account, from: month.from, through: month.through)) {
            HStack(spacing: Metrics.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(account?.name ?? month.account.rawValue)
                        .font(.app(.body).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback()
                    AmountSentenceText(BrokerageText.status(month, currency: account?.currency ?? .eur,
                                                            locale: locale))
                        .font(.app(.subheadline))
                        .foregroundStyle(isOff ? Palette.warning
                            : month.status.isDone ? Palette.good : Palette.secondaryInk)
                }
                Spacer(minLength: Metrics.s)
                Text(month.status.isDone ? "Open" : "Check")
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(isOff ? Palette.warning : Palette.accent)
                Image(systemName: "chevron.right")
                    .font(.app(.footnote).weight(.semibold))
                    .foregroundStyle(Palette.mutedInk)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Metrics.m)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
