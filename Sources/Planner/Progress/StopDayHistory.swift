import Foundation
import Model
import Tracker

/// The day you could stop as each month found it (PROGRESS.md, "How the
/// day moved"), and what the app knows about why it moved.
public struct StopDayHistory: Hashable, Sendable {
    /// Something that moved with the day. Facts, not reasons.
    public enum Cause: Hashable, Sendable {
        /// The plan was changed.
        case plan
        /// The app calculates differently.
        case calculations
        /// Money added to the plan's accounts, or taken out below zero.
        case saved(Decimal)
        /// What markets added to them, or took below zero.
        case markets(Decimal)
    }

    /// One month's answer.
    public struct Entry: Hashable, Sendable, Identifiable {
        public var month: YearMonth
        /// The check-in it was recorded at.
        public var date: CalendarDate
        public var day: StopDay
        /// How many weeks later the day is than the month before; negative
        /// is sooner. `nil` for the first, when either has no day, and when
        /// the app calculates differently since.
        public var weeks: Int?
        /// What changed with it: the plan and the calculations first, then
        /// the larger of what you saved and what markets did.
        public var causes: [Cause]

        public var id: YearMonth { month }

        public init(month: YearMonth, date: CalendarDate, day: StopDay, weeks: Int? = nil, causes: [Cause] = []) {
            self.month = month
            self.date = date
            self.day = day
            self.weeks = weeks
            self.causes = causes
        }
    }

    /// Oldest first, one a month: the last of a month with two.
    public var entries: [Entry]

    public init(entries: [Entry] = []) {
        self.entries = entries
    }

    /// The answers `headlines` recorded that have a day. Those from before
    /// answers had one are left out.
    public init(_ headlines: [Headline], valuator: Valuator) {
        let found = headlines.sorted { $0.date < $1.date }.compactMap { headline -> (Headline, StopDay)? in
            StopDay(RetirementAnswer(recorded: headline, birthDate: nil)).map { (headline, $0) }
        }
        var months: [(month: YearMonth, headline: Headline, day: StopDay)] = []
        for (index, (headline, day)) in found.enumerated() {
            let month = index == 0 ? Self.month(closedOn: headline.date)
                : BudgetMonth.months(after: found[index - 1].0.date, through: headline.date).last
                    ?? headline.date.yearMonth
            if months.last?.month == month { months.removeLast() }
            months.append((month, headline, day))
        }
        entries = months.enumerated().map { index, now in
            guard index > 0 else { return Entry(month: now.month, date: now.headline.date, day: now.day) }
            let before = months[index - 1]
            var causes: [Cause] = []
            if before.headline.planHash != now.headline.planHash { causes.append(.plan) }
            if before.headline.engine != now.headline.engine { causes.append(.calculations) }
            let change = valuator.change(from: before.headline.date, to: now.headline.date, in: .planAssets).total
            if change.saved != 0 || change.market != 0 {
                causes.append(abs(change.saved) >= abs(change.market) ? .saved(change.saved) : .markets(change.market))
            }
            let weeks = causes.contains(.calculations) ? nil
                : Self.weeks(from: before.day, on: before.headline.date, to: now.day, on: now.headline.date)
            return Entry(month: now.month, date: now.headline.date, day: now.day,
                         weeks: weeks, causes: causes)
        }
    }

    /// The month the day is compared with: the first of the latest one's
    /// year, or the first of all in a year with one.
    public var reference: Entry? {
        guard let last = entries.last, entries.count > 1 else { return nil }
        let first = entries.first { $0.month.year == last.month.year }
        return first == last ? entries.first : first
    }

    /// A month's move on a chart, in weeks from where the first one starts:
    /// from where the day was to where it went. Later is up. A month that
    /// can't be compared with the one before moves nothing.
    public struct Move: Hashable, Sendable, Identifiable {
        public var month: YearMonth
        public var from: Int
        public var to: Int

        public var id: YearMonth { month }
    }

    /// The moves of the last `count` entries.
    public func moves(last count: Int = 12) -> [Move] {
        var level = 0
        return entries.suffix(count).compactMap { entry in
            guard let weeks = entry.weeks else { return nil }
            defer { level += weeks }
            return Move(month: entry.month, from: level, to: level + weeks)
        }
    }

    /// The month a first check-in closes: its own from the 16th, else the one before.
    private static func month(closedOn date: CalendarDate) -> YearMonth {
        date.day > 15 ? date.yearMonth : date.yearMonth.adding(months: -1)
    }

    private static func weeks(from before: StopDay, on first: CalendarDate, to after: StopDay,
                              on last: CalendarDate) -> Int? {
        // Today is a later day each month, which isn't a move.
        guard before != .now || after != .now else { return 0 }
        func day(_ stop: StopDay, _ now: CalendarDate) -> CalendarDate? { stop == .now ? now : stop.date }
        guard let from = day(before, first), let to = day(after, last) else { return nil }
        return Int((Double(from.days(to: to)) / 7).rounded())
    }
}
