import DeviceSync
import Foundation
import Glance
import Model
import Planner
import Tracker

/// One thing that needs you, on Accounts (UI.md, "Needs attention"): what it
/// is ("Fondo pensione"), a short line on why ("Last value in May"), and
/// the action its row offers ("Update").
struct AttentionItem: Hashable, Sendable, Identifiable {
    /// Where tapping the item goes.
    enum Target: Hashable, Sendable {
        case account(AccountID)
        /// The account with its trades, and what's wrong with them.
        case trades(AccountID)
        case instrument(InstrumentID)
        /// Instruments, where prices and exchange rates are typed in.
        case instruments
        /// *Fill In Past Prices* (Instruments), for past prices and rates.
        case fillPastPrices
        /// A question about what two devices changed.
        case sync(SyncQuestion)
    }

    var id: String
    var systemImage: String
    var title: String
    var detail: String
    /// The line in place of ``detail`` when it has an amount in it.
    var amounts: AmountSentence?
    var target: Target
    /// The row's action, a verb or two: "Update", "Fill In".
    var action = "Open"
}

/// Finds what needs attention in the library's data: stale accounts,
/// accounts with problems in their trades, missing and outdated prices,
/// missing exchange rates, and past prices and rates the net-worth history
/// is missing (with *Fill In Past Prices*). The screen adds the library's
/// own state (sync conflicts, save errors) and plan warnings.
enum Attention {
    static func items(library: Library, valuator: Valuator, on today: CalendarDate, stalenessThreshold: Int,
                      locale: Locale = .current) -> [AttentionItem] {
        func accountName(_ id: AccountID) -> String { library.accounts[id]?.name ?? id.rawValue }
        func instrumentName(_ id: InstrumentID) -> String { library.instruments[id]?.name ?? id.rawValue }

        var items: [AttentionItem] = []

        // An account that holds nothing has nothing to check in (AccountStaleness).
        for stale in valuator.staleAccounts(on: today, threshold: stalenessThreshold, in: .netWorth)
        where valuator.emptySince(of: stale.account, on: today) == nil {
            let name = accountName(stale.account)
            if let last = stale.lastValuation {
                items.append(AttentionItem(
                    id: "stale.\(stale.account)", systemImage: "clock",
                    title: name,
                    detail: "Last value in \(GlanceText.month(last, relativeTo: today, locale: locale))",
                    target: .account(stale.account), action: "Update"))
            } else {
                items.append(AttentionItem(
                    id: "stale.\(stale.account)", systemImage: "clock",
                    title: name, detail: "No value yet", target: .account(stale.account),
                    action: library.accounts[stale.account]?.acceptsTypedValues == true ? "Update" : "Import"))
            }
        }
        items += tradeProblems(library: library, valuator: valuator, locale: locale)

        // Today's missing prices, then rates; an account without a value is stale above.
        let gaps = MissingValues(valuator.netWorth(on: today).accounts)?.gaps ?? []
        var missingPrices: Set<InstrumentID> = []
        for gap in gaps {
            guard case .price(let instrument) = gap.item else { continue }
            missingPrices.insert(instrument)
            items.append(AttentionItem(
                id: "price.\(instrument)", systemImage: "tag.slash",
                title: "No price for \(instrumentName(instrument))",
                detail: "\(Wording.names(gap.accounts.map(accountName))) "
                    + "\(gap.accounts.count == 1 ? "leaves" : "leave") it out of your net worth",
                target: .instrument(instrument), action: "Add Price"))
        }
        for gap in gaps {
            guard case .rate(let from, let to) = gap.item else { continue }
            items.append(AttentionItem(
                id: "fx.\(from)-\(to)", systemImage: "arrow.left.arrow.right",
                title: "No \(from) to \(to) exchange rate",
                detail: "\(Wording.names(gap.accounts.map(accountName))) "
                    + "\(gap.accounts.count == 1 ? "isn't" : "aren't") fully counted",
                target: .instruments, action: "Add Rate"))
        }

        for (instrument, date) in valuator.outdatedPrices(in: library, asOf: today)
        where !missingPrices.contains(instrument) {
            items.append(AttentionItem(
                id: "outdated.\(instrument)", systemImage: "tag",
                title: instrumentName(instrument),
                detail: "Last price \(AmountFormat.shortDate(date, locale: locale)), older than its account's value",
                target: .instrument(instrument), action: "Update"))
        }
        items += pastGaps(library: library, valuator: valuator, asOf: today, locale: locale)
        return items
    }

    /// The plan's money you can draw running out before locked money opens,
    /// in at least 5 of 100 futures, for Plan's banner.
    static func bridge(_ failure: PlanBridgeFailure?) -> (title: String, detail: String)? {
        guard let failure, failure.share >= 0.05 else { return nil }
        let futures = Int(wholeNumber: failure.share * 100)
        let age = failure.accessibleFromAge.map { " at \($0)" } ?? ""
        return ("Money could run short", "In \(futures) of 100 futures, before your pension money opens\(age)")
    }

