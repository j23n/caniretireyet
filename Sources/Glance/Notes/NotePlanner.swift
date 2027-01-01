import Foundation
import Model

/// The notes to schedule from a snapshot (UI.md, "Notifications"), worked
/// out again whenever the snapshot or the settings change:
///
/// - *Your year* on 3 January, your birthday, the anniversary of your first
///   record, and a check-up a year after the main plan last changed, each at
///   10:00.
/// - At most one note a day: another moves to the next free day.
/// - Never an amount, and none asks for files.
public enum NotePlanner {
    /// When the yearly notes show.
    public static let yearlyHour = 10
    /// *Your year* shows on this day of January.
    public static let yourYearDay = 3

    /// The notes after `now`, soonest first.
    public static func notes(for snapshot: GlanceSnapshot, settings: NoteSettings, now: NoteTime,
                             locale: Locale = .current) -> [EngagementNote] {
        let words = Words(snapshot: snapshot, locale: locale)
        var yearly: [EngagementNote] = []
        if settings.yourYear, let note = words.yourYear(after: now) { yearly.append(note) }
        if settings.birthday, let note = words.birthday(after: now) { yearly.append(note) }
        if settings.recordsAnniversary, let note = words.recordsAnniversary(after: now) { yearly.append(note) }
        if settings.planCheckUp, let note = words.planCheckUp(after: now) { yearly.append(note) }

        var notes: [EngagementNote] = []
        var taken: Set<CalendarDate> = []
        for var note in yearly.sorted(by: { $0.time < $1.time }) {
            while taken.contains(note.time.date) { note.time.date = note.time.date.adding(days: 1) }
            taken.insert(note.time.date)
            notes.append(note)
        }
        return notes.sorted { $0.time < $1.time }
    }

    /// The first `date`'s anniversary at `hour` after `now`, a year or more
    /// after it, with how many years on it is.
    static func anniversary(of date: CalendarDate, hour: Int, after now: NoteTime) -> (time: NoteTime, years: Int) {
        var years = max(1, date.wholeYears(to: now.date))
        while true {
            let time = NoteTime(date: date.adding(years: years), hour: hour, minute: 0)
            if time > now { return (time, years) }
            years += 1
        }
    }
}

// MARK: - The words

/// The notes' words for one snapshot.
private struct Words {
    var snapshot: GlanceSnapshot
    var locale: Locale

    var journey: JourneyGlance { snapshot.journey ?? JourneyGlance() }
    var answer: RetirementAnswer? { snapshot.retirement?.answer }

    func monthAndYear(_ date: CalendarDate) -> String { GlanceText.monthAndYear(date, locale: locale) }

    /// "2 years sooner", "a year later".
    static func yearsMoved(from: Int, to: Int) -> String {
        let years = abs(to - from)
        let count = years == 1 ? "a year" : "\(years) years"
        return count + (to < from ? " sooner" : " later")
    }

    /// *Your year* on the next 3 January: with the year's answer, what it
    /// saved and the milestones it passed once its December is in.
    func yourYear(after now: NoteTime) -> EngagementNote? {
        var date = CalendarDate(year: now.date.year, month: 1, day: NotePlanner.yourYearDay) ?? now.date
        if NoteTime(date: date, hour: NotePlanner.yearlyHour, minute: 0) <= now { date = date.adding(years: 1) }
        let time = NoteTime(date: date, hour: NotePlanner.yearlyHour, minute: 0)
        let year = date.year - 1
        guard journey.firstRecord.map({ $0.year <= year }) ?? false else { return nil }
        let title = "Your \(year)"
        guard let summary = journey.year(year), summary.isComplete else {
            // Its last month isn't in yet, so the numbers can't be the year's.
            return EngagementNote(kind: .yourYear, time: time, title: title, body: "See how your \(year) went.",
                                  link: .yourYear)
        }
        var sentences: [String] = []
        if let end = journey.checkIn(onOrBefore: summary.to), let age = end.earliestAge {
            var sentence = "You could retire at \(age)"
            if let start = journey.checkIn(onOrBefore: summary.from), start.date < end.date,
               let from = start.earliestAge {
                sentence += from == age ? ", as a year ago" : ", " + Self.yearsMoved(from: from, to: age)
                    + " than a year ago"
            }
            sentences.append(sentence + ".")
        }
        let saved = SpendingTime(amount: summary.saved, yearlySpending: journey.yearlySpending ?? 0)
            .map { "saved \($0.text) of expenses" }
        let reached = journey.reachedCount(in: year)
        let passed = reached == 0 ? nil : reached == 1 ? "passed a milestone" : "passed \(reached) milestones"
        let done = [saved, passed].compactMap(\.self)
        if !done.isEmpty { sentences.append("You \(done.joined(separator: " and ")).") }
        sentences.append("See your year.")
        return EngagementNote(kind: .yourYear, time: time, title: title, body: sentences.joined(separator: " "),
                              link: .yourYear)
    }

