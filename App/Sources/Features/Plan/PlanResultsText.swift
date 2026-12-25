import Foundation
import Glance
import Model
import Planner
import Tracker

// The words and numbers of the plan's results (UI.md, "The plan"), from
// `PlanResults`. Plain Swift, so it's tested without SwiftUI; amounts are
// `AmountSentence`s, so they hide with the eye.

extension PlanResults {
    /// The day work stops in the futures drawn. While `plan` stops as early
    /// as it can, it's the answer's own Monday, so the chart says the same
    /// date as the card over it; at an age set by hand, the Monday on or
    /// before its birthday.
    func stop(in plan: PlanDocument) -> LastMonday? {
        let focus = details.focus
        if stopsAtTheEarliest(in: plan), let last = LastMonday(headline) { return last }
        return focus.retirementDate.map {
            LastMonday(date: $0.mondayOnOrBefore, age: focus.age, confidence: headline.confidence)
        }
    }

    /// Whether the futures drawn stop as early as `plan` can, not at an age
    /// that's set or chosen for the charts.
    func stopsAtTheEarliest(in plan: PlanDocument) -> Bool {
        plan.planRetiresEarliest && details.focus.age == headline.earliestAge
    }

    /// Whether the futures drawn stop as early as `plan` can, on the answer's
    /// own Monday. Their figures are worked out for the birthday the
    /// earliest age is reached on, so words beside them don't name an age.
    func stopsOnTheAnswer(in plan: PlanDocument) -> Bool {
        stopsAtTheEarliest(in: plan) && headline.earliestMonday != nil
    }

    /// The chart's marker for ``stop(in:)``, "Stop at 51".
    func stopMarkers(in plan: PlanDocument) -> [ChartMarker] {
        guard let stop = stop(in: plan) else { return [] }
        return markers.filter { $0.kind == .retirement }.map { marker in
            var marker = marker
            marker.date = stop.date.dateValue
            marker.label = "Stop at \(stop.age)"
            return marker
        }
    }
}

enum PlanResultsText {
    // MARK: The day

    /// What the answer's day is called. With an age set, by hand or with a
    /// lever, work stops then, and the answer is the earliest it could.
    /// `withWhatIf` is with the levers or the idea being tried.
    static func dayTitle(in plan: PlanDocument?, withWhatIf: Bool = false) -> String {
        let isSet = plan.map { !$0.planRetiresEarliest } ?? false
        if withWhatIf { return isSet ? "Earliest day, with this" : "Your last Monday, with this" }
        return isSet ? "Earliest day you could stop" : "Your last Monday"
    }

    /// "Stopping on 11 April 2050, at 62: 8 in 10.", the day the chart has,
    /// while `plan` has an age set; `nil` while it stops as early as it can,
    /// or already has.
    static func setAge(in plan: PlanDocument, results: PlanResults, locale: Locale = .current) -> String? {
        guard !plan.planRetiresEarliest, let stop = results.stop(in: plan), stop.date > results.start.date,
              let success = results.details.focus.success else { return nil }
        return "Stopping on \(GlanceText.lastMonday(stop.date, locale: locale)), at \(stop.age): "
            + "\(PlanTimelineText.tenths(success)) in 10."
    }

    /// Who a month's spending is for: "from 63", or "once you stop" while
    /// the plan stops as early as it can.
    static func spendingFrom(_ results: PlanResults, in plan: PlanDocument?) -> String? {
        if let plan, results.stopsOnTheAnswer(in: plan) { return "once you stop" }
        return (results.details.sustainableSpendingAge ?? results.headline.targetAge).map { "from \($0)" }
    }

    // MARK: Headline

    /// "Yes." or "Not yet.".
    static func answer(_ headline: RetirementAnswer) -> String {
        headline.canRetireNow ? "Yes." : "Not yet."
    }

    /// "You could retire at 54 · March 2042", or why there's no age.
    static func earliest(_ headline: RetirementAnswer, locale: Locale = .current) -> String {
        guard let age = headline.earliestAge else { return "No retirement age reaches it yet" }
        if headline.canRetireNow { return "You could stop working today" }
        guard let date = headline.earliestDate else { return "You could retire at \(age)" }
        return "You could retire at \(age) · \(GlanceText.monthAndYear(date, locale: locale))"
    }

    /// "54 → 53" when a what-if moves the earliest age, else `nil`.
    static func change(from old: Int?, to new: Int?) -> String? {
        guard old != new else { return nil }
        return "\(old.map(String.init) ?? "none") → \(new.map(String.init) ?? "none")"
    }

    // MARK: What retiring today needs

    /// The most times today's plan assets the planner looks for, as words: "20".
    static var searchedScale: String { String(Int(AssetsNeeded.maximumScale)) }


    /// "58% of what you'd need to retire today": today's plan assets
    /// against what retiring today with the plan's confidence needs
    /// (PLANNER.md, "Assets needed to retire today"). `nil` when there's no
    /// readiness, as in answers recorded before it existed: their old
    /// "of the way to financial independence" disagreed with the chance of
    /// retiring today, so it isn't shown.
    static func readiness(_ headline: RetirementAnswer, locale: Locale = .current) -> String? {
        if headline.needsMoreThanSearched {
            return "Retiring today would need more than \(searchedScale) times the money in your plan"
        }
        guard let readiness = headline.readiness else { return nil }
        if readiness >= AssetsNeeded.maximumScale {
            return "\(searchedScale) times what you'd need to retire today, or more"
        }
        let percent = AmountFormat.percent(Readiness.shown(readiness), digits: 0, locale: locale)
        return headline.readinessIsLowerBound ? "\(percent) or more of what you'd need to retire today"
            : "\(percent) of what you'd need to retire today"
    }

    /// Under an answer recorded before readiness existed, instead of a number.
    static let readinessNotRecorded = "Calculate the plan to see how close you are to retiring today."

    /// "Needed to stop today" on its tile: the amount, or words
    /// when the search ended at one of its limits.
    static func neededToday(_ needed: AssetsNeeded, words: PlanWords) -> AmountSentence? {
        switch needed.outcome {
        case .found:
            return needed.amount.map { words.amount(whole($0)) }
        case .atMost:
            return needed.leavesOnlyLockedMoney ? "At most what's locked away"
                : AmountSentence("Under 1/\(searchedScale) of your money")
        case .moreThanMaximum:
            return AmountSentence("Over \(searchedScale)× your money")
        case .noPlanAssets:
            return needed.amount == 0 ? "None" : nil
        }
    }

    /// A `Double` in whole units of the currency (0 when it isn't a number).
    static func whole(_ value: Double) -> Decimal {
        Decimal(wholeNumber: value)
    }

    /// The warnings among `issues`, each message once.
    static func warnings(_ issues: [PlanIssue]) -> [PlanIssue] {
        var seen: [PlanIssue] = []
        for issue in issues where !issue.isError && !seen.contains(where: { $0.message == issue.message }) {
            seen.append(issue)
        }
        return seen
    }
}
