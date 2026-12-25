import Foundation
import Model
import Tracker

/// A month of a plan's life: what's spent on what, and who pays for it
/// (PLANNER.md, "A life in three parts"). In today's money.
public struct LifeMonth: Hashable, Sendable {
    /// A group's part of the month's spending.
    public struct Group: Hashable, Sendable, Identifiable {
        public var group: CategoryID
        public var amount: Decimal

        public var id: CategoryID { group }
    }

    /// Who pays for a part of it.
    public enum Source: Hashable, Sendable, CaseIterable {
        case pay, pensions, income, savings
    }

    public var date: CalendarDate
    /// Whether it's before the day you stop.
    public var isWorking: Bool
    /// The groups with something to spend, the largest first.
    public var groups: [Group]
    /// What no line of the plan says it's for.
    public var rest: Decimal
    /// All that's spent.
    public var spending: Decimal
    /// Take-home pay.
    public var pay: Decimal
    public var pensions: Decimal
    /// Other income.
    public var income: Decimal

    /// Everything that's paid to you.
    public var comesIn: Decimal { pay + pensions + income }
    /// What's left over to put away; below zero, what your money adds.
    public var kept: Decimal { comesIn - spending }

    /// Who pays for the spending, and how much of it: what's paid to you
    /// first, up to all of it, then your money. Leaves out who pays nothing.
    public var paidBy: [(source: Source, amount: Decimal)] {
        var left = max(0, spending)
        return [(Source.pay, pay), (.pensions, pensions), (.income, income), (.savings, left)].compactMap {
            let part = min(left, $0.1)
            left -= max(0, part)
            return part > 0 ? (source: $0.0, amount: part) : nil
        }
    }
}

/// A plan's life in three parts, by who pays for it: work, your own money
/// from the day you stop, and pensions from the first one on. Each with what
/// happens in it.
public struct PlanLife: Hashable, Sendable {
    public enum Payer: Hashable, Sendable, CaseIterable {
        case work, savings, pensions
    }

    public struct Stage: Hashable, Sendable, Identifiable {
        public var payer: Payer
        public var from: CalendarDate
        /// The day the next one starts, or the plan ends.
        public var until: CalendarDate
        /// A month as it starts.
        public var month: LifeMonth
        /// What happens in it, by date.
        public var events: [Event]

        public var id: Payer { payer }
        /// Its length to the nearest year.
        public var years: Int { Int((Double(from.days(to: until)) / 365.25).rounded()) }
    }

    /// Something that happens on the way.
    public struct Event: Hashable, Sendable, Identifiable {
        public enum Kind: Hashable, Sendable {
            /// An amount once: money in, or a cost below zero.
            case once(Decimal)
            /// A cost starts or ends, an amount a month.
            case costStarts(Decimal), costEnds(Decimal)
            /// Work starts with a pay a month, or ends.
            case workStarts(Decimal), workEnds(Decimal)
            /// Other income starts or ends, an amount a month.
            case incomeStarts(Decimal), incomeEnds(Decimal)
            /// Another pension is paid, an amount a month.
            case pensionStarts(Decimal)
            /// Spending goes to a share of what the plan spends in retirement.
            case spendingChanges(Decimal)
            /// An account can be drawn, with what it holds today.
            case accountOpens(Decimal)
        }

        public var kind: Kind
        /// Its name; `nil` for a change of all spending.
        public var name: String?
        /// The emoji the plan gives it.
        public var emoji: String?
        public var date: CalendarDate
        /// The age reached in its year.
        public var age: Int
        /// How likely it is, below 1 for an event that may not happen.
        public var chance: Decimal = 1
        /// Its place in the plan.
        public var id: String
    }

    /// The parts there are, in order: none that would last no time.
    public var stages: [Stage]
    /// The day you stop.
    public var stop: CalendarDate
}

