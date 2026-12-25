import Foundation
import Model
import Planner

/// The day you could stop as Budget and the pages behind Ahead show it: with
/// the change being tried, else the plan's latest.
struct StopDayShown: Equatable {
    /// `nil` before the plan has an answer.
    var day: StopDay?
    /// The earliest age, for an answer recorded without a day.
    var age: Int?
    /// Whether a newer day is being worked out.
    var isWorking = false

    init(day: StopDay? = nil, age: Int? = nil, isWorking: Bool = false) {
        self.day = day
        self.age = age
        self.isWorking = isWorking
    }

    @MainActor
    static func of(_ plan: PlanID, trials: TrialStore, plans: PlanStore) -> StopDayShown {
        var shown = saved(plan, trials: trials, plans: plans)
        if trials.trial?.saved.id == plan {
            if let effect = trials.outcome.effect { shown = StopDayShown(day: effect.after, isWorking: false) }
            if case .working = trials.outcome { shown.isWorking = true }
        }
        return shown
    }

    /// The saved plan's day, whatever is being tried.
    @MainActor
    static func saved(_ plan: PlanID, trials: TrialStore, plans: PlanStore) -> StopDayShown {
        // A plan being calculated again to say the same isn't news.
        if let known = trials.day(of: plan) { return StopDayShown(day: known) }
        let isWorking = plans.isRunning(plan)
        guard let answer = plans.latestAnswer(of: plan)?.answer else { return StopDayShown(isWorking: isWorking) }
        return StopDayShown(answer, isWorking: isWorking)
    }

    /// A plan's answer. One recorded before answers had a day has its age alone.
    init(_ answer: RetirementAnswer, isWorking: Bool = false) {
        self.init(day: StopDay(answer), age: answer.earliestAge, isWorking: isWorking)
    }

    /// "21 March 2044", "Today", "No date yet", or "At 55" without a day.
    func title(locale: Locale = .current) -> String? {
        switch day {
        case .monday(let date): AmountFormat.longDate(date, locale: locale)
        case .now: "Today"
        case .never: "No date yet"
        case nil: age.map { "At \($0)" }
        }
    }
}

extension PlanDocument {
    /// The day work stops in the plan: the first Monday at the age it has
    /// set, else `earliest`, its answer's own.
    func stop(earliest: StopDay?, start: CalendarDate, birthDate: CalendarDate) -> CalendarDate? {
        guard !planRetiresEarliest, let age = retirement.age.age else { return earliest?.date(orNow: start) }
        return birthDate.adding(years: age) <= start ? start
            : Planner.monday(atAge: age, birthDate: birthDate, start: start)
    }
}

extension StopDay {
    /// The day, `now` for a plan that can stop already; `nil` without one.
    func date(orNow now: CalendarDate) -> CalendarDate? {
        switch self {
        case .now: now
        case .monday(let date): date
        case .never: nil
        }
    }
}
