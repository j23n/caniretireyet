import Foundation
import Model
import Tracker

// The account list's rows, groups and subtotals, for the Accounts tab and
// the sidebar, computed without SwiftUI so they can be checked on Linux.

/// One account in the list, valued.
struct AccountListItem: Hashable, Sendable, Identifiable {
    var account: Account
    /// The date the row reports on: today, or the closing date.
    var date: CalendarDate
    /// The value in the base currency on ``date``.
    var value: Decimal
    /// How it changed between the last two check-ins, in the base currency;
    /// `nil` when it didn't, or its first value is between them.
    var change: Decimal? = nil
    /// The last 12 months in the account's own currency (no exchange rate
    /// needed), for the sparkline; values that can't be worked out are
    /// incomplete, drawn as gaps.
    var sparkline: [ChartPoint]

    var id: AccountID { account.id }

    /// `includesSparkline: false` leaves ``sparkline`` empty, for places that
    /// don't draw it (the sidebar).
    init(account: Account, valuator: Valuator, date: CalendarDate, includesSparkline: Bool = true) {
        self.account = account
        self.date = date
        value = valuator.value(of: account.id, on: date)?.knownValue ?? 0
        let yearAgo = date.adding(months: -12)
        // A trades account's history starts with its first valuation or trade.
        let first = valuator.firstRecordDate(of: account.id)
        if includesSparkline, let first, first <= date {
            sparkline = valuator.series(of: account.id, in: .account, from: max(yearAgo, first), through: date)
                .chartPoints
        } else {
            sparkline = []
        }
    }
}

/// An account with nothing in it (UI.md, "Account detail").
enum EmptyAccount {
    /// The day an open account has held nothing since (a zero balance, or no
    /// cash and no quantity), when that's some weeks before `date`: its page
    /// offers to close it on that day. `nil` for a closed account, or one
    /// that holds something.
    static func since(_ account: Account, valuator: Valuator, on date: CalendarDate) -> CalendarDate? {
        guard !account.isClosed, let since = valuator.emptySince(of: account.id, on: date),
              since.days(to: date) > Valuator.defaultStalenessThreshold
        else { return nil }
        return since
    }
}

/// One group of the list (Cash, Investments, …) with its subtotal.
struct AccountListSection: Hashable, Sendable, Identifiable {
    var group: AccountGroup
    var items: [AccountListItem]

    var id: AccountGroup { group }

    /// The sum of the rows, in the base currency.
    var subtotal: Decimal {
        items.reduce(Decimal(0)) { $0 + $1.value }
    }
}

/// The account list for a search (UI.md, "Accounts"): the Accounts tab's,
/// and without sparklines the sidebar's, so the two always agree.
struct AccountList: Hashable, Sendable {
    /// Open accounts by group, in display order; only groups that have some.
    var sections: [AccountListSection]
    /// Closed accounts, most recently closed first.
    var closed: [AccountListItem]

    /// The value whose text is widest among the rows (open and closed), in
    /// the base currency. Each row reserves this width for its amount, so the
    /// amounts line up on the right and the sparklines in a column beside them.
    func widestValue(currency: CurrencyCode, locale: Locale = .current) -> Decimal? {
        let values = sections.flatMap(\.items).map(\.value) + closed.map(\.value)
        return values.max { lhs, rhs in
            AmountFormat.amount(lhs, currency: currency, locale: locale).count
                < AmountFormat.amount(rhs, currency: currency, locale: locale).count
        }
    }

    /// How many open accounts are shown.
    var openCount: Int {
        sections.reduce(0) { $0 + $1.items.count }
    }

    var isEmpty: Bool {
        sections.isEmpty && closed.isEmpty
    }

    /// The open accounts' values added up, in the base currency: the sum of
    /// the sections' subtotals (accounts left out of net worth too, as listed).
    var openTotal: Decimal {
        sections.reduce(Decimal(0)) { $0 + $1.subtotal }
    }

    /// `group` lists only that group's accounts, open and closed: a group's
    /// page in the sidebar layout. `includesSparklines: false` leaves every
    /// row's sparkline empty.
    init(library: Library, valuator: Valuator, query: String = "", group: AccountGroup? = nil,
         today: CalendarDate, includesSparklines: Bool = true) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let accounts = library.accounts.values.filter { account in
            (group == nil || account.group == group) && Self.matches(account, query: trimmed)
        }
        let open = accounts.filter { !Self.listsAsClosed($0, today: today) }.sortedForDisplay()
        let closedAccounts = accounts.filter { Self.listsAsClosed($0, today: today) }
            .sorted { ($0.closed ?? $0.opened, $1.name) > ($1.closed ?? $1.opened, $0.name) }

        var sections: [AccountListSection] = []
        for account in open {
            let item = AccountListItem(account: account, valuator: valuator, date: today,
                                       includesSparkline: includesSparklines)
            if let index = sections.firstIndex(where: { $0.group == account.group }) {
                sections[index].items.append(item)
            } else {
                sections.append(AccountListSection(group: account.group, items: [item]))
            }
        }
        let changes = valuator.changeSinceLastCheckIn(asOf: today)?.accounts ?? []
        for change in changes where change.change.start != 0 && change.problems.isEmpty
            && DeltaFormat.direction(of: change.change.change, precision: .whole) != 0 {
            for section in sections.indices {
                guard let row = sections[section].items.firstIndex(where: { $0.id == change.account }) else { continue }
                sections[section].items[row].change = change.change.change
            }
        }
        self.sections = sections
        closed = closedAccounts.map { account in
            AccountListItem(account: account, valuator: valuator, date: account.closed ?? today,
                            includesSparkline: includesSparklines)
        }
    }

    /// Whether `account` is listed with the closed accounts on `today`: it
    /// closed before today. One closing today or later is still open.
    static func listsAsClosed(_ account: Account, today: CalendarDate) -> Bool {
        account.isClosed && !account.isOpen(on: today)
    }

    /// Whether `account` matches a search: its name, institution, kind,
    /// group, tags or notes contain every word of `query`, ignoring case and
    /// accents. An empty query matches everything.
    static func matches(_ account: Account, query: String) -> Bool {
        let words = query.split(whereSeparator: \.isWhitespace).map(String.init)
        guard !words.isEmpty else { return true }
        let haystack = ([account.name, account.institution ?? "", account.kind.displayName, account.group.description,
                         account.notes ?? "", account.currency.rawValue] + account.tags)
            .joined(separator: " ")
        return words.allSatisfy { word in
            haystack.range(of: word, options: [.caseInsensitive, .diacriticInsensitive]) != nil
        }
    }
}
