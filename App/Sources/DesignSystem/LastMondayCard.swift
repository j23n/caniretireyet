import Glance
import Model
import Planner
import SwiftUI

/// *Your last Monday*, with what a change does to it (UI.md, "Your last
/// Monday, with a change"): the date and your age then, how far it moved in
/// a capsule, and the date it was.
struct LastMondayCard: View {
    let change: LastMondayChange
    var caption = "Your last Monday"
    /// What it says under the date while nothing is changed.
    var note: String?

    var body: some View {
        Card { LastMondayLines(change: change, caption: caption, note: note) }
    }
}

/// What ``LastMondayCard`` says, for a card that has more on it.
struct LastMondayLines: View {
    let change: LastMondayChange
    var caption = "Your last Monday"
    var note: String?

    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            LineOrStack(
                Text(verbatim: caption)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk),
                HStack(spacing: Metrics.s) {
                    if change.isWorking {
                        ProgressView().controlSize(.small)
                            .accessibilityLabel("Working it out")
                    }
                    if let move = change.move(locale: locale) { MoveChip(words: move.words, weeks: move.weeks) }
                },
                spread: true)
            Text(verbatim: change.title(locale: locale))
                .font(.app(.title3).bold())
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
            if let line = change.was(locale: locale) ?? note {
                Text(verbatim: line)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            }
            if let problem = change.problem {
                Text(verbatim: problem)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.critical)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// How far a change moved the date, as a small capsule: green when sooner,
/// amber when later, gray when it's the same.
struct MoveChip: View {
    let words: String
    /// Above zero for later, below for sooner. Only its sign counts.
    let weeks: Int

    var body: some View {
        let color = weeks == 0 ? Palette.secondaryInk : weeks < 0 ? Palette.positive : Palette.warning
        // Not a `Label`: a form lays one out as a row of its own on iPhone
        // and iPad, and the words don't fit the capsule then.
        HStack(spacing: Metrics.xs) {
            Image(systemName: weeks == 0 ? "equal" : weeks < 0 ? "arrow.left" : "arrow.right")
                .accessibilityHidden(true)
            Text(verbatim: words)
                .lineLimit(1)
        }
        .font(.app(.footnote).weight(.semibold))
        .foregroundStyle(color)
        .padding(.horizontal, Metrics.s)
        .padding(.vertical, 3)
        .background(color.opacity(0.12), in: Capsule())
        .fixedSize()
        .privacySensitiveInFeedback()
    }
}

/// The day you could stop, and the one before a change.
struct LastMondayChange: Hashable {
    /// `nil` before the plan has an answer.
    var day: StopDay?
    /// The day without the change; `nil` when nothing is changed.
    var before: StopDay?
    /// The day the plan starts, which "today" stands for.
    var start: CalendarDate
    var birthDate: CalendarDate?
    /// The earliest age, for an answer without a day.
    var age: Int?
    /// Whether a newer day is being worked out.
    var isWorking = false
    /// The day picked instead with the change, and how sure it is.
    var pick: StopChance?
    /// Why there's no day with the change.
    var problem: String?
    /// Whether the move is told in Mondays, as a budget's is.
    var inMondays = false

    /// "November 21, 2039, at 51".
    func title(locale: Locale = .current) -> String {
        switch day {
        case .monday(let date): dated(date, locale: locale)
        case .now: "You could stop today"
        case .never: "No date works yet"
        case nil: age.map { "At \($0)" } ?? "Not worked out yet"
        }
    }

    /// "Was February 13, 2040, at 51."
    func was(locale: Locale = .current) -> String? {
        guard let before, before != day else { return nil }
        return switch before {
        case .monday(let date): "Was \(dated(date, locale: locale))."
        case .now: "You could stop today without it."
        case .never: "No date works without it."
        }
    }

    /// "12 Mondays sooner" or "9 months later", and the weeks it stands for.
    func move(locale: Locale = .current) -> (words: String, weeks: Int)? {
        guard let day, let before, let weeks = before.weeks(until: day, from: start) else { return nil }
        guard weeks != 0 else { return ("Same date", 0) }
        let count = inMondays ? Wording.count(abs(weeks), "Monday") : StopWords.length(ofWeeks: abs(weeks), locale: locale)
        return ("\(count) \(weeks < 0 ? "sooner" : "later")", weeks)
    }

    private func dated(_ date: CalendarDate, locale: Locale) -> String {
        let day = AmountFormat.longDate(date, locale: locale)
        return birthDate.map { "\(day), at \($0.wholeYears(to: date))" } ?? day
    }
}

extension LastMondayChange {
    /// The day of the plan with `id`, with the change `trials` tries.
    @MainActor
    static func of(_ id: PlanID, trials: TrialStore, plans: PlanStore, library: LibraryStore,
                   inMondays: Bool = false) -> LastMondayChange {
        let shown = StopDayShown.of(id, trials: trials, plans: plans)
        let start = library.library.plans[id]?.startDate(in: library.library, today: library.asOfDate)
            ?? library.asOfDate
        var change = LastMondayChange(day: shown.day, start: start, birthDate: library.settings.person?.birthDate,
                                      age: shown.age, isWorking: shown.isWorking, inMondays: inMondays)
        if trials.trial?.saved.id == id {
            change.before = trials.outcome.effect?.before
            change.pick = trials.outcome.effect?.pick
            if case .failed(let reason) = trials.outcome { change.problem = reason }
        }
        return change
    }
}

#Preview("Your last Monday, with a change") {
    VStack(spacing: Metrics.l) {
        LastMondayCard(change: LastMondayChange(day: .monday("2039-11-21"), before: .monday("2040-02-13"),
                                                start: "2026-11-30", birthDate: "1988-05-04", inMondays: true))
        LastMondayCard(change: LastMondayChange(day: .monday("2040-11-12"), before: .monday("2040-02-13"),
                                                start: "2026-11-30", birthDate: "1988-05-04"))
        LastMondayCard(change: LastMondayChange(day: nil, start: "2026-11-30", isWorking: true))
    }
    .padding()
    .background(Palette.page)
}