    /// An item per account whose trades have problems, opening the account:
    /// "Directa", then "2 problems with trades: More sold than held · VWCE
    /// differs from the statement", with *Fix*. The
    /// problems are the ones the account's page lists
    /// (``TradeIssueNote/notes(for:library:valuator:locale:)``): more sold
    /// than held, an opening without a cost, a statement that differs from
    /// the trades, and the rest. Sorted by account name.
    static func tradeProblems(library: Library, valuator: Valuator,
                              locale: Locale = .current) -> [AttentionItem] {
        let affected = Set(valuator.tradeIssues().map(\.account)).compactMap { library.accounts[$0] }
        return affected.sorted { ($0.name, $0.id.rawValue) < ($1.name, $1.id.rawValue) }.compactMap { account in
            let notes = TradeIssueNote.notes(for: account.id, library: library, valuator: valuator, locale: locale)
            guard !notes.isEmpty else { return nil }
            var kinds: [String] = []
            for note in notes where !kinds.contains(note.title) {
                kinds.append(note.title)
            }
            let shown = kinds.prefix(2).joined(separator: " · ")
            let more = kinds.count > 2 ? " · \(kinds.count - 2) more" : ""
            return AttentionItem(
                id: "trades.\(account.id)", systemImage: "exclamationmark.triangle",
                title: account.name,
                detail: "\(Wording.count(notes.count, "problem")) with trades: \(shown)\(more)",
                target: .trades(account.id), action: "Fix")
        }
    }

    /// Prices and exchange rates missing on month ends before `asOf`, which
    /// leave accounts out of the net-worth history, with *Fill In Past
    /// Prices*: an item per currency, and per instrument for one or two
    /// (more are one item, so they don't crowd the card). The latest
    /// check-in's own gaps are the items above, typed in under Instruments.
    static func pastGaps(library: Library, valuator: Valuator, asOf: CalendarDate,
                         locale: Locale = .current) -> [AttentionItem] {
        let dates = valuator.dates(.monthEnds, in: .netWorth, through: asOf).filter { $0 < asOf }
        guard let missing = valuator.missingValues(in: .netWorth, on: dates)?.filter({ $0.item.isPriceOrRate })
        else { return [] }
        func counted(_ accounts: [AccountID], _ dates: [CalendarDate]) -> String {
            let names = Set(accounts).map { library.accounts[$0]?.name ?? $0.rawValue }.sorted()
            return "\(MissingValueNote.shortList(names)) \(names.count == 1 ? "isn't" : "aren't") fully counted in "
                + "your net worth \(MissingValueNote.when(dates, locale: locale))"
        }
        var items: [AttentionItem] = []
        var prices: [(InstrumentID, MissingValues.Gap)] = []
        for gap in missing.gaps {
            switch gap.item {
            case .rate(let from, let to):
                items.append(AttentionItem(
                    id: "past.fx.\(from)-\(to)", systemImage: "arrow.left.arrow.right",
                    title: "Past exchange rates for \(AmountFormat.symbol(for: from, locale: locale)) are missing",
                    detail: counted(gap.accounts, gap.dates), target: .fillPastPrices, action: "Fill In"))
            case .price(let instrument):
                prices.append((instrument, gap))
            case .noValuation:
                break
            }
        }
        func name(_ id: InstrumentID) -> String { library.instruments[id]?.name ?? id.rawValue }
        if prices.count > 2 {
            let gaps = prices.map(\.1)
            items.append(AttentionItem(
                id: "past.prices", systemImage: "tag.slash",
                title: "Past prices for \(prices.count) instruments are missing",
                detail: "\(MissingValueNote.shortList(prices.map { name($0.0) })): "
                    + counted(gaps.flatMap(\.accounts), Set(gaps.flatMap(\.dates)).sorted()),
                target: .fillPastPrices, action: "Fill In"))
        } else {
            for (instrument, gap) in prices {
                items.append(AttentionItem(
                    id: "past.price.\(instrument)", systemImage: "tag.slash",
                    title: "Past prices for \(name(instrument)) are missing",
                    detail: counted(gap.accounts, gap.dates), target: .fillPastPrices, action: "Fill In"))
            }
        }
        return items
    }
}

extension AttentionItem {
    /// What two devices changed that only you can decide (UI.md, "Changed on
    /// two devices").
    init(_ question: SyncQuestion, _ text: SyncQuestionText) {
        let detail = text.detail(question)
        self.init(id: "sync.\(question.id)", systemImage: text.systemImage(question), title: text.title(question),
                  detail: detail.text, amounts: detail.hasAmounts ? detail : nil, target: .sync(question), action: text.action(question))
    }
}
