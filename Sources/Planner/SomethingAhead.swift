import Foundation
import Model

/// Something you'll pay for, once or every month (PLANNER.md, "Something
/// ahead"): a boat, a dog, music lessons. It goes into a plan as an event,
/// or as a spending line on top of the totals.
public struct SomethingAhead: Hashable, Sendable {
    /// Whether it's paid once, or every month from then on.
    public enum Rhythm: Hashable, Sendable, CaseIterable {
        case once, monthly
    }

    public var name: String
    public var emoji: String?
    public var rhythm: Rhythm
    /// What it costs in today's money: in all, or a month.
    public var amount: Decimal
    /// The year it happens or starts in.
    public var year: Int

    public init(name: String, emoji: String? = nil, rhythm: Rhythm, amount: Decimal, year: Int) {
        self.name = name
        self.emoji = emoji
        self.rhythm = rhythm
        self.amount = amount
        self.year = year
    }

    /// The years it can be in, for a plan that starts on `start`: to the
    /// one the plan ends in.
    public static func years(for plan: PlanDocument, start: CalendarDate, birthDate: CalendarDate) -> ClosedRange<Int> {
        let first = start.month == 12 ? start.year + 1 : start.year
        return first...max(first, birthDate.year + plan.effectiveEndAge - 1)
    }

    /// Puts it into `plan`, which starts on `start`. A line of its own gets
    /// an ID that none of the library's categories (`settings`) has, or it
    /// would count as spending on that one.
    public func add(to plan: inout PlanDocument, start: CalendarDate, settings: LibrarySettings) {
        let isThisYear = year <= start.year
        switch rhythm {
        case .once:
            // In the year the plan starts in, its month says it's still ahead.
            plan.events.append(PlanEvent(name: name, timing: .year(year), amount: -amount,
                                         month: isThisYear ? 12 : nil, emoji: emoji))
        case .monthly:
            let taken = plan.spending.lines.map(\.id.rawValue) + settings.allCategories.map(\.id.rawValue)
            let id = Slug.unique(Slug.make(from: name), among: taken)
            let from = isThisYear ? start.adding(days: 1) : CalendarDate(year: year, month: 1, day: 1) ?? start
            plan.spending.lines.append(PlanSpendingLine(id: SpendingLineID(rawValue: id), name: name, emoji: emoji,
                                                        working: amount * 12, retired: amount * 12, from: from))
        }
    }
}
