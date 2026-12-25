import Model
import Planner
import SwiftUI

/// *Your life ahead* (UI.md): its title with *Add*, then the plan's
/// chapters in order, each with its name, its ages, its month's money in
/// words and the one-offs in it. On iPhone a card each down a line; on the
/// Mac and iPad (`isWide`) a row each on one card. A chapter opens in a
/// sheet, where everything that starts in it can be changed.
///
/// The chapters are the saved plan's, which the sheets change. What's being
/// tried from a year on stands after the chapter it falls in, marked as
/// tried (UI.md, "Try a change").
struct AheadLifeSection: View {
    let session: PlanSession
    let model: PlanChaptersModel
    let results: PlanResults?
    let words: PlanWords
    var isWide = false
    @Binding var editing: PlanEditTarget?
    var onChapter: (Int) -> Void = { _ in }
    var onTargetMix: () -> Void = {}
    var onSomethingAhead: () -> Void = {}

    @Environment(TrialStore.self) private var trials

    var body: some View {
        let rows = rows
        if isWide {
            VStack(alignment: .leading, spacing: Metrics.s) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    Text("Your life ahead")
                        .font(.cardTitle)
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Metrics.s)
                    addMenu
                }
                VStack(spacing: 0) {
                    ForEach(rows) { row in
                        Divider()
                        wide(row)
                    }
                }
            }
            .padding(.horizontal, Metrics.l)
            .padding(.top, Metrics.m)
            .padding(.bottom, Metrics.xs)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        } else {
            VStack(alignment: .leading, spacing: Metrics.s) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    AheadHeading("Your life ahead")
                    Spacer(minLength: Metrics.s)
                    addMenu
                        .padding(.trailing, Metrics.xs)
                }
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(rows) { row in
                        HStack(alignment: .top, spacing: Metrics.m) {
                            rail(row, isLast: row.id == rows.last?.id)
                            card(row)
                                .padding(.bottom, Metrics.s)
                        }
                        // As tall as the card, so the line reaches the next dot.
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    /// *Add*: a cost or income, a work phase, a pension, other income, a
    /// contribution, an event, later spending or a change of mix, each in
    /// the chapter it starts in.
    private var addMenu: some View {
        PlanAddMenu(model: model, plan: session.editablePlan, editing: $editing, onTargetMix: onTargetMix,
                    onSomethingAhead: onSomethingAhead) {
            Text("Add")
                .font(.app(.body))
                .foregroundStyle(Palette.accent)
                .padding(.vertical, Metrics.xs)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .disabled(!session.canEdit)
    }

    // MARK: The rows

    /// A chapter, or something being tried in it.
    private struct Row: Identifiable {
        enum Kind {
            case chapter(PlanChapterLine)
            case tried(TriedWords.Line)
        }

        var id: String
        var kind: Kind
        var color: Color
        var title: String
        var summary: AmountSentence
        /// "now to 51", or "2031".
        var when: String
        var oneOffs: [AmountSentence] = []
    }

    private var rows: [Row] {
        let chapters = model.chapters.chapters
        let words = TriedWords(currency: self.words.currency, birthYear: model.chapters.birthYear,
                               locale: self.words.locale)
        var tried = (trials.levers(session.planID)?.changes ?? []).compactMap { change in
            words.year(change).map { (year: $0, change: change) }
        }
        .sorted { $0.year < $1.year }
        var rows: [Row] = []
        for line in PlanChapterLine.lines(model: model, results: results, words: self.words) {
            rows.append(Row(id: "chapter-\(line.index)", kind: .chapter(line),
                            color: PlanChapterColors.color(line.style), title: line.title, summary: line.summary,
                            when: line.ages, oneOffs: line.oneOffs))
            let next = line.index + 1 < chapters.count ? chapters[line.index + 1].years.lowerBound : .max
            while let first = tried.first, first.year < next {
                tried.removeFirst()
                let line = words.line(first.change)
                rows.append(Row(id: first.change.id, kind: .tried(line), color: Palette.accent, title: line.title,
                                summary: line.detail + ", being tried", when: String(first.year)))
            }
        }
        return rows
    }

    /// The line down the left: a dot in the chapter's color, the accent for
    /// what's being tried.
    private func rail(_ row: Row, isLast: Bool) -> some View {
        VStack(spacing: 0) {
            Circle()
                .fill(row.color)
                .frame(width: 10, height: 10)
                .padding(.top, 18)
            if !isLast {
                Rectangle()
                    .fill(Palette.border)
                    .frame(width: 2)
                    .frame(maxHeight: .infinity)
            }
        }
        .frame(width: 10)
        .accessibilityHidden(true)
    }

    private func card(_ row: Row) -> some View {
        button(row) {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    title(row)
                    Spacer(minLength: Metrics.s)
                    when(row)
                }
                details(row)
            }
            .padding(.horizontal, Metrics.l)
            .padding(.vertical, Metrics.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
        }
    }

    private func wide(_ row: Row) -> some View {
        button(row) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
                Circle()
                    .fill(row.color)
                    .frame(width: 10, height: 10)
                    .accessibilityHidden(true)
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
                        title(row)
                            .fixedSize()
                        details(row)
                            .frame(minWidth: 220, idealWidth: 220, maxWidth: .infinity, alignment: .leading)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        title(row)
                        details(row)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                when(row)
            }
            .padding(.vertical, Metrics.m)
        }
    }

    /// A chapter opens; what's being tried has its place in *Try a change*.
    @ViewBuilder
    private func button(_ row: Row, @ViewBuilder label: () -> some View) -> some View {
        if case .chapter(let line) = row.kind {
            Button { onChapter(line.index) } label: {
                label().contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
            .accessibilityHint("Shows what happens in it")
        } else {
            label().accessibilityElement(children: .combine)
        }
    }

    private func title(_ row: Row) -> some View {
        Text(verbatim: row.title)
            .font(.app(.body).weight(.semibold))
            .foregroundStyle(Palette.ink)
            .lineLimit(1)
            .privacySensitiveInFeedback()
    }

    private func when(_ row: Row) -> some View {
        HStack(spacing: Metrics.xs) {
            Text(verbatim: row.when)
                .font(.app(.footnote))
                .monospacedDigit()
                .foregroundStyle(Palette.secondaryInk)
                .lineLimit(1)
                .privacySensitiveInFeedback()
            if case .chapter = row.kind { RowChevron() }
        }
        .fixedSize()
    }

    @ViewBuilder
    private func details(_ row: Row) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            if !row.summary.isEmpty {
                AmountSentenceText(row.summary)
                    .foregroundStyle(Palette.secondaryInk)
            }
            ForEach(Array(row.oneOffs.enumerated()), id: \.offset) { _, oneOff in
                AmountSentenceText(oneOff)
                    .foregroundStyle(Palette.ink)
            }
        }
        .font(.app(.subheadline))
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}
