import Foundation
import Model
import Observation
import Tracker

/// The accounts brought up to date today (UI.md, "Update"), so what's to do
/// can say so and take each back. What was recorded is in the library; this
/// is only the list, for as long as the app runs, and it starts again each
/// day.
@Observable @MainActor
final class AccountUpdateStore {
    /// What an account got.
    enum Result: Hashable, Sendable {
        /// Nothing was bought, sold, paid in or taken out.
        case noTransactions
        /// This many trades, and nothing else.
        case trades(Int)
        /// The same balance.
        case sameBalance
        /// A balance typed, and what it changed by since the one before.
        case typed(change: Decimal?)
        /// Its totals, without its transactions, and what was spent.
        case totals(spent: Decimal)
        /// A wallet's count.
        case counted
        /// Nothing new yet: its value stays the one from ``last``, and it
        /// asks again a month later.
        case asksAgain(last: CalendarDate?)
    }

    /// One account's update.
    struct Done: Identifiable, Hashable, Sendable {
        var account: AccountID
        var result: Result
        /// What to take back; `nil` for what's undone where it was made,
        /// such as a trade.
        var record: AccountUpdateRecord?

        var id: AccountID { account }

        /// Whether it still waits for a new value.
        var isWaiting: Bool { if case .asksAgain = result { true } else { false } }
    }

    private var list: [Done] = []
    private var day: CalendarDate?
    private let library: LibraryStore

    init(library: LibraryStore) {
        self.library = library
    }

    /// The accounts updated on `today`, in that order, without those deleted
    /// or closed since.
    func done(on today: CalendarDate) -> [Done] {
        guard day == today else { return [] }
        return list.filter { library.account($0.account)?.isClosed == false }
    }

    /// Nothing was bought, sold, paid in or taken out of `account`, besides
    /// the `trades` added just before.
    func recordNoTransactions(of account: AccountID, trades: Int = 0, on date: CalendarDate = .today()) throws {
        let record = try record(for: account) { $0.recordNoTransactions(of: account, on: date) }
        add(trades > 0 ? Done(account: account, result: .trades(trades))
            : Done(account: account, result: .noTransactions, record: record), on: date)
    }

    /// Nothing was bought, sold, paid in or taken out of any of `accounts`:
    /// all of them are recorded, or none.
    func recordNoTransactions(in accounts: [AccountID], on date: CalendarDate = .today()) throws {
        var records: [AccountUpdateRecord] = []
        try library.update { library in
            records = accounts.compactMap { library.recordNoTransactions(of: $0, on: date) }
        }
        for record in records { add(Done(account: record.account, result: .noTransactions, record: record), on: date) }
    }

    /// `account` holds, or is worth, `balance`, which is `change` more than
    /// before; `nil` for its first value.
    func recordBalance(_ balance: Decimal, change: Decimal?, paidIn: Decimal = 0, interest: Decimal = 0,
                       of account: AccountID, on date: CalendarDate = .today()) throws {
        let record = try record(for: account) {
            $0.recordBalance(balance, paidIn: paidIn, interest: interest, of: account, on: date)
        }
        add(Done(account: account, result: change == 0 ? .sameBalance : .typed(change: change), record: record), on: date)
    }

    /// `account`'s balance, with what came in and was spent, without its
    /// transactions.
    func recordTotals(balance: Decimal, cameIn: Decimal, spent: Decimal, of account: AccountID,
                      on date: CalendarDate = .today()) throws {
        let record = try record(for: account) {
            $0.recordTotals(balance: balance, cameIn: cameIn, spent: spent, of: account, on: date)
        }
        add(Done(account: account, result: .totals(spent: spent), record: record), on: date)
    }

    /// `account` has no new value yet: it asks again in a month.
    func askAgain(about account: AccountID, on date: CalendarDate = .today()) throws {
        let last = library.valuator.upToDateThrough(of: account, on: date)
        let record = try record(for: account) { $0.askAgain(about: account, on: date) }
        add(Done(account: account, result: .asksAgain(last: last), record: record), on: date)
    }

    /// The wallet `account` was counted on its own screen.
    func counted(_ account: AccountID, on date: CalendarDate = .today()) {
        add(Done(account: account, result: .counted), on: date)
    }

    /// Takes `done` back: the account is as it was before.
    func undo(_ done: Done) throws {
        guard let record = done.record else { return }
        try library.update { $0.undo(record) }
        list.removeAll { $0.id == done.id }
    }

    /// Changes the library by `edit`. A starting estimate becomes an account
    /// of your own first, and is one again after an undo.
    private func record(for account: AccountID, _ edit: (inout Library) -> AccountUpdateRecord?) throws
        -> AccountUpdateRecord? {
        var record: AccountUpdateRecord?
        try library.update { library in
            let estimate = library.accounts[account].flatMap { $0.isStartingEstimate ? $0 : nil }
            if estimate != nil { library.adoptStartingEstimates(only: [account]) }
            record = edit(&library)
            if let estimate { record = record?.starting(from: estimate) }
        }
        return record
    }

    /// A second update of an account the same day takes the first one's
    /// place, and its undo gives back what the first one wrote.
    private func add(_ done: Done, on date: CalendarDate) {
        if day != date { list = [] }
        day = date
        list.removeAll { $0.id == done.id }
        list.append(done)
    }
}
