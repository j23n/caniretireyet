import Foundation
import Model
import Storage
import Tracker

/// What two devices changed at once, sorted into what only the person can
/// decide and what's settled already (docs/SYNC.md, "What the app asks").
public struct SyncReview: Sendable, Equatable {
    public var questions: [SyncQuestion] = []
    /// The latest first.
    public var settled: [SettledChange] = []

    public init() {}

    /// How long a settled change is listed.
    public static let settledFor: TimeInterval = 30 * 24 * 60 * 60

    public init(conflicts: [SyncConflict], library: Library, now: Date = Date(), calendar: Calendar = .current) {
        let others = conflicts.otherBalances
        var values: [ValueConflict] = []
        for conflict in conflicts {
            switch Self.sort(conflict, library, others) {
            case .ask(let value): values.append(value)
            case .list(let change): settled.append(change)
            case .leaveOut: break
            }
        }
        let payments = library.repeatedPayments()
        questions = Self.checkIns(&values) + values.map(SyncQuestion.value) + payments.map(SyncQuestion.payment)
        settled += Self.imports(in: library, calendar)
        settled = settled.filter { $0.at.map { now.timeIntervalSince($0) <= Self.settledFor } ?? true }
            .sorted { ($0.at ?? .distantPast, $1.id) > ($1.at ?? .distantPast, $0.id) }
    }

    private enum Outcome {
        case ask(ValueConflict)
        case list(SettledChange)
        case leaveOut
    }

    private static func sort(_ conflict: SyncConflict, _ library: Library, _ others: [AccountID: [CalendarDate: [Decimal]]]) -> Outcome {
        let field = conflict.location.last ?? ""
        func list(_ subject: SettledChange.Subject) -> Outcome { .list(SettledChange(conflict, subject)) }
        switch LibraryFile(path: conflict.path) {
        case .month?:
            guard conflict.location.count >= 2 else { return .leaveOut }
            let key = conflict.location[1].split(separator: "|").map(String.init)
            guard key.count >= 2, let date = CalendarDate(key[0]) else { return .leaveOut }
            let account = AccountID(key[1])
            // Where a record came from says nothing about the money.
            guard !["source", "import", "separate"].contains(field) else { return .leaveOut }
            switch conflict.location[0] {
            case "valuations":
                let id = ValuationKey(account: account, date: date)
                guard library.valuations(for: account).contains(where: { $0.date == date }) else { return .leaveOut }
                guard !conflict.wasDeleted, conflict.location.count == 3, let typed = ValueField(rawValue: field) else { return list(.value(id)) }
                if typed.followsFromLines, library.accounts[account]?.kind == .wallet
                    || library.lineStretches(of: account).contains(where: { $0.through == date }) { return .leaveOut }
                if typed.isBalance, let right = library.balanceThatAddsUp(of: account, on: date, otherBalances: others[account] ?? [:]),
                   right == conflict.shown.decimal { return .leaveOut }
                return .ask(ValueConflict(conflict: conflict, subject: .value(id, typed)))
            case "lines":
                guard key.count == 3 else { return .leaveOut }
                let id = BankLineKey(account: account, date: date, id: BankLineID(key[2]))
                return library.line(id) == nil ? .leaveOut : list(.line(id))
            case "trades":
                guard key.count == 3 else { return .leaveOut }
                let id = TradeKey(account: account, date: date, id: TradeID(key[2]))
                return library.trade(id) == nil ? .leaveOut : list(.trade(id))
            // Prices and rates are looked up, and any of them will do.
            default: return .leaveOut
            }
        case .plan(let id)?:
            guard let plan = library.plans[id] else { return .leaveOut }
            if !conflict.wasDeleted, let asked = PlanField.at(conflict.location, in: plan, library) {
                return .ask(ValueConflict(conflict: conflict, subject: .plan(id, asked)))
            }
            return list(.plan(id))
        case .settings?:
            if conflict.location.first == "categories", conflict.location.count > 1 { return list(.category(CategoryID(conflict.location[1]))) }
            return field == "schemaVersion" ? .leaveOut : list(.settings)
        case .account(let id)?: return library.accounts[id] == nil ? .leaveOut : list(.account(id))
        case .instrument(let id)?: return library.instruments[id] == nil ? .leaveOut : list(.instrument(id))
        // The app writes these itself.
        case .importProfile?, .baseline?, .headlines?, nil: return .leaveOut
        }
    }

    /// Takes the values of a check-in that two devices did out of `values`:
    /// two accounts or more with balances that differ on one date.
    private static func checkIns(_ values: inout [ValueConflict]) -> [SyncQuestion] {
        var byDate: [CalendarDate: [ValueConflict]] = [:]
        for value in values {
            if case .value(let key, _) = value.subject { byDate[key.date, default: []].append(value) }
        }
        let checkIns = byDate.filter { _, values in
            Set(values.compactMap { value -> AccountID? in
                if case .value(let key, let field) = value.subject, field.isBalance { key.account } else { nil }
            }).count > 1
        }
        let asked = Set(checkIns.values.joined().map(\.id))
        values.removeAll { asked.contains($0.id) }
        return checkIns.sorted { $0.key > $1.key }.map { .checkIn(CheckInConflict(date: $0.key, values: $0.value)) }
    }

