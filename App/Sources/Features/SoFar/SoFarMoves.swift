import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// A day your last Monday moved (UI.md, "So far"): by how much, where to,
/// and how many files were added that day.
struct SoFarMove: Identifiable, Equatable {
    var date: CalendarDate
    /// "3 weeks sooner", "Your first date".
    var title: String
    /// "January 23, 2040 · 4 files".
    var detail: String?

    var id: CalendarDate { date }

    /// The moves of `year`, newest first.
    ///
    /// - Parameters:
    ///   - headlines: every answer recorded for the plan, oldest first.
    ///   - files: how many files were added on each day.
    static func all(in year: Int, headlines: [Headline], files: [CalendarDate: Int], birthDate: CalendarDate?,
                    locale: Locale = .current) -> [SoFarMove] {
        var moves: [SoFarMove] = []
        var before: Headline?
        for headline in headlines {
            defer { if headline.earliestAge != nil { before = headline } }
            guard headline.date.year == year, let title = title(headline, before: before, birthDate: birthDate, locale: locale)
            else { continue }
            let answer = RetirementAnswer(recorded: headline, birthDate: birthDate)
            let day = answer.canRetireNow ? nil : LastMonday(answer).map { GlanceText.lastMonday($0.date, locale: locale) }
            let count = files[headline.date].map { Wording.count($0, "file") }
            let detail = [day, count].compactMap { $0 }
            moves.append(SoFarMove(date: headline.date, title: title, detail: detail.isEmpty ? nil : detail.joined(separator: " · ")))
        }
        return moves.reversed()
    }

    /// How `headline` moved the date recorded `before`; `nil` when it didn't.
    private static func title(_ headline: Headline, before: Headline?, birthDate: CalendarDate?, locale: Locale) -> String? {
        let answer = RetirementAnswer(recorded: headline, birthDate: birthDate)
        if answer.canRetireNow {
            return before.map { RetirementAnswer(recorded: $0, birthDate: birthDate).canRetireNow } == true
                ? nil : "You could stop today"
        }
        guard headline.earliestAge != nil else { return before == nil ? nil : "No date works out" }
        guard let before, let move = LastMondayMove(answer: answer, history: [AnswerPoint(before)], before: headline.date)
        else { return "Your first date" }
        return move.isSame ? nil : "\(move.length(locale: locale)) \(move.isSooner ? "sooner" : "later")".capitalizedFirst
    }
}

/// *When your date moved*: the shown year's moves, newest first, the latest
/// five until *Show All*.
struct SoFarMovesCard: View {
    let card: PlanProgressTimeline.Card
    let headlines: [Headline]

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @State private var showsAll = false
    @State private var fillsPastPrices = false

    private static let few = 5

    var body: some View {
        let moves = SoFarMove.all(in: card.year.year, headlines: headlines, files: files,
                                  birthDate: library.settings.person?.birthDate, locale: locale)
        VStack(alignment: .leading, spacing: Metrics.s) {
            SectionHeader("When your date moved")
            if moves.isEmpty {
                Text("It didn’t move this year.")
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
            VStack(spacing: 0) {
                ForEach(showsAll ? moves : Array(moves.prefix(Self.few))) { move in
                    if move.id != moves.first?.id { Divider() }
                    row(move)
                }
            }
            if moves.count > Self.few {
                Button(showsAll ? "Show Fewer" : "Show All \(moves.count)") { showsAll.toggle() }
                    .textButtonStyle()
                    .font(.app(.subheadline))
            }
            if !card.year.isComplete || card.actual.contains(where: { !$0.isComplete }) {
                OldPriceNoteView(text: "Some prices or exchange rates were missing: those holdings count as zero, "
                                     + "and the line is dotted there.",
                                 systemImage: "exclamationmark.triangle") { fillsPastPrices = true }
            }
        }
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .cardSurface()
        .pastPricesSheet(isPresented: $fillsPastPrices)
    }

    /// How many files were added on each day.
    private var files: [CalendarDate: Int] {
        library.records.imports.values.filter { !$0.isConverted }.compactMap(\.batch.day)
            .reduce(into: [:]) { $0[$1, default: 0] += 1 }
    }

    private func row(_ move: SoFarMove) -> some View {
        HStack(alignment: .center, spacing: Metrics.m) {
            Text(verbatim: move.date.dateValue.formatted(.dateTime.day().month(.abbreviated).locale(locale)))
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Palette.secondaryInk)
                .frame(minWidth: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: move.title)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                if let detail = move.detail {
                    Text(verbatim: detail)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 10)
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
    }
}
