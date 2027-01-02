import Glance
import Model
import SwiftUI
import Tracker

/// What needs you (UI.md, "What's to do"): accounts with problems in their
/// trades, and prices that are missing or couldn't be fetched. On Today also
/// the library's own state (save errors, what sync needs) and plan warnings.
@MainActor
struct ToDo {
    let items: [TodayAttentionItem]
    /// Whether the library's banners show.
    let showsBanners: Bool

    var count: Int { items.count }
    var isEmpty: Bool { count == 0 && !showsBanners }

    /// What's to do with the accounts on `today`.
    init(besideAccountsOn today: CalendarDate, library: LibraryStore, locale: Locale) {
        items = TodayAttention.items(library: library.library, valuator: library.valuator, on: today, locale: locale)
        showsBanners = false
    }

    /// Everything that's to do on `today`, as Today has it.
    init(on today: CalendarDate, library: LibraryStore, plans: PlanStore, budgets: BudgetStore, locale: Locale) {
        var items = TodayAttention.items(library: library.library, valuator: library.valuator, on: today, locale: locale)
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
        showsBanners = LibraryStatusBanners.showsAny(for: library)
    }
}

/// ``ToDo`` as a card: a row each, with an icon, what and why, and its
/// action at the end. With two or more it says how many. The first three
/// show; *N More* shows the rest.
struct ToDoCard: View {
    let toDo: ToDo

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    @State private var fillsPastPrices = false
    @State private var showsAll = false

    /// How many show before *N More*.
    private static let shownAtFirst = 3

    var body: some View {
        let shown = showsAll ? toDo.items : Array(toDo.items.prefix(Self.shownAtFirst))
        CardRows {
            if toDo.count > 1 {
                SectionHeader("\(toDo.count) things to do")
                    .padding(.top, Metrics.l)
                    .padding(.bottom, Metrics.s)
            }
            if toDo.showsBanners {
                LibraryStatusBanners()
                    .padding(.vertical, Metrics.m)
            }
            ForEach(shown) { item in
                row(for: item)
            }
            if toDo.items.count > Self.shownAtFirst {
                Button(showsAll ? "Show Fewer" : "\(toDo.items.count - Self.shownAtFirst) More") { showsAll.toggle() }
                    .buttonStyle(.plain)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.accent)
                    .padding(.vertical, Metrics.m)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Things to do")
        .pastPricesSheet(isPresented: $fillsPastPrices)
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
        }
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
