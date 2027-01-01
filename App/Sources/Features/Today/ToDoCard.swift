import DeviceSync
import Glance
import Model
import SwiftUI
import Tracker

/// What needs you (UI.md, "What's to do"): a check-in that's due or under
/// way, accounts with an old value or problems in their trades, and prices
/// that are missing or couldn't be fetched. On Today also the library's own
/// state (save errors, unreadable files), what two devices changed and plan
/// warnings.
@MainActor
struct ToDo {
    /// The check-in, while it needs you.
    let checkIn: CheckInStatus?
    /// How many accounts of the one under way have no number yet, of how many.
    let toGo: (left: Int, of: Int)?
    let items: [TodayAttentionItem]
    /// Whether the library's banners and the last answer about two devices show.
    let showsBanners: Bool

    /// The accounts whose value is old, in the order they're listed.
    var accountsToUpdate: [AccountID] {
        items.compactMap { if case .update(let id) = $0.target { id } else { nil } }
    }

    var count: Int { items.count + (checkIn == nil ? 0 : 1) }
    var isEmpty: Bool { count == 0 && !showsBanners }

    /// What's to do with the accounts on `today` that their own rows don't
    /// say: one whose value is old has *Update* on its row.
    init(besideAccountsOn today: CalendarDate, library: LibraryStore, checkIn: CheckInStore,
         preferences: AppPreferences, locale: Locale) {
        self.checkIn = checkIn.status.needsYou ? checkIn.status : nil
        toGo = checkIn.toGo
        items = Self.accounts(on: today, library: library, checkIn: checkIn, preferences: preferences, locale: locale)
            .filter { if case .update = $0.target { false } else { true } }
        showsBanners = false
    }

    /// Everything that's to do on `today`, as Today has it.
    init(on today: CalendarDate, library: LibraryStore, checkIn: CheckInStore, plans: PlanStore, budgets: BudgetStore,
         sync: EncryptedSyncStore, preferences: AppPreferences, locale: Locale) {
        self.checkIn = checkIn.status.needsYou ? checkIn.status : nil
        toGo = checkIn.toGo
        let text = SyncQuestionText(library: library.library, locale: locale)
        // First, since the numbers on Today depend on the answers.
        var items = sync.review.questions.map { TodayAttentionItem($0, text) }
        items += Self.accounts(on: today, library: library, checkIn: checkIn, preferences: preferences, locale: locale)
        if let pay = budgets.payPlan, pay.isWaiting, let month = pay.payMonth {
            let words = PayJobWords(library: library, budgets: budgets, locale: locale)
            items.append(TodayAttentionItem(
                id: "pay.jobs", systemImage: "banknote", title: "\(words.pay(month)) is in", detail: "",
                amounts: "\(amount: words.amount(pay.withoutJob)) to give a job", target: .giveJobs, action: "Start"))
        }
        if let main = library.settings.mainPlan, let error = plans.errors[main] {
            items.append(TodayAttentionItem(
                id: "plan.error", systemImage: "exclamationmark.triangle",
                title: "\(library.mainPlan?.name ?? "Your plan") couldn't run", detail: error, target: .plan))
        }
        if let main = library.settings.mainPlan,
           let bridge = TodayAttention.bridge(plans.results(of: main)?.details.focus.bridges.first) {
            items.append(bridge)
        }
        self.items = items
        showsBanners = LibraryStatusBanners.showsAny(for: library) || sync.lastChoice != nil
    }

    private static func accounts(on today: CalendarDate, library: LibraryStore, checkIn: CheckInStore,
                                 preferences: AppPreferences, locale: Locale) -> [TodayAttentionItem] {
        var items = TodayAttention.items(
            library: library.library, valuator: library.valuator, on: today,
            stalenessThreshold: preferences.stalenessThreshold, locale: locale)
        if checkIn.hasDraft, let failures = checkIn.priceList?.failures, !failures.isEmpty {
            items.append(TodayAttentionItem(
                id: "checkin.prices", systemImage: "tag.slash",
                title: failures.count == 1 ? "A price couldn't be fetched" : "\(failures.count) prices couldn't be fetched",
                detail: "Type them in under Prices", target: .instruments))
        }
        return items
    }
}

/// ``ToDo`` as a card: a row each, with an icon, what and why, and its
/// action at the end. With two or more it says how many. The first three
/// show; *N More* shows the rest. Under them, the accounts brought up to
/// date today, each with *Undo* (``AccountUpdateRow``): with nothing left,
/// the card says so.
struct ToDoCard: View {
    let toDo: ToDo
    /// Whether it lists the accounts updated today.
    var showsDone = true

    @Environment(LibraryStore.self) private var library
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(AppNavigation.self) private var navigation
    @Environment(AccountUpdateStore.self) private var updates
    @Environment(\.locale) private var locale
    @State private var question: SyncQuestion?
    @State private var fillsPastPrices = false
    @State private var showsAll = false

    /// How many show before *N More*.
    private static let shownAtFirst = 3

