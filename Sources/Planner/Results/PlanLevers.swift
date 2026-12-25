import Foundation
import Model

/// A lever of *Try a change* (UI.md, "Try a change"): when you stop working,
/// take-home pay until then, and spending a month in retirement.
public enum PlanLever: String, CaseIterable, Hashable, Sendable, Identifiable {
    case retirementAge
    case takeHome
    case spending

    public var id: String { rawValue }

    /// The step a drag moves in: a year of age, 50 a month of pay or spending.
    public var step: Double {
        switch self {
        case .retirementAge: 1
        case .takeHome: 50
        case .spending: 50
        }
    }
}

/// The levers' values and ranges for a plan being tried. Each starts at the
/// saved plan's own value, and moving it there again is as if it had never
/// moved, whatever else is tried. Values are `Double`, as a slider takes them.
public struct PlanLevers: Hashable, Sendable {
    /// The plan as it's saved.
    public var saved: PlanDocument
    /// The plan being tried.
    public var draft: PlanDocument
    /// The saved plan's own results.
    public var results: PlanResults?
    /// The day the plan starts from (`PlanDocument.startDate(in:today:)`):
    /// pay that ended before it is left alone.
    public var start: CalendarDate
    /// What an idea needs to be put into the plan.
    public var birthDate: CalendarDate?

    public init(saved: PlanDocument, draft: PlanDocument, results: PlanResults? = nil, start: CalendarDate,
                birthDate: CalendarDate? = nil) {
        self.saved = saved
        self.draft = draft
        self.results = results
        self.start = start
        self.birthDate = birthDate
    }

    // MARK: The saved plan's own values

    /// The plan's retirement age, or the earliest age when it asks for that.
    public var plannedRetirementAge: Int? {
        saved.retirement.age.age ?? results?.headline.targetAge ?? results?.headline.earliestAge
    }

    /// Whether the saved plan stops work as early as it can, rather than at
    /// an age of its own.
    public var plansToStopEarliest: Bool { saved.retirement.age.age == nil }

    /// Take-home pay a month in each work phase of the saved plan that
    /// hasn't ended before it starts, in its order, for those with pay.
    public var plannedTakeHome: [Decimal] { saved.takeHome(start: start) }

    /// Whether the lever can be used: the age needs results (for today's
    /// age), take-home pay a work phase with pay.
    public func isAvailable(_ lever: PlanLever) -> Bool {
        switch lever {
        case .retirementAge: plannedRetirementAge != nil
        case .takeHome: !plannedTakeHome.isEmpty
        case .spending: true
        }
    }

    // MARK: Ideas

    /// The ideas to try, each with the plan being tried with it and without
    /// it. None without a birth date.
    public var ideas: [PlanIdea.Option] {
        birthDate.map { draft.ideas(start: start, birthDate: $0) } ?? []
    }

    /// The ideas being tried: put into the plan, or taken out of one saved
    /// with them.
    public var triedIdeas: [PlanIdea.Option] {
        guard let birthDate, draft != saved else { return [] }
        let own = Set(saved.ideas(start: start, birthDate: birthDate).filter(\.isIn).map(\.idea))
        let options = ideas
        let put = options.filter { $0.isIn && !own.contains($0.idea) }
        return put + options.filter { !$0.isIn && own.contains($0.idea) }
    }

    /// The plan being tried after tapping `idea`: with it, or without it
    /// when it has it.
    public func toggling(_ idea: PlanIdea) -> PlanDocument {
        toggling([idea], in: draft)
    }

    private func toggling(_ ideas: [PlanIdea], in plan: PlanDocument) -> PlanDocument {
        guard let birthDate else { return plan }
        return ideas.reduce(plan) { plan, idea in
            guard let option = plan.ideas(start: start, birthDate: birthDate).first(where: { $0.idea == idea })
            else { return plan }
            return option.isIn ? option.without : option.with
        }
    }

    // MARK: Levers

    public func range(_ lever: PlanLever) -> ClosedRange<Double> {
        switch lever {
        case .retirementAge:
            let current = Double(results?.details.currentAge ?? max(18, (plannedRetirementAge ?? 55) - 20))
            return current...max(current + 1, Double(min(75, saved.effectiveEndAge - 1)))
        case .takeHome:
            // Half the highest pay either way, in hundreds, at least 1.000.
            // The pay itself is on a step.
            let most = plannedTakeHome.map(\.doubleValue).max() ?? 0
            let reach = max(1_000, (most / 2 / 100).rounded(.up) * 100)
            let own = planned(.takeHome)
            let steps = min(reach, (own / lever.step).rounded(.down) * lever.step)
            return own - steps...own + reach
        case .spending:
            return 0...max(5_000, (planned(.spending) * 2 / 100).rounded(.up) * 100)
        }
    }