extension PlanDocument {
    /// What a month on `date` costs and who pays, when you stop on `stop`.
    /// `start` is the day the plan starts from.
    public func lifeMonth(on date: CalendarDate, stop: CalendarDate, start: CalendarDate,
                          birthDate: CalendarDate) -> LifeMonth {
        let isWorking = date < stop
        let stage: PlanSpending.Stage = isWorking ? .working : .retired
        let factor = isWorking ? 1 : spending.factor(atAge: birthDate.wholeYears(to: date))
        var groups: [CategoryID: Decimal] = [:]
        var total = spending[stage] * factor
        for line in spending.lines where line.isInForce(on: date) {
            groups[line.effectiveGroup, default: 0] += line[stage] * (line.isDated ? 1 : factor)
            if line.isDated { total += line[stage] }
        }
        func age(_ years: Int) -> CalendarDate { birthDate.adding(years: years) }
        let paid = income.filter { income in
            let from = income.from.map { $0.age.map(age) ?? stop }
            return from.map { $0 <= date } ?? false && income.untilAge.map { age($0) > date } ?? true
        }
        func month(_ yearly: Decimal) -> Decimal { (yearly / 12).rounded(scale: 2) }
        let phase = work.last { isWorking && $0.runs(on: date) }
        return LifeMonth(
            date: date, isWorking: isWorking,
            groups: groups.map { LifeMonth.Group(group: $0.key, amount: month($0.value)) }.filter { $0.amount > 0 }
                .sorted { ($1.amount, $0.group) < ($0.amount, $1.group) },
            rest: month(spending.rest(stage) * factor), spending: month(total),
            pay: month(phase.flatMap { pay(of: $0, on: date, start: start) } ?? 0),
            pensions: month(pensions.filter { $0.fromAge.map { age($0) <= date } ?? false }
                .reduce(0) { $0 + ($1.perYear ?? 0) }),
            income: month(paid.reduce(0) { $0 + ($1.perYear ?? 0) }))
    }

    /// The yearly pay of `phase` on `date`. One without a year is what the plan starts with.
    func pay(of phase: WorkPhase, on date: CalendarDate, start: CalendarDate) -> Decimal? {
        var phase = phase
        phase.netIncomeYear = phase.netIncomeYear ?? start.year
        return phase.pay(in: date.year)
    }
}

extension PlanLife {
    /// The life of `plan` when you stop on `stop`, for a person born on
    /// `birthDate`. Accounts are named and valued as `library` has them.
    public init(plan: PlanDocument, library: Library, valuator: Valuator, stop: CalendarDate,
                birthDate: CalendarDate, today: CalendarDate? = nil) {
        let start = plan.startDate(in: library, today: today)
        let stop = max(start, stop), end = birthDate.adding(years: plan.effectiveEndAge)
        let pension = plan.pensions.filter { ($0.perYear ?? 0) > 0 }.compactMap(\.fromAge).min()
            .map { max(stop, birthDate.adding(years: $0)) } ?? end
        let events = LifeEvents(plan: plan, library: library, valuator: valuator, start: start, stop: stop, end: end,
                                birthDate: birthDate).all()
        let parts: [(Payer, CalendarDate, CalendarDate)] = [
            (.work, start, min(stop, end)), (.savings, stop, min(pension, end)), (.pensions, pension, end),
        ]
        stages = parts.filter { $0.1 < $0.2 }.map { payer, from, until in
            Stage(payer: payer, from: from, until: until,
                  month: plan.lifeMonth(on: from, stop: stop, start: start, birthDate: birthDate),
                  events: events.filter { $0.date >= from && $0.date < until })
        }
        self.stop = stop
    }
}

/// Finds what happens after the start of a plan, by date.
private struct LifeEvents {
    let plan: PlanDocument
    let library: Library
    let valuator: Valuator
    let start: CalendarDate
    let stop: CalendarDate
    let end: CalendarDate
    let birthDate: CalendarDate

    func all() -> [PlanLife.Event] {
        (once + costs + work + incomes + pensions + phases + accounts)
            .filter { $0.date > start && $0.date < end }
            .sorted { ($0.date, $0.id) < ($1.date, $1.id) }
    }

    private func birthday(_ age: Int) -> CalendarDate { birthDate.adding(years: age) }

    private func event(_ kind: PlanLife.Event.Kind, _ name: String?, emoji: String? = nil, on date: CalendarDate,
                       id: String) -> PlanLife.Event {
        PlanLife.Event(kind: kind, name: name, emoji: emoji, date: date, age: date.year - birthDate.year, id: id)
    }

