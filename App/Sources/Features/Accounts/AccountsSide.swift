import Model
import SwiftUI
import Tracker

/// Beside the accounts on a wide page, else under them (UI.md, "Accounts"):
/// what's to do that no account's row says, what you hold over all of them,
/// the latest transactions, and *Add files* and *Month by month*.
struct AccountsSide: View {
    @Environment(LibraryStore.self) private var library
    @Environment(CheckInStore.self) private var checkIn
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.locale) private var locale

    var body: some View {
        let today = CalendarDate.today()
        let toDo = ToDo(besideAccountsOn: today, library: library, checkIn: checkIn, preferences: preferences,
                        locale: locale)
        if !toDo.isEmpty { ToDoCard(toDo: toDo, showsDone: false) }
        HeldItemsCard(items: library.valuator.heldItems(on: today))
        LatestTransactionsCard()
        AccountsLinks()
    }
}

// MARK: - What you hold

/// *What you hold*: each instrument, all of your cash and each account that
/// isn't split into parts, over every account, the largest first, as one
/// strip and a row each. One that several accounts hold opens into them.
/// Under them the way to *Prices*, and on top the way to the same by kind of
/// asset (``AllocationScreen``).
private struct HeldItemsCard: View {
    let items: [HeldItem]

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var opened: HeldItem.ID?
    @State private var showsAll = false

    /// How many show before *N More*.
    private static let shownAtFirst = 5