    /// The saved plan's value: the age, and pay and spending a month. Pay is
    /// what you take home now, or first.
    public func planned(_ lever: PlanLever) -> Double {
        switch lever {
        case .retirementAge: Double(plannedRetirementAge ?? 55)
        case .takeHome: (plannedTakeHome.first ?? 0).doubleValue
        case .spending: saved.spending.retired.doubleValue / 12
        }
    }

    /// The value the lever shows: the tried plan's.
    public func value(_ lever: PlanLever) -> Double {
        switch lever {
        case .retirementAge: draft.retirement.age.age.map(Double.init) ?? planned(.retirementAge)
        case .takeHome: planned(.takeHome) + takeHomeChange.doubleValue
        case .spending: draft.spending.retired.doubleValue / 12
        }
    }

    /// Whether the lever is moved away from the saved plan's value.
    public func isChanged(_ lever: PlanLever) -> Bool {
        switch lever {
        case .retirementAge: draft.retirement.age != saved.retirement.age
        case .takeHome: takeHomeChange != 0
        case .spending: draft.spending.retired != saved.spending.retired
        }
    }

    /// The tried plan after moving `lever` to `value`, snapped to its steps.
    /// Pay moves by the same amount in every work phase, before any idea
    /// changes it. Moved back to the saved plan's value, the lever leaves
    /// the plan as it's saved.
    public func setting(_ lever: PlanLever, to value: Double) -> PlanDocument {
        var plan = draft
        switch lever {
        case .retirementAge:
            let age = Int(value.rounded())
            plan.retirement.age = age == plannedRetirementAge ? saved.retirement.age : .age(age)
        case .takeHome:
            let steps = ((value - planned(.takeHome)) / lever.step).rounded()
            plan.work = toggling(triedIdeas.map(\.idea),
                                 in: saved.changingTakeHome(by: Decimal(Int(steps * lever.step)), start: start)).work
        case .spending:
            // A month on the lever, a year in the plan; back within half a
            // step of the plan's own is the plan's own.
            let snapped = max(0, (value / lever.step).rounded() * lever.step)
            plan.spending.retired = abs(snapped - planned(.spending)) < lever.step / 2 ? saved.spending.retired
                : Decimal(Int((snapped * 12).rounded()))
        }
        return plan
    }

    /// How much more you take home a month in the tried plan, without the
    /// ideas in it.
    private var takeHomeChange: Decimal {
        guard draft.work != saved.work, let first = saved.phasesWithPay(start: start).first else { return 0 }
        // The same phase, also when it's down to nothing.
        let tried = toggling(triedIdeas.map(\.idea), in: draft).work
        guard tried.indices.contains(first), let own = saved.work[first].pay(in: start.year),
              let pay = tried[first].pay(in: start.year) else { return 0 }
        return (pay - own) / 12
    }
}

extension PlanDocument {
    /// Take-home pay a month in each work phase with pay that hasn't ended
    /// before `start`, the day the plan starts from, in the plan's order. A
    /// phase that pays nothing, such as a year off, isn't one with pay.
    public func takeHome(start: CalendarDate) -> [Decimal] {
        phasesWithPay(start: start).compactMap { work[$0].pay(in: start.year) }.map { $0 / 12 }
    }

    /// Where the work phases of ``takeHome(start:)`` are in `work`.
    fileprivate func phasesWithPay(start: CalendarDate) -> [Int] {
        work.indices.filter { work[$0].isGoing(on: start) && (work[$0].pay(in: start.year) ?? 0) > 0 }
    }

    /// The plan with `amount` a month more take-home pay, or less below
    /// zero, in each work phase that has pay and hasn't ended before
    /// `start`, the day the plan starts from. No pay goes below zero, and a
    /// phase without any, such as a year off, stays without.
    public func changingTakeHome(by amount: Decimal, start: CalendarDate) -> PlanDocument {
        guard amount != 0 else { return self }
        var plan = self
        for index in phasesWithPay(start: start) {
            guard let pay = work[index].pay(in: start.year) else { continue }
            plan.work[index].netIncome = max(0, pay + amount * 12)
            // A pay without a year stays without one.
            if let since = work[index].netIncomeYear { plan.work[index].netIncomeYear = max(since, start.year) }
        }
        return plan
    }
}

extension WorkPhase {
    /// Whether the phase hasn't ended before `start`, the day a plan starts from.
    func isGoing(on start: CalendarDate) -> Bool {
        until.date.map { $0 >= start } ?? true
    }
}
