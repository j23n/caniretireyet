import Foundation
import Model

/// Everything about the years that depends on the retirement age but not on
/// markets: income, spending, contributions, when locked money opens and
/// the target mix in force. Built once per retirement age; every run at that
/// age reads it. Amounts are for the simulated part of each year.
struct AgeSchedule: Sendable {
    /// One contribution in a year.
    struct Contribution: Sendable {
        let bucket: Int
        let amount: Double
        /// Whether it's paid on top of take-home pay: it goes into its
        /// account without passing through the year's cash.
        var onTopOfPay = false
    }

    let retirementAge: Int
    /// The day work stops.
    let retirementDate: CalendarDate
    /// Per year: income from work, pensions and other income, by item, and
    /// the contributions paid on top of take-home pay, as work income.
    let income: [[IncomeItem]]
    /// Per year: the total of work, pensions and other income, the money
    /// that reaches the year's cash: without the contributions paid on top
    /// of pay, which go straight into their accounts.
    let regularIncome: [Double]
    /// Per year: the spending no phase factor or flexible level moves: the
    /// plan's while working, for the working days, and the spending lines
    /// with dates, before and after work stops.
    let fixedSpending: [Double]
    /// Per year: the plan's retirement spending at 100% is multiplied by
    /// this: the retired share of the year times the phase factor.
    let retiredUnit: [Double]
    /// Per year: whether work has stopped before the simulated part starts.
    let fullyRetired: [Bool]
    /// Per year: the share of the simulated part spent working.
    let workingShare: [Double]
    let contributions: [[Contribution]]
    /// Per year: the buckets that join the money you can draw during it, on
    /// the birthday at their age.
    let opens: [[Int]]
    /// Per year: the share of its simulated part from that birthday on, 1
    /// when it's the first simulated day: what ``opens`` can pay for.
    let openShare: [Double]
    /// Per year: the target mix of the money you can draw, as shares by class.
    let accessibleMix: [[Double]]
    /// Per year: the indices into ``PlanModel/events`` of the year's events.
    let events: [[Int]]

    /// Stopping work on the birthday at `age`.
    init(model: PlanModel, age: Int) {
        self.init(model: model, age: age, retiring: model.retirementDate(forAge: age))
    }

    /// Stopping work on any day. Its age is the one reached in that calendar
    /// year, since a target mix that changes at retirement does so in the
    /// year work stops.
    init(model: PlanModel, retiring: CalendarDate) {
        let day = max(model.startDate, retiring)
        self.init(model: model, age: day.year - model.birthYear, retiring: day)
    }

