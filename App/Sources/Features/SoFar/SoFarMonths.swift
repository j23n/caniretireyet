import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// A check-in in *Month by month* on So far (UI.md, "Month by month"): how
/// it moved your last Monday, and how the money in the plan changed since
/// the one before.
struct SoFarMonth: Identifiable, Equatable {
    var date: CalendarDate
    /// "3 months sooner", "A quiet month".
    var title: String
    /// Your last Monday then, and what else happened: "13 February 2040 ·
    /// markets rose 5%".
    var detail: String?
    /// How the money in the plan changed.
    var change: Decimal

    var id: CalendarDate { date }

    /// The check-ins of `card`'s year, newest first.
    ///
    /// - Parameter headlines: every answer the plan's check-ins recorded,
    ///   oldest first.
    static func all(_ card: PlanProgressTimeline.Card, headlines: [Headline], birthDate: CalendarDate?,
                    valuator: Valuator, locale: Locale = .current) -> [SoFarMonth] {
        let events = Dictionary(grouping: card.events, by: \.date)
        return PlanYearCheckIn.rows(of: card.year, valuator: valuator).map { row in
            let notes = (events[row.date] ?? []).compactMap { note($0, locale: locale) }
            let words = words(headlines.last { $0.date == row.date },
                              before: headlines.last { $0.date < row.date && $0.earliestAge != nil },
                              birthDate: birthDate, notes: notes, locale: locale)
            return SoFarMonth(date: row.date, title: words.title, detail: words.detail, change: row.change)
        }
        .reversed()
    }

    /// How `headline` moved the date recorded `before`, and the date.
    private static func words(_ headline: Headline?, before: Headline?, birthDate: CalendarDate?, notes: [String],
                              locale: Locale) -> (title: String, detail: String?) {
        func joined(_ parts: [String]) -> String? {
            parts.isEmpty ? nil : parts.joined(separator: " · ").capitalizedFirst
        }
        guard let headline else { return ("Checked in", joined(notes)) }
        let answer = RetirementAnswer(recorded: headline, birthDate: birthDate)
        if answer.canRetireNow { return ("You could stop today", joined(notes)) }
        guard headline.earliestAge != nil else { return ("No date works out", joined(notes)) }
        let day = LastMonday(answer).map { GlanceText.lastMonday($0.date, locale: locale) }
        guard let before, let move = LastMondayMove(answer: answer, history: [AnswerPoint(before)],
                                                    latestCheckIn: headline.date) else {
            return ("Your first date", joined([day].compactMap { $0 } + notes))
        }
        if move.isSame {
            return notes.isEmpty ? ("A quiet month", "Your last Monday didn't move")
                : ("The same date", joined(notes))
        }
        return ("\(move.length(locale: locale)) \(move.isSooner ? "sooner" : "later")".capitalizedFirst,
                joined([day].compactMap { $0 } + notes))
    }

    /// What else happened at a check-in; `nil` for the date's own move,
    /// which the title says, unless the plan changed with it.
    private static func note(_ event: PlanYearEvent, locale: Locale) -> String? {
        switch event.kind {
        case .answerMoved(_, _, _, let planChanged): planChanged ? "plan changed" : nil
        case .changed(let changes): changes.map { $0.label.lowercased() }.joined(separator: " · ")
        case .noAge: nil
        case .savedMore: "saved more than usual"
        case .markets(let markets, let share):
            "markets \(markets < 0 ? "fell" : "rose") "
                + AmountFormat.percent(abs(share.doubleValue), digits: 0, locale: locale)
        }
    }
}

/// *Month by month*: the shown year's check-ins, newest first, the latest
/// four until *Show All*. *All figures* opens them as a table.
struct SoFarMonthsCard: View {
    let card: PlanProgressTimeline.Card
    let history: PlanAnswerHistory
    let headlines: [Headline]

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var showsAll = false
    @State private var showsFigures = false
    @State private var fillsPastPrices = false

    private static let few = 4

    var body: some View {
        let months = SoFarMonth.all(card, headlines: headlines, birthDate: library.settings.person?.birthDate,
                                    valuator: library.valuator, locale: locale)
        VStack(alignment: .leading, spacing: Metrics.s) {
            HStack(spacing: Metrics.s) {
                Text("Month by month")
                    .font(.app(.headline))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Metrics.s)
                if !months.isEmpty {
                    Button("All figures") { showsFigures = true }
                        .buttonStyle(.plain)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.accent)
                }
            }
            VStack(spacing: 0) {
                ForEach(showsAll ? months : Array(months.prefix(Self.few))) { month in
                    if month.id != months.first?.id { Divider() }
                    row(month)
                }
            }
            if months.count > Self.few {
                Button(showsAll ? "Show Fewer" : "Show All \(months.count)") { showsAll.toggle() }
                    .buttonStyle(.borderless)
                    .font(.app(.subheadline))
            }
            notes
        }
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
        .pastPricesSheet(isPresented: $fillsPastPrices)
        .sheet(isPresented: $showsFigures) { figures }
    }

    private func row(_ month: SoFarMonth) -> some View {
        HStack(alignment: .center, spacing: Metrics.s) {
            Text(verbatim: GlanceText.shortMonth(month.date, locale: locale))
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Palette.secondaryInk)
                .frame(minWidth: 38, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: month.title)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                if let detail = month.detail {
                    Text(verbatim: detail)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            AmountText(month.change, currency: card.currency, signed: true)
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(month.change < 0 ? Palette.orangeStroke : Palette.positive)
                .lineLimit(1)
                .fixedSize()
        }
        .padding(.vertical, 10)
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
    }

    /// Check-ins that stop early, and missing prices or rates.
    @ViewBuilder
    private var notes: some View {
        if let note = PlanProgressText.pricesNote(card.year, locale: locale) {
            Text(verbatim: note)
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
        }
        if !card.year.isComplete || card.actual.contains(where: { !$0.isComplete }) {
            OldPriceNoteView(text: "Some prices or exchange rates were missing: those holdings count as zero, "
                                 + "and the line is dotted there.",
                             systemImage: "exclamationmark.triangle") { fillsPastPrices = true }
        }
    }

    private var figures: some View {
        NavigationStack {
            ScrollView {
                PlanYearCheckIns(card: card, history: history)
                    .padding(Metrics.l)
            }
            .background(Palette.page)
            .sheetTitle("Check-ins") { showsFigures = false }
        }
        .presentationDetents([.medium, .large])
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 360)
        #endif
    }
}