    var body: some View {
        let room = Self.shownAtFirst - (toDo.checkIn == nil ? 0 : 1)
        let shown = showsAll ? toDo.items : Array(toDo.items.prefix(room))
        let done = !showsDone ? [] : updates.done(on: .today()).filter { !toDo.accountsToUpdate.contains($0.account) }
        CardRows {
            if toDo.count > 1 {
                SectionHeader("\(toDo.count) things to do")
                    .padding(.top, Metrics.l)
                    .padding(.bottom, Metrics.s)
            } else if toDo.isEmpty {
                SectionHeader(done.contains(where: \.isWaiting) ? "Nothing left to do" : "Everything is up to date")
                    .padding(.top, Metrics.l)
                    .padding(.bottom, Metrics.s)
            }
            if toDo.showsBanners {
                VStack(spacing: Metrics.m) {
                    if LibraryStatusBanners.showsAny(for: library) { LibraryStatusBanners() }
                    if sync.lastChoice != nil { SyncChoiceBanner() }
                }
                .padding(.vertical, Metrics.m)
            }
            if let status = toDo.checkIn { checkIn(status) }
            ForEach(shown) { item in
                row(for: item)
            }
            if toDo.items.count > room {
                Button(showsAll ? "Show Fewer" : "\(toDo.items.count - room) More") { showsAll.toggle() }
                    .buttonStyle(.plain)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.accent)
                    .padding(.vertical, Metrics.m)
            }
            ForEach(done) { AccountUpdateRow(done: $0) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Things to do")
        .pastPricesSheet(isPresented: $fillsPastPrices)
        .syncQuestionSheet($question)
    }

    private func checkIn(_ status: CheckInStatus) -> some View {
        let words = status.toDoWords(toGo: toDo.toGo, locale: locale)
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: "✅", tint: CategoryTint(.blue))
            ToDoWords(title: words.title, detail: Text(verbatim: words.detail))
            Spacer(minLength: Metrics.s)
            Button(status.isOpen ? "Continue" : "Start") { navigation.startCheckIn() }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .accessibilityHint("Opens the check-in")
        }
        .padding(.vertical, Metrics.m)
    }

    @ViewBuilder
    private func row(for item: TodayAttentionItem) -> some View {
        let label = ToDoRow(item: item)
        switch item.target {
        case .account(let id), .trades(let id):
            Button {
                navigation.showAccount(id)
            } label: { label }
            .buttonStyle(.plain)
        case .update(let id):
            Button {
                navigation.update(queue(from: id))
            } label: { label }
            .buttonStyle(.plain)
        case .instrument(let id):
            NavigationLink {
                InstrumentEditor(instrumentID: id)
            } label: { label }
            .buttonStyle(.plain)
        case .instruments:
            Button {
                navigation.showPrices()
            } label: { label }
            .buttonStyle(.plain)
        case .plan:
            Button {
                navigation.showPlan()
            } label: { label }
            .buttonStyle(.plain)
        case .fillPastPrices:
            Button {
                fillsPastPrices = true
            } label: { label }
            .buttonStyle(.plain)
        case .giveJobs:
            Button {
                navigation.showBudget(sheet: .giveJobs)
            } label: { label }
            .buttonStyle(.plain)
        case .sync(let question):
            Button {
                self.question = question
            } label: { label }
            .buttonStyle(.plain)
        }
    }
}

extension ToDoCard {
    /// The accounts to bring up to date from `account` on, then those above it.
    private func queue(from account: AccountID) -> [AccountID] {
        let all = toDo.accountsToUpdate
        guard let index = all.firstIndex(of: account) else { return [account] }
        return Array(all[index...] + all[..<index])
    }
}

/// What it is and why, on two lines or more.
private struct ToDoWords<Detail: View>: View {
    let title: String
    let detail: Detail

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title)
                .font(.app(.body))
                .foregroundStyle(Palette.ink)
                .privacySensitiveInFeedback()
            detail
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback()
        }
        .fixedSize(horizontal: false, vertical: true)
        .multilineTextAlignment(.leading)
    }
}

/// One item: a warning icon, what and why, and its action, drawn as a
/// small button: the whole row is the button.
private struct ToDoRow: View {
    let item: TodayAttentionItem

    var body: some View {
        HStack(spacing: Metrics.m) {
            Image(systemName: item.systemImage)
                .font(.app(.body))
                .foregroundStyle(Palette.warning)
                .frame(width: EmojiDisc.size, height: EmojiDisc.size)
                .background(CategoryTint(.orange).surface, in: Circle())
                .accessibilityHidden(true)
            ToDoWords(title: item.title, detail: detail)
            Spacer(minLength: Metrics.s)
            Text(verbatim: item.action)
                .font(.app(.subheadline).weight(.medium))
                .foregroundStyle(Palette.accent)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, Metrics.m)
                .padding(.vertical, 6)
                .background(Palette.page, in: Capsule())
        }
        .padding(.vertical, Metrics.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var detail: some View {
        if let amounts = item.amounts {
            AmountSentenceText(amounts)
        } else {
            Text(verbatim: item.detail)
        }
    }
}