    var body: some View {
        if !items.isEmpty {
            let shown = showsAll ? items : Array(items.prefix(Self.shownAtFirst))
            let colors = self.colors
            Card {
                strip(colors)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(shown) { item in
                        if item.id != shown.first?.id { Divider() }
                        row(item, color: colors[item.id] ?? Palette.mutedInk)
                    }
                    if items.count > Self.shownAtFirst {
                        Divider()
                        Button(showsAll ? "Show Fewer" : "\(items.count - Self.shownAtFirst) More") { showsAll.toggle() }
                            .buttonStyle(.plain)
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.accent)
                            .padding(.vertical, Metrics.m)
                    }
                    if items.contains(where: { if case .instrument = $0.kind { true } else { false } }) {
                        Divider()
                        prices
                    }
                }
            } header: {
                SectionHeader("What you hold") { CardLink("By Kind of Asset", to: .allocation) }
            }
        }
    }

    /// Each one's share, side by side. Something owed has none.
    private func strip(_ colors: [HeldItem.ID: Color]) -> some View {
        let parts = items.filter { $0.share > 0 }
        return GeometryReader { proxy in
            let room = proxy.size.width - CGFloat(max(parts.count - 1, 0)) * 2
            let total = max(parts.reduce(0) { $0 + $1.share }, .ulpOfOne)
            HStack(spacing: 2) {
                ForEach(parts) { item in
                    Rectangle()
                        .fill(colors[item.id] ?? Palette.mutedInk)
                        .frame(width: max(1, room * CGFloat(item.share / total)))
                }
            }
        }
        .frame(height: 12)
        .clipShape(Capsule())
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }

    /// "Prices   from 30 Nov".
    private var prices: some View {
        NavigationLink(value: AccountsPage.prices) {
            HStack(spacing: Metrics.s) {
                Text("Prices")
                    .foregroundStyle(Palette.ink)
                Spacer(minLength: Metrics.s)
                if let day = AccountsWords.latestPrice(library.valuator, on: .today()) {
                    Text(verbatim: "from \(AmountFormat.shortDate(day, relativeTo: .today(), locale: locale))")
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
                RowChevron()
            }
            .font(.app(.subheadline))
            .frame(minHeight: Metrics.touchTarget)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func row(_ item: HeldItem, color: Color) -> some View {
        if item.parts.count == 1, let part = item.parts.first {
            link(item, part) { label(item, color: color, chevron: "chevron.right") }
        } else {
            let isOpen = opened == item.id
            Button {
                withAnimation { opened = isOpen ? nil : item.id }
            } label: {
                label(item, color: color, chevron: isOpen ? "chevron.up" : "chevron.down")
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

    private func label(_ item: HeldItem, color: Color, chevron: String) -> some View {
        let words = AccountsWords(currency: library.baseCurrency, locale: locale)
        let (title, detail) = words.held(item, in: library.library)
        return HStack(spacing: Metrics.s) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(color)
                .frame(width: 10, height: 10)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.app(.subheadline).weight(.medium))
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
        .padding(.vertical, Metrics.s)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// Each one's color: its group's (the one that holds the most of it), a
    /// step lighter for each one of the same group before it.
    private var colors: [HeldItem.ID: Color] {
        let steps = [1, 0.6, 0.4, 0.28]
        var seen: [AccountGroup: Int] = [:]
        var colors: [HeldItem.ID: Color] = [:]
        for item in items {
            let group = self.group(item)
            let step = seen[group, default: 0]
            seen[group] = step + 1
            colors[item.id] = group.color.opacity(steps[min(step, steps.count - 1)])
        }
        return colors
    }

    /// The group that holds the most of it.
    private func group(_ item: HeldItem) -> AccountGroup {
        if item.kind == .cash { return .cash }
        return item.parts.first.flatMap { library.account($0.account)?.group } ?? .other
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
                        CardLink("Search All", to: .transactions(nil))
                    }
                }
            }
        }
        .task(id: library.revision) { lines = library.valuator.lines(latest: 3, in: library.library) }
    }
}

// MARK: - Files and months

/// The way to *Add files* and *Month by month*, which says how far it goes.
private struct AccountsLinks: View {
    @Environment(LibraryStore.self) private var library
    @Environment(CheckInStore.self) private var checkIn
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        CardRows {
            Button { navigation.startImport() } label: {
                EmojiRow("Add files", emoji: "📄", tint: CategoryTint(.yellow), detail: "From your bank or broker")
            }
            .buttonStyle(.plain)
            .disabled(!library.canEdit)
            NavigationLink(value: AccountsPage.statements) {
                EmojiRow("Month by month", emoji: "🗓️", tint: CategoryTint(.blue), detail: monthDetail)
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

    /// Under a closed account: "Closed 15 Nov 2025 · went to Checking", "Closed 1 Mar 2022 · paid off".
    func closed(_ account: Account, in library: Library) -> String? {
        guard let day = account.closed else { return account.institution }
        let successor = account.successor.flatMap { library.accounts[$0]?.name }
        let afterwards = successor.map { "went to \($0)" } ?? (account.kind.isLiability ? "paid off" : nil)
        return ["Closed \(AmountFormat.mediumDate(day, locale: locale))", afterwards].compactMap { $0 }
            .joined(separator: " · ")
    }

    /// What it is, and what it's made of or who holds it: "VTI" and
    /// "Stocks, in 2 accounts", "Cash" and "Checking and Savings".
    func held(_ item: HeldItem, in library: Library) -> (title: String, detail: String) {
        let names = item.parts.map { library.accounts[$0.account]?.name ?? $0.account.rawValue }
        switch item.kind {
        case .instrument(let id):
            let instrument = library.instruments[id]
            let what = Self.mix(instrument?.assetClasses, locale: locale)
            let place = names.count == 1 ? "in \(names[0])" : "in \(names.count) accounts"
            return (instrument.map { $0.ticker ?? $0.name } ?? id.rawValue,
                    [what, place].compactMap { $0 }.joined(separator: ", "))
        case .cash:
            return ("Cash", names.count > 3 ? "in \(names.count) accounts" : Wording.list(names))
        case .account(let id):
            let account = library.accounts[id]
            return (names.first ?? id.rawValue, Self.mix(account?.effectiveAssetClasses, locale: locale) ?? account?.kind.displayName ?? "")
        }
    }

    /// "Stocks", or "60% stocks, 40% bonds".
    static func mix(_ mix: AssetMix?, locale: Locale) -> String? {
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
            VStack(spacing: Metrics.m) { AccountsSide() }
                .padding()
        }
        .background(Palette.page)
        .appDestinations()
    }
    .previewEnvironment(PreviewLibrary.us)
}
