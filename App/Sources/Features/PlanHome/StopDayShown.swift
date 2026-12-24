import Foundation
import Model
import Planner

/// The day you could stop as the new design shows it: with the change being
/// tried, else the plan's latest.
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
        var isWorking = plans.isRunning(plan)
        if trials.trial?.saved.id == plan {
            if case .working = trials.outcome { isWorking = true }
            if let effect = trials.outcome.effect { return StopDayShown(day: effect.after, isWorking: isWorking) }
        }
        // A plan being calculated again to say the same isn't news.
        if let known = trials.day(of: plan) { return StopDayShown(day: known, isWorking: false) }
        guard let answer = plans.latestAnswer(of: plan)?.answer else { return StopDayShown(isWorking: isWorking) }
        return StopDayShown(answer, isWorking: isWorking)
    }

    /// A plan's answer. One recorded before answers had a day has its age alone.
    init(_ answer: RetirementAnswer, isWorking: Bool = false) {
        let day: StopDay? = if answer.canRetireNow {
            .now
        } else if let monday = answer.earliestMonday {
            .monday(monday)
        } else {
            answer.earliestAge == nil ? .never : nil
        }
        self.init(day: day, age: answer.earliestAge, isWorking: isWorking)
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
