import Model
import SwiftUI
import Tracker

/// Beside the accounts on a wide page, else under them (UI.md, "Accounts"):
/// what's to do, or that everything is up to date; what you hold over all
/// of them; the latest transactions; and *Add files*, *Month by month* and
/// *Prices*.
struct AccountsSide: View {
    /// Whether it's a column of its own, where what's to do comes first; under the
    /// accounts it's the heading of the last card.
    let isColumn: Bool

    @Environment(LibraryStore.self) private var library
    @Environment(CheckInStore.self) private var checkIn
    @Environment(AccountUpdateStore.self) private var updates
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.locale) private var locale

    var body: some View {
        let today = CalendarDate.today()
        let toDo = ToDo(accountsOn: today, library: library, checkIn: checkIn, preferences: preferences, locale: locale)
        if !toDo.isEmpty || !updates.done(on: today).isEmpty {
            ToDoCard(toDo: toDo)
        } else if isColumn, checkIn.status.lastCheckIn != nil {
            UpToDateCard(status: checkIn.status)
        }
        HeldItemsCard(items: library.valuator.heldItems(on: today))
        LatestTransactionsCard()
        AccountsLinks(showsCheckIn: !isColumn && toDo.checkIn == nil && checkIn.status.lastCheckIn != nil)
    }
}

/// "Everything is up to date", and the day of the next check-in.
private struct UpToDateCard: View {
    let status: CheckInStatus

    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: Metrics.m) {
            Image(systemName: "checkmark")
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Palette.good)
                .frame(width: EmojiDisc.size, height: EmojiDisc.size)
                .background(CategoryTint(.green).surface, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Everything is up to date")
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: "Next check-in \(AmountFormat.shortDate(status.nextCheckIn, locale: locale)).")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .onCard()
    }
}

// MARK: - What you hold

/// *What you hold*: each instrument, all of your cash and each account that
/// isn't split into parts, over every account, the largest first, with its
/// share as a bar. One that several accounts hold opens into them.
private struct HeldItemsCard: View {
    let items: [HeldItem]

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    @State private var opened: HeldItem.ID?
    @State private var showsAll = false

    /// How many show before *N More*.
    private static let shownAtFirst = 5

    var body: some View {
        if !items.isEmpty {
            let shown = showsAll ? items : Array(items.prefix(Self.shownAtFirst))
            Card {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(shown) { item in
                        if item.id != shown.first?.id { Divider() }
                        row(item)
                    }
                    if items.count > Self.shownAtFirst {
                        Divider()
                        Button(showsAll ? "Show Fewer" : "\(items.count - Self.shownAtFirst) More") { showsAll.toggle() }
                            .buttonStyle(.plain)
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.accent)
                            .padding(.top, Metrics.m)
                    }
                }
            } header: {
                SectionHeader("What you hold") {
                    if let plan = library.mainPlan?.id {
                        Button("Mix") { navigation.showPlan(plan, at: PlanRoute(sheet: .change(.mix))) }
                            .buttonStyle(.plain)
                            .foregroundStyle(Palette.accent)
                            .accessibilityLabel("Stocks and cash")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func row(_ item: HeldItem) -> some View {
        if item.parts.count == 1, let part = item.parts.first {
            link(item, part) { label(item, chevron: "chevron.right") }
        } else {
            let isOpen = opened == item.id
            Button {
                withAnimation { opened = isOpen ? nil : item.id }
            } label: {
                label(item, chevron: isOpen ? "chevron.up" : "chevron.down")
            }
            .buttonStyle(.plain)
            .accessibilityHint(isOpen ? "Hides its accounts" : "Shows its accounts")
            if isOpen {
                ForEach(item.parts) { part in
                    link(item, part) {
                        HStack(spacing: Metrics.s) {
                            Text(verbatim: library.account(part.account)?.name ?? part.account.rawValue)
                                .privacySensitiveInFeedback()
                            Spacer(minLength: Metrics.s)
                            AmountText(part.value)
                            RowChevron()
                        }
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.ink)
                        .padding(.leading, Metrics.m)
                        .frame(minHeight: 36)
                        .contentShape(Rectangle())
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.bottom, Metrics.xs)
            }
        }
    }

    /// What `part` of `item` is, in its account.
    @ViewBuilder
    private func link(_ item: HeldItem, _ part: HeldItem.Part, @ViewBuilder label: () -> some View) -> some View {
        Group {
            if case .instrument(let instrument) = item.kind {
                NavigationLink(value: AccountsPage.holding(part.account, instrument), label: label)
            } else {
                NavigationLink(value: part.account, label: label)
            }
        }
        .buttonStyle(.plain)
    }

    private func label(_ item: HeldItem, chevron: String) -> some View {
        let words = AccountsWords(currency: library.baseCurrency, locale: locale)
        let (title, detail) = words.held(item, in: library.library)
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: Metrics.s) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback(item.kind != .cash)
                    Text(verbatim: detail)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
                .fixedSize(horizontal: false, vertical: true)
                .multilineTextAlignment(.leading)
                Spacer(minLength: Metrics.s)
                VStack(alignment: .trailing, spacing: 2) {
                    AmountText(item.value)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.ink)
                    Text(verbatim: AmountFormat.percent(item.share, digits: 0, locale: locale))
                        .font(.app(.caption))
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
                .lineLimit(1)
                .fixedSize()
                Image(systemName: chevron)
                    .font(.app(.footnote).weight(.semibold))
                    .foregroundStyle(Palette.mutedInk)
                    .accessibilityHidden(true)
            }
            BudgetRowBar(bar: (within: item.share, over: 0), color: color(item))
        }
        .padding(.vertical, Metrics.s)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// The color of the group that holds the most of it.
    private func color(_ item: HeldItem) -> Color {
        if item.kind == .cash { return AccountGroup.cash.color }
        return (item.parts.first.flatMap { library.account($0.account)?.group } ?? .other).color
    }
}

// MARK: - The latest transactions

/// *Latest transactions*: the last three over every account, each opening
/// itself, and *Search All*.
private struct LatestTransactionsCard: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var lines: [BudgetLine] = []

