import Foundation
import Model

/// A change to a life that many people wonder about (PLANNER.md, "What
/// if"), with amounts in proportion to the plan. Each can be put into a plan
/// and taken out again, also after the plan was saved with it.
public enum PlanIdea: String, CaseIterable, Hashable, Sendable, Identifiable {
    case shorterWeek, child, yearOff, room, betterPay, inheritance

    public var id: Self { self }

    /// Its name in the plan: the event's, the line's or the income's, and
    /// what the work phases it changes are called after their own name.
    public var name: String {
        switch self {
        case .shorterWeek: "Four-day week"
        case .child: "Another child"
        case .yearOff: "A year off"
        case .room: "Rent out a room"
        case .betterPay: "A better-paid job"
        case .inheritance: "An inheritance"
        }
    }

    public var emoji: String {
        switch self {
        case .shorterWeek: "🌤️"
        case .child: "🍼"
        case .yearOff: "🏝️"
        case .room: "🛏️"
        case .betterPay: "📬"
        case .inheritance: "✉️"
        }
    }

    /// What it changes in a plan.
    public enum Change: Hashable, Sendable {
        /// The pay from the start of a year, as a fraction more or less.
        case pay(Decimal, from: Int)
        /// No pay in a year.
        case noPay(in: Int)
        /// Something to pay for a month, until a year or the plan's end.
        case cost(Decimal, until: Int?)
        /// Money in a month, until a year or the plan's end.
        case income(Decimal, until: Int?)
        /// An amount once, in a year.
        case once(Decimal, in: Int)
    }

    /// The idea for one plan: the plan with it and without it.
    public struct Option: Hashable, Sendable, Identifiable {
        public var idea: PlanIdea
        /// What it changes. For one that's in the plan, as the plan has it.
        public var change: Change
        /// Whether the plan has it.
        public var isIn: Bool
        public var with: PlanDocument
        public var without: PlanDocument

        public var id: PlanIdea { idea }
    }
}

extension PlanDocument {
    /// The ideas that fit the plan, and those it already has. One about pay
    /// needs work to come, and another child is offered until 50. `start` is
    /// the day the plan starts from.
    public func ideas(start: CalendarDate, birthDate: CalendarDate) -> [PlanIdea.Option] {
        PlanIdea.allCases.compactMap { idea in
            let maker = IdeaMaker(idea: idea, start: start, birthDate: birthDate)
            if let without = maker.removed(from: self), let change = maker.change(in: self) {
                return PlanIdea.Option(idea: idea, change: change, isIn: true, with: self, without: without)
            }
            guard let with = maker.added(to: self), let change = maker.change(in: with) else { return nil }
            return PlanIdea.Option(idea: idea, change: change, isIn: false, with: with, without: self)
        }
    }
}

/// Puts one idea into a plan, and finds and removes it there.
private struct IdeaMaker {
    let idea: PlanIdea
    let start: CalendarDate
    let birthDate: CalendarDate

    /// What pay is multiplied by from ``PlanIdea/betterPay`` and ``PlanIdea/shorterWeek`` on.
    private var factor: Decimal { idea == .betterPay ? Decimal(11) / 10 : Decimal(8) / 10 }

    private func newYear(_ years: Int) -> CalendarDate {
        CalendarDate(year: start.year + years, month: 1, day: 1) ?? start
    }

    /// The first day the idea counts from, for the ones that change pay.
    private var firstDay: CalendarDate {
        switch idea {
        case .betterPay: newYear(1)
        case .yearOff: newYear(5)
        default: newYear(2)
        }
    }

    // MARK: Adding