    private var once: [PlanLife.Event] {
        plan.events.enumerated().map { index, event in
            let date = event.day(start: start, birthDate: birthDate)
            var found = self.event(.once(event.amount), event.name, emoji: event.emoji, on: date, id: "event-\(index)")
            found.chance = event.effectiveProbability
            return found
        }
    }

    private var costs: [PlanLife.Event] {
        plan.spending.lines.filter(\.isDated).flatMap { line in
            let category = library.settings.category(line.effectiveGroup, in: plan.spending)
            let name = line.name ?? category.name, emoji = line.emoji ?? category.emoji
            func amount(_ date: CalendarDate) -> Decimal { line[date < stop ? .working : .retired] / 12 }
            let id = "line-\(line.id)"
            return [
                line.from.map { event(.costStarts(amount($0)), name, emoji: emoji, on: $0, id: "\(id)-from") },
                line.until.map {
                    event(.costEnds(amount($0)), name, emoji: emoji, on: $0.adding(days: 1), id: "\(id)-until")
                },
            ].compactMap { $0 }
        }
    }

    /// Phases that start before the day you stop, and those that end with no other after them.
    private var work: [PlanLife.Event] {
        plan.work.indices.flatMap { index in
            let phase = plan.work[index], name = plan.workName(index)
            var events: [PlanLife.Event] = []
            if phase.from < stop {
                events.append(event(.workStarts((phase.netIncome ?? 0) / 12), name, on: phase.from,
                                    id: "work-\(index)-from"))
            }
            if let next = phase.until.date?.adding(days: 1), next < stop,
               !plan.work.contains(where: { $0.runs(on: next) }) {
                let pay = plan.pay(of: phase, on: next, start: start) ?? 0
                events.append(event(.workEnds(pay / 12), name, on: next,
                                    id: "work-\(index)-until"))
            }
            return events
        }
    }

    private var incomes: [PlanLife.Event] {
        plan.income.enumerated().flatMap { index, income in
            let name = plan.incomeName(index), amount = (income.perYear ?? 0) / 12
            let from = income.from.map { $0.age.map(birthday) ?? stop }
            return [
                from.map { event(.incomeStarts(amount), name, on: $0, id: "income-\(index)-from") },
                income.untilAge.map { event(.incomeEnds(amount), name, on: birthday($0), id: "income-\(index)-until") },
            ].compactMap { $0 }
        }
    }

    private var pensions: [PlanLife.Event] {
        plan.pensions.enumerated().compactMap { index, pension in
            guard let age = pension.fromAge, let yearly = pension.perYear, yearly > 0 else { return nil }
            return event(.pensionStarts(yearly / 12), plan.pensionName(index), on: birthday(age),
                         id: "pension-\(index)")
        }
    }

    /// Later phases of spending, once you've stopped.
    private var phases: [PlanLife.Event] {
        plan.spending.phases.filter { birthday($0.fromAge) > stop }.map {
            event(.spendingChanges($0.factor), nil, on: birthday($0.fromAge), id: "phase-\($0.fromAge)")
        }
    }

    private var accounts: [PlanLife.Event] {
        let excluded = Set(plan.portfolio.exclude)
        return library.accounts.values.compactMap { account in
            guard let age = account.availableFromAge, account.includedInPlan, !excluded.contains(account.id),
                  account.isOpen(on: start),
                  let value = valuator.value(of: account.id, on: start)?.knownValue, value > 0
            else { return nil }
            return event(.accountOpens(value), account.name, on: birthday(age), id: "account-\(account.id)")
        }
    }
}

extension PlanEvent {
    /// About when it happens. A year without a month is its middle, or in
    /// the plan's first year its end, since the plan still counts it.
    func day(start: CalendarDate, birthDate: CalendarDate) -> CalendarDate {
        switch timing {
        case .age(let age): return birthDate.adding(years: age)
        case .year(let year):
            let month = month ?? (year == start.year ? 12 : 6)
            return (YearMonth(year: year, month: month) ?? start.yearMonth).lastDay
        }
    }
}
