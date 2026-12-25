import Foundation
import Model

/// Something you'll pay for or get, once or every month (PLANNER.md,
/// "Something ahead"): a boat, a dog, a small inheritance. Once, it goes into
/// a plan as an event; every month, a cost is a spending line on top of the
/// totals, and money in is other income.
public struct SomethingAhead: Hashable, Sendable {
    /// Whether it's paid once, or every month from then on.
    public enum Rhythm: Hashable, Sendable, CaseIterable {
        case once, monthly
    }

    public var name: String
    public var emoji: String?
    public var rhythm: Rhythm
    /// Whether it's money in, not something to pay for.
    public var isIncome: Bool
    /// The amount in today's money: in all, or a month.
    public var amount: Decimal
    /// The year it happens or starts in.
    public var year: Int
    /// The last year of something monthly; `nil` until the plan's end.
    public var lastYear: Int?

    public init(name: String, emoji: String? = nil, rhythm: Rhythm, isIncome: Bool = false, amount: Decimal,
                year: Int, lastYear: Int? = nil) {
        self.name = name
        self.emoji = emoji
        self.rhythm = rhythm
        self.isIncome = isIncome
        self.amount = amount
        self.year = year
        self.lastYear = lastYear
    }

    /// The years it can be in, for a plan that starts on `start`: to the
    /// one the plan ends in.
    public static func years(for plan: PlanDocument, start: CalendarDate, birthDate: CalendarDate) -> ClosedRange<Int> {
        let first = start.month == 12 ? start.year + 1 : start.year
        return first...max(first, birthDate.year + plan.effectiveEndAge - 1)
    }

    /// What it is in a plan it was put into, to take it out again.
    public enum Part: Hashable, Sendable {
        case event(PlanEvent)
        case line(PlanSpendingLine)
        case income(PlanIncome)

        /// Takes it out of `plan`. One that's gone already changes nothing.
        public func remove(from plan: inout PlanDocument) {
            switch self {
            case .event(let event):
                if let index = plan.events.lastIndex(of: event) { plan.events.remove(at: index) }
            case .line(let line):
                plan.spending.lines.removeAll { $0.id == line.id }
            case .income(let income):
                if let index = plan.income.lastIndex(of: income) { plan.income.remove(at: index) }
            }
        }
    }

    /// Puts it into `plan`, which starts on `start`, and says what it is
    /// there. A line of its own gets an ID that none of the library's
    /// categories (`settings`) has, or it would count as spending on that
    /// one. Income goes by your age, which needs the birth date in `settings`.
    @discardableResult
    public func add(to plan: inout PlanDocument, start: CalendarDate, settings: LibrarySettings) -> Part {
        let isThisYear = year <= start.year
        let last = lastYear.map { max($0, year) }
        switch rhythm {
        case .once:
            // In the year the plan starts in, its month says it's still ahead.
            let event = PlanEvent(name: name, timing: .year(year), amount: isIncome ? amount : -amount,
                                  month: isThisYear ? 12 : nil, emoji: emoji)
            plan.events.append(event)
            return .event(event)
        case .monthly where isIncome:
            // The age you turn in the year, so it starts on that birthday.
            let birthYear = settings.person?.birthDate?.year
            let income = PlanIncome(name: name, from: birthYear.map { .age(year - $0) },
                                    untilAge: birthYear.flatMap { born in last.map { $0 + 1 - born } },
                                    perYear: amount * 12)
            plan.income.append(income)
            return .income(income)
        case .monthly:
            let taken = plan.spending.lines.map(\.id.rawValue) + settings.allCategories.map(\.id.rawValue)
            let id = Slug.unique(Slug.make(from: name), among: taken)
            let from = isThisYear ? start.adding(days: 1) : CalendarDate(year: year, month: 1, day: 1) ?? start
            let line = PlanSpendingLine(id: SpendingLineID(rawValue: id), name: name, emoji: emoji,
                                        working: amount * 12, retired: amount * 12, from: from,
                                        until: last.flatMap { CalendarDate(year: $0, month: 12, day: 31) })
            plan.spending.lines.append(line)
            return .line(line)
        }
    }
}
