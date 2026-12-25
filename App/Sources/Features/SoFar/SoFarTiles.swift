import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// The chosen year as three tiles (UI.md, "So far"): what you saved and how
/// much of your pay that was, what markets did, and how far your last Monday
/// moved, in the latest year up to `current`, the plan's latest answer. In
/// a row where there's room, else the last under the first two.
struct SoFarTiles: View {
    let card: PlanProgressTimeline.Card
    let current: RetirementAnswer?
    let isRow: Bool

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        let words = SoFarYearWords(year: card.year, currency: card.currency,
                                   birthDate: library.settings.person?.birthDate, current: current, locale: locale)
        if isRow {
            EqualColumns(spacing: Metrics.m, equalHeights: true) {
                figures(words)
                lastMonday(words)
            }
        } else {
            figures(words)
            lastMonday(words)
        }
    }

    private func figures(_ words: SoFarYearWords) -> some View {
        let saved = card.year.youSaved, market = card.year.change.market
        return EqualColumns(spacing: Metrics.m, equalHeights: true) {
            tile(saved >= 0 ? "You saved" : "You took out", emoji: "💰", tint: .mint, value: saved,
                 detail: words.saved)
            tile(market >= 0 ? "Markets added" : "Markets took", emoji: market >= 0 ? "📈" : "📉",
                 tint: market >= 0 ? .sky : .peach, value: market, detail: words.markets)
        }
    }

    private func tile(_ title: String, emoji: String, tint: TileTint, value: Decimal,
                      detail: AmountSentence?) -> some View {
        HalfTile(tint: tint, title: title, emoji: emoji, figureAtTop: true) {
            AmountText(abs(value), currency: card.currency, tabular: false)
        } caption: {
            if let detail {
                AmountSentenceText(detail)
                    .privacySensitiveInFeedback()
            }
        }
        .frame(minHeight: 100)
    }

    @ViewBuilder
    private func lastMonday(_ words: SoFarYearWords) -> some View {
        if let move = words.lastMonday {
            HalfTile(tint: .lilac, title: move.title, emoji: "🧭", figureAtTop: true) {
                Text(verbatim: move.figure)
            } caption: {
                if let detail = move.detail { Text(verbatim: detail) }
            }
            .frame(minHeight: 100)
            .privacySensitiveInFeedback()
        }
    }
}

/// The words of a year's tiles.
struct SoFarYearWords {
    let year: PlanProgressYear
    let currency: CurrencyCode
    let birthDate: CalendarDate?
    /// The plan's latest answer, the one Today shows, which is what "now"
    /// means in the latest year; `nil` for the one its last check-in recorded.
    var current: RetirementAnswer? = nil
    var locale: Locale = .current

    /// "51% of your pay", "48% of your pay since 1 Jul" when money in and out
    /// start later in the year, "31% of your pay, and one-offs" with some;
    /// without a rate "planned 13.463 € by now", else `nil`.
    var saved: AmountSentence? {
        let start = year.youSavedFrom > year.from ? year.youSavedFrom.adding(days: 1) : nil
        let since = start.map { " since \(AmountFormat.shortDate($0, relativeTo: year.to, locale: locale))" } ?? ""
        if let pay = year.pay, let rate = pay.rate {
            return AmountSentence("\(AmountFormat.percent(rate, digits: 0, locale: locale)) of your pay\(since)"
                + (pay.oneOffs != 0 ? ", and one-offs" : ""))
        }
        guard !year.nothingPlannedYet, let planned = year.plannedYouSaved else {
            return since.isEmpty ? nil : AmountSentence(since.trimmingCharacters(in: .whitespaces))
        }
        let amount = AmountFormat.amount(abs(planned), currency: currency, locale: locale)
        return year.isLatest ? "planned \(amount: amount) by now" : "planned \(amount: amount)"
    }

    /// "10,8% in the year", against the money the year started with; "a
    /// strong year for markets" for a first year, which started late.
    var markets: AmountSentence? {
        guard year.from.year < year.year, year.change.start > 0 else {
            return year.marketYear?.yearWords.map { AmountSentence($0) }
        }
        let share = abs((year.change.market / year.change.start).doubleValue)
        return AmountSentence("\(AmountFormat.percent(share, digits: 1, locale: locale)) in the year")
    }

    /// How the year moved your last Monday.
    struct Move: Equatable {
        /// "Your last Monday, since January", "Your last Monday, in 2025".
        var title: String
        /// "5 months sooner", "The same", or the date without one before.
        var figure: String
        /// "16 July 2040 then, 13 February 2040 now"; "no date worked out
        /// then" when the answer before had none.
        var detail: String?
    }

    /// `nil` when the year's last check-in recorded no answer.
    var lastMonday: Move? {
        guard let to = year.answerTo else { return nil }
        let recorded = RetirementAnswer(recorded: to, birthDate: birthDate)
        let answer = year.isLatest ? current ?? recorded : recorded
        let title = "Your last Monday, " + (year.isLatest ? "since \(since)" : "in \(String(year.year))")
        if answer.canRetireNow { return Move(title: title, figure: "You could stop") }
        guard answer.earliestAge != nil else { return Move(title: title, figure: "No date works out") }
        let now = day(answer)
        if let from = year.answerFrom, from.date < to.date, from.earliestAge == nil {
            return Move(title: title, figure: now, detail: "no date worked out then")
        }
        guard let from = year.answerFrom, from.date < to.date,
              let move = LastMondayMove(answer: answer, history: [AnswerPoint(from)], latestCheckIn: to.date) else {
            return Move(title: "Your last Monday", figure: now, detail: "your first answer")
        }
        if move.isSame { return Move(title: title, figure: "The same", detail: now) }
        let then = RetirementAnswer(recorded: from, birthDate: birthDate)
        return Move(title: title,
                    figure: "\(move.length(locale: locale)) \(move.isSooner ? "sooner" : "later")".capitalizedFirst,
                    detail: "\(day(then)) then, \(day(answer)) \(year.isLatest ? "now" : "at the year's end")")
    }

    /// The month the year is measured from: January when it started with the
    /// answer from the year before.
    private var since: String {
        let from = year.answerFrom?.date ?? year.from
        let start = from.year < year.year ? CalendarDate.firstDay(ofYear: year.year) : from
        return AmountFormat.monthName(start, locale: locale)
    }

    /// "13 February 2040", or "at 51" without a birth date.
    private func day(_ answer: RetirementAnswer) -> String {
        LastMonday(answer).map { GlanceText.lastMonday($0.date, locale: locale) }
            ?? answer.earliestAge.map { "at \($0)" } ?? "–"
    }
}