    /// On your next birthday, how far away retiring is.
    func birthday(after now: NoteTime) -> EngagementNote? {
        guard let birthDate = journey.birthDate, let answer, !answer.canRetireNow,
              let age = answer.earliestAge, let date = answer.earliestDate
        else { return nil }
        let next = NotePlanner.anniversary(of: birthDate, hour: NotePlanner.yearlyHour, after: now)
        let title = "\(next.years) today"
        if let day = answer.earliestMonday,
           let countdown = RetirementCountdown(from: next.time.date, to: day) {
            let body = "Your last Monday is \(GlanceText.lastMonday(day, locale: locale)), \(countdown.awayText)."
            return EngagementNote(kind: .birthday, time: next.time, title: title, body: body, link: .plan)
        }
        guard let countdown = RetirementCountdown(from: next.time.date, to: date) else { return nil }
        let body = "Your last Monday is \(countdown.awayText): you could retire at \(age), in "
            + "\(monthAndYear(date)), \(GlanceText.inFutures(answer.confidence))."
        return EngagementNote(kind: .birthday, time: next.time, title: title, body: body, link: .plan)
    }

    /// On the anniversary of the first record, how far you've come.
    func recordsAnniversary(after now: NoteTime) -> EngagementNote? {
        guard let first = journey.firstRecord else { return nil }
        let next = NotePlanner.anniversary(of: first, hour: NotePlanner.yearlyHour, after: now)
        let title = Self.years(next.years) + " of records"
        let body: String
        if let start = journey.firstWithAge, let latest = journey.latest, start.date < latest.date,
           let from = start.earliestAge, let to = latest.earliestAge {
            var sentence = "Since \(monthAndYear(start.date)) the age you could retire at "
            sentence += from == to ? "stayed at \(to)" : "went from \(from) to \(to)"
            body = sentence + "."
        } else {
            body = "Your first record was in \(monthAndYear(first))."
        }
        return EngagementNote(kind: .recordsAnniversary, time: next.time, title: title, body: body,
                              link: .today)
    }

    /// A year after the main plan last changed, a nudge to look it over.
    func planCheckUp(after now: NoteTime) -> EngagementNote? {
        guard let changed = journey.planChanged, let name = journey.planName else { return nil }
        let next = NotePlanner.anniversary(of: changed, hour: NotePlanner.yearlyHour, after: now)
        let on = next.years == 1 ? "a year on" : "\(next.years) years on"
        let body = "Your plan last changed in \(monthAndYear(changed)). Do its pay, spending and retirement age "
            + "still fit your life? A few minutes keeps the answer honest."
        return EngagementNote(kind: .planCheckUp, time: next.time, title: "\(name), \(on)", body: body, link: .plan)
    }

    /// "A year", "Five years", "12 years".
    static func years(_ count: Int) -> String {
        let words = ["A year", "Two years", "Three years", "Four years", "Five years", "Six years", "Seven years",
                     "Eight years", "Nine years", "Ten years"]
        return count >= 1 && count <= words.count ? words[count - 1] : "\(count) years"
    }
}
