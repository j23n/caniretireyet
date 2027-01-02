import Model

/// The days each account's files cover, drawn next to each other on one
/// stretch of time (UI.md, "Files"): where the lanes' parts go, from 0 at
/// the left to 1 at the right.
public struct FileLanes: Hashable, Sendable {
    /// What's known of one account's days.
    public struct Account: Hashable, Sendable {
        public var id: AccountID
        /// The days its files cover, in any order.
        public var covers: [ClosedRange<CalendarDate>]
        /// Those of the files just added.
        public var added: [ClosedRange<CalendarDate>]
        /// The days that are missing.
        public var missing: [ClosedRange<CalendarDate>]
        /// The days its value was typed on.
        public var typed: [CalendarDate]

        public init(id: AccountID, covers: [ClosedRange<CalendarDate>] = [], added: [ClosedRange<CalendarDate>] = [],
                    missing: [ClosedRange<CalendarDate>] = [], typed: [CalendarDate] = []) {
            self.id = id
            self.covers = covers
            self.added = added
            self.missing = missing
            self.typed = typed
        }
    }

    /// A part of a lane, from one share of its width to another.
    public struct Part: Hashable, Sendable {
        public enum Kind: Hashable, Sendable {
            case covered, added, missing
        }

        public var kind: Kind
        public var from: Double
        public var to: Double

        public init(kind: Kind, from: Double, to: Double) {
            self.kind = kind
            self.from = from
            self.to = to
        }
    }

    public struct Lane: Hashable, Sendable, Identifiable {
        public var id: AccountID
        /// What's covered first, then what was just added, then what's missing, which goes over both.
        public var parts: [Part]
        /// Where its value was typed.
        public var dots: [Double]
    }

    /// A month's first day on the lanes; `isNamed` when there's room for its name.
    public struct Month: Hashable, Sendable, Identifiable {
        public var month: YearMonth
        public var at: Double
        public var isNamed: Bool
        public var id: YearMonth { month }
    }

    /// The most months a lane shows, and how many it shows when the files fit in fewer.
    public static let mostMonths = 12
    public static let fewestMonths = 6

    public let days: ClosedRange<CalendarDate>
    public let months: [Month]
    public let lanes: [Lane]

    /// The lanes up to `today`: six months, or up to a year when a file
    /// just added goes further back.
    public init(_ accounts: [Account], today: CalendarDate) {
        let newest = today.yearMonth
        let oldest = accounts.flatMap(\.added).map(\.lowerBound.yearMonth).min() ?? newest
        let count = min(max(oldest.months(to: newest) + 1, Self.fewestMonths), Self.mostMonths)
        let first = newest.adding(months: 1 - count).firstDay
        // A file can have a payment dated tomorrow.
        let last = max(today, accounts.flatMap { $0.covers + $0.added }.map(\.upperBound).max() ?? today)
        let days = first...min(last, today.adding(days: 7))
        self.days = days
        let length = Double(days.lowerBound.days(to: days.upperBound) + 1)
        func start(_ date: CalendarDate) -> Double { Double(days.lowerBound.days(to: date)) / length }
        func part(_ kind: Part.Kind, _ range: ClosedRange<CalendarDate>) -> Part? {
            guard range.overlaps(days) else { return nil }
            let shown = range.clamped(to: days)
            return Part(kind: kind, from: start(shown.lowerBound), to: start(shown.upperBound.adding(days: 1)))
        }
        let step = count > 7 ? 2 : 1
        months = (0..<count).map { index in
            let month = newest.adding(months: index + 1 - count)
            return Month(month: month, at: start(month.firstDay), isNamed: index % step == 0)
        }
        lanes = accounts.map { account in
            let covered = Self.joined(account.covers)
            let added = Self.joined(account.added)
            return Lane(id: account.id,
                        parts: covered.compactMap { part(.covered, $0) } + added.compactMap { part(.added, $0) }
                            + account.missing.sorted { $0.lowerBound < $1.lowerBound }.compactMap { part(.missing, $0) },
                        dots: account.typed.filter(days.contains).sorted().map { start($0) + 0.5 / length })
        }
    }

    /// Ranges that touch or overlap, as one.
    public static func joined(_ ranges: [ClosedRange<CalendarDate>]) -> [ClosedRange<CalendarDate>] {
        var joined: [ClosedRange<CalendarDate>] = []
        for range in ranges.sorted(by: { ($0.lowerBound, $0.upperBound) < ($1.lowerBound, $1.upperBound) }) {
            if let last = joined.last, range.lowerBound <= last.upperBound.adding(days: 1) {
                joined[joined.count - 1] = last.lowerBound...max(last.upperBound, range.upperBound)
            } else {
                joined.append(range)
            }
        }
        return joined
    }

    /// The days of `ranges` that none of `others` has: what a file added
    /// that wasn't there.
    public static func subtracting(_ others: [ClosedRange<CalendarDate>], from ranges: [ClosedRange<CalendarDate>])
        -> [ClosedRange<CalendarDate>] {
        var left = joined(ranges)
        for other in joined(others) {
            left = left.flatMap { range -> [ClosedRange<CalendarDate>] in
                guard range.overlaps(other) else { return [range] }
                var parts: [ClosedRange<CalendarDate>] = []
                if range.lowerBound < other.lowerBound {
                    parts.append(range.lowerBound...other.lowerBound.adding(days: -1))
                }
                if range.upperBound > other.upperBound {
                    parts.append(other.upperBound.adding(days: 1)...range.upperBound)
                }
                return parts
            }
        }
        return left
    }
}
