import Model
import SwiftUI
import Tracker

/// Accounts in the new design (UI.md, "The Accounts screen"): what you have
/// as blocks and the accounts on and off budget, or how it grew.
struct AccountsHomeScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale

    var body: some View {
        @Bindable var navigation = navigation
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if library.hasNoAccounts {
                    empty
                } else {
                    let today = CalendarDate.today()
                    let have = library.valuator.whatYouHave(on: today)
                    header(have, today: today)
                    Picker("Show", selection: $navigation.accountsPart) {
                        Text("Now").tag(AccountsPart.now)
                        Text("Over time").tag(AccountsPart.overTime)
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    switch navigation.accountsPart {
                    case .now: AccountsNowView(have: have, today: today)
                    case .overTime: HaveOverTimeView(have: have, today: today)
                    }
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Accounts")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }

    private func header(_ have: WhatYouHave, today: CalendarDate) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("What you have")
                .font(.app(.callout).weight(.semibold))
                .foregroundStyle(Calm.link)
            AmountText(have.total, tabular: false, animatesChanges: true)
                .font(.app(.largeTitle).bold())
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let change = change(have, today: today) {
                AmountSentenceText(change)
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func change(_ have: WhatYouHave, today: CalendarDate) -> AmountSentence? {
        let words = AccountsHomeWords(currency: library.baseCurrency, locale: locale), valuator = library.valuator
        switch navigation.accountsPart {
        case .now:
            guard let month = valuator.monthBefore(asOf: today) else { return nil }
            return words.change(have.total - valuator.whatYouHave(on: month.lastDay).total, since: month, today: today)
        case .overTime:
            let yearAgo = today.adding(years: -1)
            guard let first = valuator.firstValuationDate(in: .netWorth), first <= yearAgo else { return nil }
            return words.changeInAYear(have.total - valuator.whatYouHave(on: yearAgo).total)
        }
    }

    private var empty: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text("No accounts yet")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
            Text("Add one, or bring in a file from your bank.")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Metrics.s) {
                Button("New Account…") { navigation.newAccount() }
                    .buttonStyle(.calm(.main))
                Button("Bring In Files…") { navigation.startImport() }
                    .buttonStyle(.calm(.quiet))
            }
            .disabled(!library.canEdit)
        }
        .calmCard()
    }
}

/// What you have now: a block for each part, then the accounts on budget
/// and off budget.
private struct AccountsNowView: View {
    let have: WhatYouHave
    let today: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    @State private var showsClosed = false

    var body: some View {
        let words = AccountsHomeWords(currency: library.baseCurrency, locale: locale)
        let list = AccountList(library: library.library, valuator: library.valuator, today: today,
                               stalenessThreshold: preferences.stalenessThreshold, includesSparklines: false)
        let items = list.sections.flatMap(\.items)
        VStack(alignment: .leading, spacing: Metrics.s) {
            BlockMap(blocks: blocks, height: 300, open: open(_:))
            ForEach(notes(words), id: \.self) { note in
                AmountSentenceText(note)
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        ForEach([true, false], id: \.self) { isOn in
            let side = items.filter { $0.account.isOnBudget == isOn }
            if !side.isEmpty { section(side, isOn: isOn) }
        }
        if !list.closed.isEmpty { closed(list.closed) }
        more
    }

    // MARK: Blocks

    private var blocks: [Block] {
        HavePart.allCases.compactMap { part in
            guard let amount = have.parts[part], amount > 0 else { return nil }
            return Block(id: part.rawValue, name: AccountsHomeWords.name(part, homeHasMortgage: have.homeHasMortgage),
                         emoji: AccountsHomeWords.emoji(part), tint: BlockTint(AccountsHomeWords.color(part)),
                         area: amount.doubleValue, value: .amount(amount))
        }
    }

    /// A part with one account opens it, and others a list of theirs.
    private func open(_ block: Block) {
        guard let part = HavePart(rawValue: block.id) else { return }
        let accounts = library.library.accounts(in: part, on: today)
        if accounts.count == 1, let only = accounts.first {
            navigation.accountsPath.append(only.id)
        } else {
            navigation.accountsPath.append(AccountsPage.part(part))
        }
    }

    private func notes(_ words: AccountsHomeWords) -> [AmountSentence] {
        let plan = library.sortedPlans.isEmpty ? nil : library.valuator.total(on: today, in: .planAssets).total
        return [plan.flatMap { words.paysForLife($0, of: have.total) }, words.owed(have.owed)].compactMap { $0 }
    }

    // MARK: Accounts

    private func section(_ items: [AccountListItem], isOn: Bool) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 2) {
                LineOrStack(Text(verbatim: AccountsHomeWords.budgetTitle(isOn: isOn))
                    .font(.app(.title2).bold())
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader), AmountText(items.reduce(0) { $0 + $1.value })
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink), spread: true)
                Text(verbatim: AccountsHomeWords.budgetNote(isOn: isOn))
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            AccountRows(items: items, today: today)
        }
    }

    private func closed(_ items: [AccountListItem]) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Button {
                showsClosed.toggle()
            } label: {
                HStack {
                    Text(verbatim: Wording.count(items.count, "closed account"))
                    Image(systemName: showsClosed ? "chevron.up" : "chevron.down")
                        .font(.app(.footnote).weight(.semibold))
                        .accessibilityHidden(true)
                }
                .font(.app(.callout).weight(.semibold))
                .foregroundStyle(Calm.link)
                .frame(minHeight: Calm.touchTarget)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(showsClosed ? "Shown" : "Hidden")
            if showsClosed { AccountRows(items: items, today: today) }
        }
    }

    /// What has no screen of the new design yet.
    private var more: some View {
        VStack(spacing: Metrics.xs) {
            CalmRow("How it’s spread", emoji: "🧭", detail: "By asset, currency, bank and country") {
                navigation.accountsPath.append(TodayPage.accounts)
            }
            CalmRow("Prices", emoji: "🏷️", detail: "Funds, shares and coins you hold") {
                navigation.accountsPath.append(AccountsPage.prices)
            }
            CalmRow("Money in and out", emoji: "🗓️", detail: "Each account’s months") {
                navigation.accountsPath.append(TodayPage.months)
            }
        }
        .calmCard()
    }
}