    var body: some View {
        let words = TransactionWords(settings: library.settings, accounts: library.library.accounts, locale: locale)
        Group {
            if !lines.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(lines) { line in
                            if line.id != lines.first?.id { Divider() }
                            NavigationLink(value: line.id) {
                                AccountLineRow(line: line, words: words,
                                               currency: library.account(line.line.account)?.currency
                                                   ?? library.baseCurrency,
                                               namesAccount: true)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    SectionHeader("Latest transactions") {
                        NavigationLink("Search all", value: AccountsPage.transactions(nil))
                            .buttonStyle(.plain)
                            .foregroundStyle(Palette.accent)
                    }
                }
            }
        }
        .task(id: library.revision) { lines = library.valuator.lines(latest: 3, in: library.library) }
    }
}

// MARK: - Files, months, prices

/// The way to *Add files*, *Month by month* and *Prices*, each with how far
/// it goes, and on iPhone the next check-in.
private struct AccountsLinks: View {
    let showsCheckIn: Bool

    @Environment(LibraryStore.self) private var library
    @Environment(CheckInStore.self) private var checkIn
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        CardRows {
            if showsCheckIn {
                Button { navigation.startCheckIn() } label: {
                    EmojiRow(checkIn.status.toDoWords(locale: locale).title, emoji: "✅", tint: CategoryTint(.blue),
                             detail: AmountSentence("On \(AmountFormat.shortDate(checkIn.status.nextCheckIn, locale: locale)), nothing to do until then"))
                }
                .buttonStyle(.plain)
            }
            Button { navigation.startImport() } label: {
                EmojiRow("Add files", emoji: "📄", tint: CategoryTint(.yellow),
                         detail: "From your bank or broker, for any month")
            }
            .buttonStyle(.plain)
            .disabled(!library.canEdit)
            NavigationLink(value: AccountsPage.statements) {
                EmojiRow("Month by month", emoji: "🗂️", tint: CategoryTint(.teal), detail: monthDetail)
            }
            .buttonStyle(.plain)
            NavigationLink(value: AccountsPage.prices) {
                EmojiRow("Prices", emoji: "🏷️", tint: CategoryTint(.violet),
                         detail: AccountsWords.latestPrice(library.valuator, on: .today()).map {
                             AmountSentence("From \(AmountFormat.shortDate($0, locale: locale))")
                         })
            }
            .buttonStyle(.plain)
        }
    }
}