    private init(model: PlanModel, age: Int, retiring: CalendarDate) {
        retirementAge = age
        retirementDate = retiring
        let classes = model.portfolio.classes
        let fallbackMix = model.portfolio.accessibleShares
            ?? Self.shares(of: model.portfolio.buckets.reduce(into: Array(repeating: 0.0, count: classes.count)) {
                for c in classes.indices { $0[c] += $1.values[c] }
            })
            ?? classes.map { $0 == .cash ? 1 : 0 }

        var income: [[IncomeItem]] = []
        var regular: [Double] = []
        var fixed: [Double] = []
        var retired: [Double] = []
        var fully: [Bool] = []
        var workingShare: [Double] = []
        var contributions: [[Contribution]] = []
        var opens: [[Int]] = []
        var openShare: [Double] = []
        var mixes: [[Double]] = []
        var events: [[Int]] = []
        let dayBefore = retiring.adding(days: -1)
        /// The days of `frame`'s simulated part, through `until`, on which
        /// a work phase is in force. Phases don't overlap.
        func workDays(in frame: YearFrame, until: CalendarDate) -> Int {
            model.work.reduce(0) { days, phase in
                days + frame.simulatedDays(from: phase.from, until: min(phase.lastDay(retiring: retiring), until))
            }
        }

        for frame in model.frames {
            var items: [IncomeItem] = []
            for phase in model.work {
                let share = frame.share(from: phase.from, until: phase.lastDay(retiring: retiring))
                guard share > 0 else { continue }
                items.append(IncomeItem(kind: .work, id: phase.id, label: phase.label,
                                        amount: phase.net * phase.growth(in: frame.year) * share))
            }
            for pension in model.pensions {
                let share = frame.share(from: model.birthDate.adding(years: pension.fromAge), until: frame.lastDay)
                guard share > 0, pension.perYear > 0 else { continue }
                items.append(IncomeItem(kind: .pension, id: pension.id, label: pension.name,
                                        amount: pension.perYear * share))
            }
            for other in model.income {
                let share = frame.share(from: other.firstDay(birthDate: model.birthDate, retiring: retiring),
                                        until: other.lastDay(birthDate: model.birthDate) ?? frame.lastDay)
                guard share > 0, other.perYear > 0 else { continue }
                items.append(IncomeItem(kind: .other, id: other.id, label: other.name, amount: other.perYear * share))
            }
            regular.append(items.reduce(0) { $0 + $1.amount })

            let workShare = frame.share(from: frame.simulatedFrom, until: dayBefore)
            let retiredShare = frame.share(from: retiring, until: frame.lastDay)
            fixed.append(model.spending.dated.reduce(model.spending.working * workShare) {
                $0 + $1.amount(in: frame, retiring: retiring)
            })
            // A spending phase starts on the birthday at its age.
            let birthday = model.birthDate.adding(years: frame.age)
            let younger = frame.share(from: retiring, until: birthday.adding(days: -1))
            retired.append(younger * model.spending.factor(atAge: frame.age - 1)
                + (retiredShare - younger) * model.spending.factor(atAge: frame.age))
            fully.append(retiring <= frame.simulatedFrom)
            workingShare.append(frame.fraction > 0 ? min(1, workShare / frame.fraction) : 0)

            var paid: [Contribution] = []
            for contribution in model.contributions {
                var amount = 0.0
                // One on top of pay is paid with the pay: on the days a work phase is in force.
                if let oneOff = contribution.oneOff {
                    if oneOff.year == frame.year,
                       !contribution.onTopOfPay || workDays(in: frame, until: dayBefore) > 0 {
                        amount = oneOff.amount
                    }
                } else {
                    let until = min(contribution.until ?? dayBefore, dayBefore)
                    amount = contribution.onTopOfPay
                        ? contribution.perYear * Double(workDays(in: frame, until: until)) / Double(frame.daysInYear)
                        : contribution.perYear * frame.share(from: frame.simulatedFrom, until: until)
                }
                guard amount > 0 else { continue }
                paid.append(Contribution(bucket: contribution.bucket, amount: amount,
                                         onTopOfPay: contribution.onTopOfPay))
                // Pay that never reaches the bank account is income all the same.
                if contribution.onTopOfPay {
                    items.append(IncomeItem(kind: .work, id: contribution.id, label: contribution.label,
                                            amount: amount))
                }
            }
            contributions.append(paid)
            income.append(items)

            // Locked money opens on the birthday at its age, which this year's is or isn't.
            opens.append(model.portfolio.buckets.indices.dropFirst().filter { b in
                guard let age = model.portfolio.buckets[b].opensAtAge else { return false }
                return age == frame.age || (frame.index == 0 && age < frame.age)
            })
            openShare.append(frame.fraction > 0
                ? min(1, frame.share(from: birthday, until: frame.lastDay) / frame.fraction) : 1)

            let target = model.plan.portfolio.targetMix(atAge: frame.age, retiringAt: age)
                .flatMap { Portfolio.shares($0) }
                .map { mix in classes.map { mix[$0] ?? 0 } }
            mixes.append(target ?? fallbackMix)
            events.append(model.events.indices.filter { model.events[$0].year == frame.year })
        }
        self.income = income
        regularIncome = regular
        fixedSpending = fixed
        retiredUnit = retired
        fullyRetired = fully
        self.workingShare = workingShare
        self.contributions = contributions
        self.opens = opens
        self.openShare = openShare
        accessibleMix = mixes
        self.events = events
    }

    /// The years with retirement spending.
    var retirementYears: Int { retiredUnit.filter { $0 > 0 }.count }

    /// Whether every year leaves at least as much cash as `other`'s at
    /// `spending` a year in retirement, into the same mix, and puts at least
    /// as much into each account. The same markets then never leave less.
    func isNeverWorse(than other: AgeSchedule, spending: Double) -> Bool {
        guard accessibleMix == other.accessibleMix else { return false }
        func cash(_ schedule: AgeSchedule, _ t: Int) -> Double {
            schedule.regularIncome[t] - schedule.fixedSpending[t] - schedule.retiredUnit[t] * spending
                - schedule.contributions[t].reduce(0) { $1.onTopOfPay ? $0 : $0 + $1.amount }
        }
        func paid(_ schedule: AgeSchedule, _ t: Int) -> [Int: Double] {
            schedule.contributions[t].reduce(into: [:]) { $0[$1.bucket, default: 0] += $1.amount }
        }
        return regularIncome.indices.allSatisfy { t in
            let mine = paid(self, t)
            return cash(self, t) >= cash(other, t) - 1e-6
                && paid(other, t).allSatisfy { mine[$0.key, default: 0] >= $0.value - 1e-6 }
        }
    }

    /// `values` as shares summing to 1, or `nil` when they sum to nothing.
    static func shares(of values: [Double]) -> [Double]? {
        let total = values.reduce(0) { $0 + max(0, $1) }
        guard total > 0 else { return nil }
        return values.map { max(0, $0) / total }
    }
}