    func added(to plan: PlanDocument) -> PlanDocument? {
        var plan = plan
        let spending = plan.spending.working
        switch idea {
        case .shorterWeek, .betterPay:
            guard changePay(&plan) else { return nil }
        case .yearOff:
            guard takeYearOff(&plan) else { return nil }
        case .child:
            guard spending > 0, birthDate.wholeYears(to: start) < 50 else { return nil }
            let year = rounded(spending * 15 / 1200) * 12
            plan.spending.lines.append(PlanSpendingLine(
                id: Self.childLine, name: idea.name, emoji: idea.emoji, group: "children", working: year,
                retired: year, from: newYear(2), until: newYear(20).adding(days: -1)))
        case .room:
            guard spending > 0 else { return nil }
            let age = birthDate.wholeYears(to: start)
            plan.income.append(PlanIncome(name: idea.name, from: .age(age),
                                          untilAge: min(age + 15, plan.effectiveEndAge),
                                          perYear: rounded(spending * 15 / 1200) * 12))
        case .inheritance:
            guard spending > 0 else { return nil }
            plan.events.append(PlanEvent(name: idea.name, timing: .year(start.year + 10), amount: rounded(spending * 2),
                                         emoji: idea.emoji))
        }
        return plan
    }

    private static let childLine: SpendingLineID = "another-child"

    /// To one significant figure, or two below 20: an example to change.
    private func rounded(_ amount: Decimal) -> Decimal {
        let value = amount.doubleValue
        guard value >= 10, value < 1e15 else { return max(1, amount.rounded(scale: 0)) }
        var step = pow(10, log10(value).rounded(.down))
        if value / step < 2 { step /= 10 }
        return Decimal(Int((value / step).rounded())) * Decimal(Int(step))
    }

    // MARK: Pay

    /// The name of a phase with the idea: the idea's after its own.
    private func marked(_ name: String?) -> String {
        name.map { "\($0), \(idea.name)" } ?? idea.name
    }

    private func parts(_ name: String?) -> [String] { name?.components(separatedBy: ", ") ?? [] }

    private func isMarked(_ phase: WorkPhase) -> Bool { parts(phase.name).contains(idea.name) }

    private func unmarked(_ name: String?) -> String? {
        let rest = parts(name).filter { $0 != idea.name }
        return rest.isEmpty ? nil : rest.joined(separator: ", ")
    }

    /// Splits the phase that runs on `day` there, so another starts on it
    /// with the pay it has by then.
    private func split(_ work: inout [WorkPhase], at day: CalendarDate) {
        guard let index = work.firstIndex(where: { $0.from < day && $0.runs(on: day) }) else { return }
        var later = work[index]
        later.netIncome = pay(later, in: day.year)
        later.from = day
        work[index].until = .date(day.adding(days: -1))
        work.insert(later, at: index + 1)
    }

    /// The pay of `phase` in `year`. One without a year is what the plan
    /// starts with.
    private func pay(_ phase: WorkPhase, in year: Int) -> Decimal? {
        var phase = phase
        phase.netIncomeYear = phase.netIncomeYear ?? start.year
        return phase.pay(in: year)
    }

    private func changePay(_ plan: inout PlanDocument) -> Bool {
        split(&plan.work, at: firstDay)
        var changed = false
        for index in plan.work.indices where plan.work[index].from >= firstDay {
            guard let pay = plan.work[index].netIncome, pay > 0 else { continue }
            plan.work[index].netIncome = pay * factor
            plan.work[index].name = marked(plan.work[index].name)
            changed = true
        }
        return changed
    }

    private func takeYearOff(_ plan: inout PlanDocument) -> Bool {
        let back = CalendarDate(year: firstDay.year + 1, month: 1, day: 1) ?? firstDay
        // Work that starts with the year isn't paused for it: only work that
        // ran before it says what the year pays without the idea.
        guard !plan.work.contains(where: { $0.from == firstDay }) else { return false }
        split(&plan.work, at: firstDay)
        split(&plan.work, at: back)
        // Work that starts or ends within the year isn't a year off.
        guard let index = plan.work.firstIndex(where: { $0.from == firstDay }),
              plan.work[index].until == .date(back.adding(days: -1)),
              let pay = plan.work[index].netIncome, pay > 0 else { return false }
        plan.work[index] = WorkPhase(name: idea.name, from: firstDay, until: .date(back.adding(days: -1)), netIncome: 0)
        return true
    }