    /// Months that two devices imported and that add up.
    private static func imports(in library: Library, _ calendar: Calendar) -> [SettledChange] {
        let accounts = Set(library.months.values.flatMap { month in month.lines.filter { $0.importMark?.device != nil }.map(\.account) })
        return accounts.sorted().flatMap { account in
            library.lineStretches(of: account).compactMap { stretch -> SettledChange? in
                let marks = stretch.countedLines.compactMap(\.importMark)
                let devices = Set(marks.compactMap(\.device)).sorted()
                guard devices.count > 1, stretch.addsUp, let through = stretch.through, let day = marks.compactMap(\.day).max() else { return nil }
                return SettledChange(import: .init(account: account, through: through, devices: devices, lines: stretch.countedLines.count),
                                     at: calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)))
            }
        }
    }
}

/// Something only the person can decide.
public enum SyncQuestion: Sendable, Hashable, Identifiable {
    case value(ValueConflict)
    case checkIn(CheckInConflict)
    /// Two lines that may be one payment.
    case payment(RepeatedPayment)

    public var id: String {
        switch self {
        case .value(let value): value.id
        case .checkIn(let checkIn): "check-in/\(checkIn.date)"
        case .payment(let payment): "payment/\(payment.id)"
        }
    }
}

/// A check-in done on two devices, with different balances.
public struct CheckInConflict: Sendable, Hashable {
    public var date: CalendarDate
    /// Sorted by account.
    public var values: [ValueConflict]

    /// A device that wrote some of the values.
    public struct Device: Sendable, Hashable, Identifiable {
        public var id: String
        public var name: String
        /// When it wrote the last of them.
        public var at: Date
    }

    /// The devices, the first to write first.
    public var devices: [Device] {
        let versions = values.flatMap(\.versions).compactMap { version in
            version.writer.map { Device(id: $0, name: version.device ?? "", at: version.writtenAt ?? .distantPast) }
        }
        return Dictionary(versions.map { ($0.id, $0) }) { $0.at > $1.at ? $0 : $1 }.values.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    }
}

/// Something two devices changed that needs no answer. The person can still
/// look at it, or choose the other value.
public struct SettledChange: Sendable, Hashable, Identifiable {
    /// What was changed.
    public enum Subject: Sendable, Hashable {
        case account(AccountID)
        case category(CategoryID)
        case instrument(InstrumentID)
        case line(BankLineKey)
        case plan(PlanID)
        case settings
        case trade(TradeKey)
        case value(ValuationKey)
    }

    /// A month imported on several devices, whose lines came together.
    public struct Import: Sendable, Hashable {
        public var account: AccountID
        /// The date of the balance its lines lead to.
        public var through: CalendarDate
        public var devices: [String]
        public var lines: Int
    }

    public enum Kind: Sendable, Hashable {
        case imported(Import)
        /// Two values, of which the later or the confirmed one counts.
        case changed(SyncConflict, Subject)
        /// It was deleted on one device and changed on another, so it stays.
        case kept(SyncConflict, Subject)
    }

    public var kind: Kind
    /// When it happened.
    public var at: Date?

    init(_ conflict: SyncConflict, _ subject: Subject) {
        kind = conflict.wasDeleted ? .kept(conflict, subject) : .changed(conflict, subject)
        // Later edits don't list it for longer.
        at = conflict.wasDeleted ? conflict.versions.first?.writtenAt : conflict.latest
    }

    init(import month: Import, at date: Date?) {
        kind = .imported(month)
        at = date
    }

    public var id: String {
        switch kind {
        case .imported(let month): "import/\(month.account)/\(month.through)"
        case .changed(let conflict, _): conflict.id
        case .kept(let conflict, _): "kept/\(conflict.id)"
        }
    }

    /// The field that has two values, in the middle of a sentence: "note".
    public var field: String? {
        guard case .changed(let conflict, _) = kind, let key = conflict.location.last(where: { Int($0) == nil }) else { return nil }
        switch key {
        case _ where conflict.location.first == "payJobs": return "what your pay is for"
        case "class": return "kind"
        case "otherAccount": return "other account"
        case "institution": return "bank"
        case "notes": return "note"
        default:
            // availableFromAge: "available from age"
            return key.reduce(into: "") { $0 += $1.isUppercase ? " " + $1.lowercased() : String($1) }
        }
    }

    private static let harmless: Set<String> = [
        "category", "class", "color", "confirmed", "country", "emoji", "hidden", "institution", "name", "note", "notes", "otherAccount", "tags", "text",
    ]

    /// Whether another choice could change net worth or a plan.
    public var affectsNumbers: Bool {
        switch kind {
        case .imported: false
        case .changed(let conflict, _): conflict.location.first != "payJobs" && !(conflict.location.last { Int($0) == nil }.map(Self.harmless.contains) ?? false)
        case .kept(_, let subject):
            switch subject {
            case .category, .line: false
            case .account, .instrument, .plan, .settings, .trade, .value: true
            }
        }
    }
}

extension Sequence<SyncConflict> {
    /// The balances that conflicts hide, by account and date.
    var otherBalances: [AccountID: [CalendarDate: [Decimal]]] {
        reduce(into: [:]) { result, conflict in
            guard let (key, field) = conflict.valuation, ValueField(rawValue: field)?.isBalance == true else { return }
            result[key.account, default: [:]][key.date, default: []] += conflict.hidden.compactMap(\.decimal)
        }
    }
}
