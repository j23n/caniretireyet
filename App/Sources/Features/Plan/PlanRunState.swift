import Foundation
import Model
import Planner

// What a plan's results area shows and says (UI.md, "Calculating" and
// "Out of date"): the results it has, why they're out of date, the run in
// progress and the button that brings them up to date. Plain Swift, so
// it's tested without SwiftUI; `PlanSession` fills it in from the stores.

/// The state of a plan's results area.
struct PlanResultsState: Hashable, Sendable {
    /// What's on screen.
    enum Content: Hashable, Sendable {
        /// Results calculated in this session, possibly out of date.
        case results(PlanResults)
        /// No results yet: the answer recorded at the last check-in, dated.
        /// `planChanged` when the plan was edited since it was recorded.
        case recorded(RetirementAnswer, planChanged: Bool)
        /// Nothing calculated or recorded yet.
        case nothing
    }

    /// What the main button does.
    enum Action: Hashable, Sendable {
        /// Nothing calculated yet: "Calculate".
        case calculate
        /// The plan or the library changed: "Recalculate".
        case recalculate

        var title: String {
            switch self {
            case .calculate: "Calculate"
            case .recalculate: "Recalculate"
            }
        }
    }

    var content: Content
    /// Why the results shown no longer fit, most important first; empty
    /// when they do.
    var staleReasons: [PlanStaleReason] = []
    /// Whether the run in progress can be cancelled: a check-in's can't, it
    /// records the month's answer.
    var canCancel = true
    /// Whether a run is going (also a check-in's).
    var isRunning = false

    /// The results on screen, if any.
    var results: PlanResults? {
        if case .results(let results) = content { return results }
        return nil
    }

    /// Whether the results shown are out of date.
    /// The answer recorded at the last check-in, shown until the plan has
    /// results of its own.
    var recorded: RetirementAnswer? {
        if case .recorded(let answer, _) = content { return answer }
        return nil
    }

    var isOutOfDate: Bool { results != nil && !staleReasons.isEmpty }

    /// Whether the results are shown dimmed: while a run replaces them, and
    /// while they're out of date.
    var dimsResults: Bool { results != nil && (isRunning || isOutOfDate) }

    /// The button that brings the screen up to date; `nil` when it is, or
    /// while a run is going.
    var action: Action? {
        guard !isRunning else { return nil }
        guard results != nil else { return .calculate }
        return staleReasons.isEmpty ? nil : .recalculate
    }
}

/// The words of the results area.
enum PlanRunText {
    // MARK: Out of date

    static let outOfDateTitle = "Not up to date"

    /// "Inputs changed since this was calculated."; `nil` when only what's
    /// being tried is newer, which the bar says.
    static func staleMessage(_ reasons: [PlanStaleReason]) -> String? {
        switch (reasons.contains(.plan), reasons.contains(.library)) {
        case (true, true): "Inputs and your accounts or prices changed since this was calculated."
        case (true, false): "Inputs changed since this was calculated."
        case (false, true): "Your accounts or prices changed since this was calculated."
        case (false, false): nil
        }
    }

    // MARK: Nothing yet

    /// Why there's a Calculate button and nothing else.
    static func calculateExplanation(runs: Int, locale: Locale = .current) -> String {
        "Calculating simulates \(AmountFormat.number(Decimal(runs), locale: locale)) possible futures to find "
            + "when you could retire. It takes a few seconds, and runs only when you ask."
    }

    /// "Recorded at the check-in on 30 Sep 2026".
    static func recorded(_ headline: RetirementAnswer, planChanged: Bool, locale: Locale = .current) -> String? {
        guard let date = headline.recordedOn else { return nil }
        let base = "Recorded at the check-in on \(AmountFormat.mediumDate(date, locale: locale))"
        return planChanged ? base + ", before the plan's latest changes" : base
    }

    /// In the plan menu, about the answer shown: "Calculated at 09:41 with
    /// 2.000 runs"; for results kept on the device from an earlier day
    /// "Calculated on 30 Sep at 09:41 with 400 runs, a quick estimate", with
    /// the year when it isn't this one.
    static func calculated(_ results: PlanResults, now: Date = Date(), calendar: Calendar = .current,
                           locale: Locale = .current) -> String {
        let date = results.computedAt
        let time = formatted(date, .dateTime.hour().minute(), calendar: calendar, locale: locale)
        let when: String
        if calendar.isDate(date, inSameDayAs: now) {
            when = "at \(time)"
        } else {
            var day = Date.FormatStyle.dateTime.day().month(.abbreviated)
            if !calendar.isDate(date, equalTo: now, toGranularity: .year) { day = day.year() }
            when = "on \(formatted(date, day, calendar: calendar, locale: locale)) at \(time)"
        }
        let runs = AmountFormat.number(Decimal(results.runs), locale: locale)
        let quick = results.mode == .fast ? ", a quick estimate" : ""
        return "Calculated \(when) with \(runs) runs\(quick)"
    }

    private static func formatted(_ date: Date, _ style: Date.FormatStyle, calendar: Calendar,
                                  locale: Locale) -> String {
        var styled = style.locale(locale)
        styled.calendar = calendar
        styled.timeZone = calendar.timeZone
        return date.formatted(styled)
    }

    /// Under a recorded answer: the charts need a calculation.
    static let chartsNeedCalculation = "Calculate the plan to see its charts."

    // MARK: Progress

    /// "Calculating…", "Estimating…", or a check-in's "Working out this
    /// month's answer…".
    static func title(_ progress: PlanRunProgress, isCheckIn: Bool = false) -> String {
        if isCheckIn { return "Working out this month's answer…" }
        return progress.mode == .fast ? "Estimating…" : "Calculating…"
    }

    /// "Simulating 1.234 / 2.000 runs", "Earliest age · ages 41–75: 12 / 35",
    /// "Sustainable spending: step 4 / 12", "Needed to retire today: step 3 /
    /// 9", in the locale's numbers.
    static func phase(_ progress: PlanRunProgress, locale: Locale = .current) -> String {
        guard let planner = progress.planner else { return "Starting…" }
        return planner.phaseText { AmountFormat.number(Decimal($0), locale: locale) }
    }

    /// The whole run's share: "34%".
    static func overall(_ progress: PlanRunProgress, locale: Locale = .current) -> String {
        AmountFormat.percent(min(1, max(0, progress.fraction)), digits: 0, locale: locale)
    }

    /// "Calculating, 34%, Simulating 1.234 / 2.000 runs", for VoiceOver.
    static func accessibility(_ progress: PlanRunProgress, isCheckIn: Bool = false, locale: Locale = .current)
        -> String {
        let title = String(title(progress, isCheckIn: isCheckIn).dropLast())
        return "\(title), \(overall(progress, locale: locale)) done, \(phase(progress, locale: locale))"
    }

    /// "Calculating 34%", for a status line.
    static func status(_ progress: PlanRunProgress, isCheckIn: Bool = false, locale: Locale = .current) -> String {
        "\(title(progress, isCheckIn: isCheckIn).dropLast()) \(overall(progress, locale: locale))"
    }
}