private extension AccountsLinks {
    /// "December: 1 of 5 up to date".
    var monthDetail: AmountSentence? {
        let status = checkIn.status
        let month = MonthSoFar(library: library, nextCheckIn: status.openDate ?? status.nextCheckIn, today: .today())
        guard !month.standings.isEmpty else { return nil }
        return AmountSentence("\(AmountFormat.monthName(month.nextCheckIn, locale: locale)): \(month.progress)")
    }
}

// MARK: - Words

/// What net worth has that the plan leaves out.
struct InPlan: Equatable {
    /// What the plan counts, in the base currency.
    var value: Decimal
    /// The names of the accounts it leaves out, those with the most first.
    var leftOut: [String]

    /// Whether the plan counts all of it.
    var isAll: Bool { leftOut.isEmpty }

    init(library: Library, valuator: Valuator, on date: CalendarDate) {
        value = valuator.total(on: date, in: .planAssets).total
        leftOut = valuator.netWorth(on: date).accounts
            .filter { $0.knownValue != 0 && library.accounts[$0.account]?.includedInPlan == false }
            .sorted { (abs($1.knownValue), $0.account) < (abs($0.knownValue), $1.account) }
            .compactMap { library.accounts[$0.account]?.name }
    }
}

/// The words of the accounts' page.
struct AccountsWords {
    var currency: CurrencyCode
    var locale: Locale = .current

    /// "All of it counts toward your last Monday.", or "Your plan counts
    /// 141.455 €. Casa and Mutuo stay out of it."
    func inPlan(_ inPlan: InPlan) -> AmountSentence {
        guard !inPlan.isAll else { return "All of it counts toward your last Monday." }
        let amount = AmountFormat.amount(inPlan.value, currency: currency, locale: locale)
        let names = inPlan.leftOut
        let who = names.count > 3 ? "\(names.count) accounts" : Wording.list(names)
        return "Your plan counts \(amount: amount). \(who) \(names.count == 1 ? "stays" : "stay") out of it."
    }

    /// What it is, and what it's made of or who holds it: "VTI" and
    /// "Stocks, in 2 accounts", "Cash" and "Checking and Savings".
    func held(_ item: HeldItem, in library: Library) -> (title: String, detail: String) {
        let names = item.parts.map { library.accounts[$0.account]?.name ?? $0.account.rawValue }
        switch item.kind {
        case .instrument(let id):
            let instrument = library.instruments[id]
            let what = mix(instrument?.assetClasses)
            let place = names.count == 1 ? "in \(names[0])" : "in \(names.count) accounts"
            return (instrument.map { $0.ticker ?? $0.name } ?? id.rawValue,
                    [what, place].compactMap { $0 }.joined(separator: ", "))
        case .cash:
            return ("Cash", names.count > 3 ? "in \(names.count) accounts" : Wording.list(names))
        case .account(let id):
            let account = library.accounts[id]
            return (names.first ?? id.rawValue, mix(account?.effectiveAssetClasses) ?? account?.kind.displayName ?? "")
        }
    }

    /// "Stocks", or "60% stocks, 40% bonds".
    private func mix(_ mix: AssetMix?) -> String? {
        guard let mix, mix.total > 0 else { return nil }
        let parts = mix.shares.filter { $0.value > 0 }.sorted { ($0.value, $1.key.rawValue) > ($1.value, $0.key.rawValue) }
        if parts.count == 1 { return parts.first.map { MixWords.name($0.key) } }
        return parts.map {
            "\(AmountFormat.percent(($0.value / mix.total).doubleValue, digits: 0, locale: locale)) \(MixWords.name($0.key).lowercased())"
        }.joined(separator: ", ")
    }

    /// The latest day something held has a price from.
    static func latestPrice(_ valuator: Valuator, on date: CalendarDate) -> CalendarDate? {
        valuator.netWorth(on: date).accounts.flatMap(\.components).compactMap(\.price?.date).max()
    }
}

#Preview("Beside the accounts") {
    NavigationStack {
        ScrollView {
            VStack(spacing: Metrics.m) { AccountsSide(isColumn: true) }
                .padding()
        }
        .background(Palette.page)
        .appDestinations()
    }
    .previewEnvironment(PreviewLibrary.us)
}