    // MARK: Removing

    /// The plan without the idea; `nil` when it hasn't got it.
    func removed(from plan: PlanDocument) -> PlanDocument? {
        var without = plan
        switch idea {
        case .shorterWeek, .betterPay:
            let first = plan.work.filter(isMarked).map(\.from).min()
            for index in plan.work.indices where isMarked(plan.work[index]) {
                without.work[index].netIncome = plan.work[index].netIncome.map { $0 / factor }
                without.work[index].name = unmarked(plan.work[index].name)
            }
            join(&without.work, on: Set([first].compactMap { $0 }))
        case .yearOff:
            let off = plan.work.filter(isMarked)
            for phase in off {
                without.work.removeAll { $0 == phase }
                // The work before it goes on until the day it ended.
                if let index = without.work.firstIndex(where: { $0.until == .date(phase.from.adding(days: -1)) }) {
                    without.work[index].until = phase.until
                }
            }
            join(&without.work, on: Set(off.flatMap { [$0.from, $0.until.date?.adding(days: 1)].compactMap { $0 } }))
        case .child: without.spending.lines.removeAll { $0.id == Self.childLine }
        case .room: without.income.removeAll { $0.name == idea.name }
        case .inheritance: without.events.removeAll { $0.name == idea.name }
        }
        return without == plan ? nil : without
    }

    /// Makes one phase again of two that differ only in the days they run,
    /// where the idea divided them: the second starts on one of `days`. Two
    /// that the plan had apart stay apart, unless they meet on such a day:
    /// as one phase they pay the same.
    private func join(_ work: inout [WorkPhase], on days: Set<CalendarDate>) {
        var index = 0
        while index < work.count {
            let phase = work[index]
            guard let end = phase.until.date, days.contains(end.adding(days: 1)),
                  let next = work.firstIndex(where: { $0.from == end.adding(days: 1) && continues(phase, with: $0) })
            else {
                index += 1
                continue
            }
            work[index].until = work[next].until
            work.remove(at: next)
            if next < index { index -= 1 }
        }
    }

    /// Whether `next` is the same work as `phase`, with the pay it has
    /// grown to by then, to the cent twice rounded. The pay of one without
    /// a year is what the plan started with when it was split, which may
    /// have been a year or more ago.
    private func continues(_ phase: WorkPhase, with next: WorkPhase) -> Bool {
        guard phase.name == next.name, phase.realGrowth == next.realGrowth,
              phase.netIncomeYear == next.netIncomeYear, let later = next.netIncome else { return false }
        let years = phase.netIncomeYear.map { $0...$0 } ?? min(phase.from.year, start.year)...start.year
        return years.contains { year in
            var phase = phase
            phase.netIncomeYear = year
            return phase.pay(in: next.from.year).map { abs($0 - later) <= Decimal(5) / 100 } ?? false
        }
    }

    // MARK: What it changes

    /// What the idea changes in a plan that has it.
    func change(in plan: PlanDocument) -> PlanIdea.Change? {
        switch idea {
        case .shorterWeek, .betterPay:
            plan.work.filter(isMarked).map(\.from.year).min().map { .pay(factor - 1, from: $0) }
        case .yearOff:
            plan.work.first(where: isMarked).map { .noPay(in: $0.from.year) }
        case .child:
            plan.spending.lines.first { $0.id == Self.childLine }.map {
                .cost($0.working / 12, until: $0.until?.adding(days: 1).year)
            }
        case .room:
            plan.income.first { $0.name == idea.name }.flatMap { income in
                income.perYear.map { .income($0 / 12, until: income.untilAge.map { birthDate.year + $0 }) }
            }
        case .inheritance:
            plan.events.first { $0.name == idea.name }.map { event in
                switch event.timing {
                case .year(let year): .once(event.amount, in: year)
                case .age(let age): .once(event.amount, in: birthDate.year + age)
                }
            }
        }
    }
}
