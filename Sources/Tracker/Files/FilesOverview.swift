import Foundation
import Model

/// What the files page shows (UI.md, "Files"): each open account with the
/// days its files cover and the one thing to say about it, the files nobody
/// has an account for, and when something was last added.
public struct FilesOverview: Hashable, Sendable {
    /// What an account's line says: what it asks for, or how far it goes.
    public enum Status: Hashable, Sendable {
        /// Its files have no balance, or a broker's start after its history
        /// did, so its value isn't known: what was in it on this day?
        case needsBalance(CalendarDate)
        /// Money moved on days that no file covers.
        case missing(Gap)
        case repeated(PaymentPair)
        /// Money that left another account for it, which its files don't
        /// have yet; `from` is `nil` when it's from several.
        case onItsWay(amount: Decimal, from: AccountID?)
        /// The last day its files cover.
        case upTo(CalendarDate)
        /// The day its value was typed.
        case updated(CalendarDate)
        /// Nothing is known of it yet.
        case empty
    }

    public struct Row: Hashable, Sendable, Identifiable {
        public var account: Account
        /// What it's worth today in its own currency, as far as it's known.
        public var value: Decimal?
        public var lane: FileLanes.Lane
        public var status: Status
        public var hasFiles: Bool
        public var id: AccountID { account.id }
    }

    /// The accounts that are open, in the order of the accounts list.
    public var rows: [Row]
    public var lanes: FileLanes
    /// The files whose account isn't known, the one added last first.
    public var unfiled: [ImportRecord]
    /// Whether the files just added are the first ones here.
    public var isFirst: Bool
    /// The day something was last added or typed here; `nil` when nothing was.
    public var lastAdded: CalendarDate?

    /// - Parameter batch: what was just added, drawn stronger.
    public init(_ records: Records, reading: RecordsReading, valuator: Valuator, latest batch: ImportMark? = nil,
                today: CalendarDate) {
        let accounts = records.accounts.values.filter { $0.isOpen(on: today) }.sorted {
            ($0.group, $0.name, $0.id) < ($1.group, $1.name, $1.id)
        }
        let files = records.imports()
        let typed = Dictionary(grouping: records.typedValues.values.filter { !$0.isHidden }, by: \.value.account)
        var covered: [AccountID: [ClosedRange<CalendarDate>]] = [:]
        lanes = FileLanes(accounts.map { account in
            func days(_ files: [ImportRecord]) -> [ClosedRange<CalendarDate>] {
                FileLanes.joined(files.flatMap { $0.days(of: account.id) }.filter { $0.first <= $0.last }.map { $0.first...$0.last })
            }
            let all = days(files)
            covered[account.id] = all
            let added = batch.map { batch in
                FileLanes.subtracting(days(files.filter { $0.batch != batch }), from: days(files.filter { $0.batch == batch }))
            }
            let missing = reading.gaps.filter { $0.account == account.id && $0.answer == nil }.compactMap { gap in
                let first = gap.from.adding(days: 1)
                return first <= gap.through ? first...gap.through : nil
            }
            let dots = (typed[account.id] ?? []).map(\.value.date).filter { day in !all.contains { $0.contains(day) } }
            return FileLanes.Account(id: account.id, covers: all, added: added ?? [], missing: missing, typed: dots)
        }, today: today)
        rows = zip(accounts, lanes.lanes).map { account, lane in
            let value = valuator.value(of: account.id, on: today, in: .account)
            return Row(
                account: account, value: value?.status == .valued ? value?.knownValue : nil, lane: lane,
                status: Self.status(of: account, covered: covered[account.id] ?? [], records: records, reading: reading),
                hasFiles: covered[account.id]?.isEmpty == false)
        }
        unfiled = files.filter { $0.unfiled != nil }
        lastAdded = records.lastAdded
        isFirst = batch != nil && files.allSatisfy { $0.batch == batch } && !files.isEmpty
    }

    /// The one thing to say about an account: what it asks for first.
    private static func status(of account: Account, covered: [ClosedRange<CalendarDate>], records: Records,
                               reading: RecordsReading) -> Status {
        let values = reading.library.valuations(for: account.id)
        if let last = covered.last?.upperBound, account.valuationMode == .balance,
           values.isEmpty || values.last.map({ $0.date < last }) == true && !reading.library.trades(for: account.id).isEmpty {
            return .needsBalance(last)
        }
        if let gap = reading.gaps.last(where: { $0.account == account.id && $0.answer == nil }) { return .missing(gap) }
        if let pair = reading.repeatedPayments.last(where: { $0.kept.account == account.id }) { return .repeated(pair) }
        let moving = reading.onItsWay(to: account.id)
        if !moving.isEmpty {
            let from = Set(moving.map(\.from.account))
            return .onItsWay(amount: moving.reduce(0) { $0 + $1.amount }, from: from.count == 1 ? from.first : nil)
        }
        if let last = covered.last?.upperBound { return .upTo(last) }
        return values.last.map { .updated($0.date) } ?? .empty
    }
}

extension Records {
    /// The day files were last added, or a value was last typed on its own.
    public var lastAdded: CalendarDate? {
        (imports.values.compactMap(\.batch.day) + typedValues.values.compactMap { $0.batch?.day }).max()
    }
}