/// The accounts of one part of what you have, over Accounts.
struct AccountsPartScreen: View {
    let part: HavePart

    @Environment(LibraryStore.self) private var library
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.pageLayout) private var layout

    var body: some View {
        let today = CalendarDate.today()
        let have = library.valuator.whatYouHave(on: today)
        let tint = BlockTint(AccountsHomeWords.color(part))
        let items = library.library.accounts(in: part, on: today).sortedForDisplay().map {
            AccountListItem(account: $0, valuator: library.valuator, date: today,
                            stalenessThreshold: preferences.stalenessThreshold, includesSparkline: false)
        }
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                VStack(alignment: .leading, spacing: Metrics.xs) {
                    Text(verbatim: AccountsHomeWords.emoji(part))
                        .font(.app(.largeTitle))
                        .accessibilityHidden(true)
                    Text(verbatim: AccountsHomeWords.name(part, homeHasMortgage: have.homeHasMortgage))
                        .font(.app(.title3).weight(.semibold))
                    AmountText(have.parts[part] ?? 0, tabular: false)
                        .font(.app(.largeTitle).bold())
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .foregroundStyle(tint.ink)
                .padding(Metrics.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(tint.surface, in: RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous))
                .accessibilityElement(children: .combine)
                AccountRows(items: items, today: today)
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle(AccountsHomeWords.name(part))
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }
}

/// A card of accounts, each opening its page: its value, and by how much it
/// changed since the month before.
private struct AccountRows: View {
    let items: [AccountListItem]
    let today: CalendarDate

    @Environment(LibraryStore.self) private var library

    var body: some View {
        let month = library.valuator.monthBefore(asOf: today)
        VStack(spacing: Metrics.xs) {
            ForEach(items) { item in
                NavigationLink(value: item.account.id) {
                    row(item, change: month.flatMap { change(item, since: $0.lastDay) })
                }
                .buttonStyle(.plain)
            }
        }
        .calmCard()
    }

    /// `nil` for an account that wasn't there yet, a closed one, and one
    /// that didn't change.
    private func change(_ item: AccountListItem, since date: CalendarDate) -> Decimal? {
        guard item.date == today, item.account.isOpen(on: date),
              let first = library.valuator.firstRecordDate(of: item.account.id), first <= date else { return nil }
        let change = item.value - (library.valuator.value(of: item.account.id, on: date)?.knownValue ?? 0)
        return abs(change) < 0.5 ? nil : change
    }

    private func row(_ item: AccountListItem, change: Decimal?) -> some View {
        let account = item.account
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: AccountsHomeWords.emoji(account.kind),
                      tint: BlockTint(AccountsHomeWords.color(account.kind)))
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
                    Text(verbatim: account.name)
                        .font(.app(.body).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback()
                    if item.stale != nil { AccountStaleClock() }
                }
                if let detail = detail(account) {
                    Text(verbatim: detail)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            VStack(alignment: .trailing, spacing: 2) {
                AmountText(item.value)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                if let change {
                    AmountText(change, signed: true)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .lineLimit(1)
            .layoutPriority(1)
        }
        .frame(minHeight: Calm.touchTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func detail(_ account: Account) -> String? {
        account.includedInNetWorth ? account.institution : "Not in what you have"
    }
}

extension Library {
    /// The accounts open on `date` that `part` counts, in net worth.
    func accounts(in part: HavePart, on date: CalendarDate) -> [Account] {
        accounts.values.filter {
            $0.includedInNetWorth && $0.isOpen(on: date) && HavePart(kind: $0.kind) == part
        }
    }
}

#Preview("Accounts") {
    NavigationStack { AccountsHomeScreen().appDestinations() }.previewEnvironment()
}

#Preview("Accounts, none yet") {
    NavigationStack { AccountsHomeScreen() }.previewEnvironment(PreviewLibrary.empty)
}
