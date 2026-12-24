import DeviceSync
import Glance
import Model
import Prices
import SwiftUI
import Tracker

/// Only shown when something needs you: stale accounts, accounts with
/// problems in their trades (opening the account), prices that are missing
/// or couldn't be fetched, past prices and exchange rates the history is
/// missing (opening *Fill In Past Prices*), the library's own state (merged
/// sync conflicts, save errors, unreadable files).
///
/// A compact row each: an icon, what and why, and its action at the
/// trailing edge. The first three show; *N More* shows the rest.
///
/// What the plan and the library's files need is said on Plan.
struct AttentionCard: View {
    /// The day the values are for.
    let today: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(CheckInStore.self) private var checkIn
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.locale) private var locale
    @State private var question: SyncQuestion?
    @State private var fillsPastPrices = false
    @State private var showsAll = false

    /// How many items show before *N More*.
    private static let shownAtFirst = 3

    var body: some View {
        let items = self.items
        if !items.isEmpty || sync.lastChoice != nil {
            let shown = showsAll ? items : Array(items.prefix(Self.shownAtFirst))
            VStack(alignment: .leading, spacing: 0) {
                SectionHeader("Needs attention")
                    .padding(.top, Metrics.l)
                    .padding(.bottom, Metrics.xs)
                if sync.lastChoice != nil {
                    SyncChoiceBanner()
                        .padding(.vertical, Metrics.m)
                }
                ForEach(shown) { item in
                    if item.id != shown.first?.id {
                        Divider()
                    }
                    row(for: item)
                }
                if items.count > Self.shownAtFirst {
                    let toggle = showsAll ? "Show Fewer" : "\(items.count - shown.count) More"
                    Divider()
                    Button(toggle) {
                        showsAll.toggle()
                    }
                    .buttonStyle(.plain)
                    .font(.app(.subheadline))
                    .foregroundStyle(Calm.link)
                    .padding(.vertical, Metrics.m)
                }
            }
            .padding(.horizontal, Metrics.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(radius: Calm.cardRadius)
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Needs attention")
            .pastPricesSheet(isPresented: $fillsPastPrices)
            .syncQuestionSheet($question)
        }
    }

    private var items: [AttentionItem] {
        let text = SyncQuestionText(library: library.library, locale: locale)
        // First, since the numbers depend on the answers.
        var items = sync.review.questions.map { AttentionItem($0, text) }
        items += Attention.items(
            library: library.library, valuator: library.valuator, on: today,
            stalenessThreshold: preferences.stalenessThreshold, locale: locale)
        if checkIn.hasDraft, let failures = checkIn.priceList?.failures, !failures.isEmpty {
            items.append(AttentionItem(
                id: "checkin.prices", systemImage: "tag.slash",
                title: failures.count == 1 ? "A price couldn't be fetched" : "\(failures.count) prices couldn't be fetched",
                detail: "Type them in under Instruments", target: .instruments))
        }
        return items
    }

    @ViewBuilder
    private func row(for item: AttentionItem) -> some View {
        let label = AttentionRow(item: item)
        switch item.target {
        case .trades(let id):
            NavigationLink(value: AccountsPage.details(id)) { label }
                .buttonStyle(.plain)
        case .account(let id):
            NavigationLink(value: id) { label }
                .buttonStyle(.plain)
        case .instrument(let id):
            NavigationLink {
                InstrumentEditor(instrumentID: id)
            } label: { label }
            .buttonStyle(.plain)
        case .instruments:
            NavigationLink {
                InstrumentsScreen()
            } label: { label }
            .buttonStyle(.plain)
        case .fillPastPrices:
            Button {
                fillsPastPrices = true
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

/// One item: a warning icon, what and why, and its action.
private struct AttentionRow: View {
    let item: AttentionItem

    var body: some View {
        HStack(spacing: Metrics.m) {
            Image(systemName: item.systemImage)
                .font(.app(.title3))
                .foregroundStyle(Palette.warning)
                .accessibilityHidden(true)
            words
            Spacer(minLength: Metrics.s)
            action
        }
        .padding(.vertical, Metrics.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(item.title)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .privacySensitiveInFeedback()
            Group {
                if let amounts = item.amounts {
                    AmountSentenceText(amounts)
                } else {
                    Text(item.detail)
                        .privacySensitiveInFeedback()
                }
            }
            .font(.app(.footnote))
            .foregroundStyle(Palette.secondaryInk)
            .lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The action, drawn as a small button: the whole row is the button.
    private var action: some View {
        Text(item.action)
            .font(.app(.subheadline))
            .foregroundStyle(Calm.link)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, Metrics.m)
            .padding(.vertical, 6)
            .background(Palette.page, in: Capsule())
    }
}
