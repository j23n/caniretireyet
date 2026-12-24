import Charts
import Model
import Planner
import SwiftUI

/// How the main plan is going (UI.md, "How it's going"): the day each month
/// found, how far it moved and what the app knows about why, and the
/// milestones around today.
struct GoingScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale

    private var plan: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let plan {
                    let history = plans.dayHistory(of: plan.id)
                    header(plan, history: history)
                    if history.entries.count > 1 {
                        MovesChart(moves: history.moves())
                            .calmCard()
                        months(history)
                    } else {
                        Text("Each month you finish keeps the day it found, so from the second one you see it move.")
                            .font(.app(.callout))
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                            .calmCard()
                    }
                    GoingMilestones(plan: plan)
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("How It's Going")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }

    private func header(_ plan: PlanDocument, history: StopDayHistory) -> some View {
        // The saved plan's day: what's being tried isn't how it's going.
        let title = StopDayShown.saved(plan.id, trials: trials, plans: plans).title(locale: locale)
        return VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: title ?? "No date yet")
                .font(.app(.largeTitle).bold())
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if let before = GoingWords.before(history, locale: locale) {
                Text(verbatim: before)
                    .font(.app(.title3))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func months(_ history: StopDayHistory) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            ForEach(Array(history.entries.suffix(12).reversed())) { entry in
                month(entry)
            }
        }
        .privacySensitiveInFeedback()
        .calmCard()
    }

    private func month(_ entry: StopDayHistory.Entry) -> some View {
        HStack(spacing: Metrics.m) {
            Image(systemName: GoingWords.symbol(entry.weeks))
                .font(.app(.callout).bold())
                .foregroundStyle((entry.weeks ?? 0) > 0 ? BlockTint(.orange).ink : Calm.quietInk)
                .frame(width: 40, height: 40)
                .background((entry.weeks ?? 0) > 0 ? BlockTint(.orange).surface : Calm.quiet, in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: GoingWords.month(entry.month, locale: locale))
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                if let why = GoingWords.causes(entry.causes, currency: library.settings.baseCurrency, locale: locale) {
                    AmountSentenceText(why)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            Text(verbatim: GoingWords.day(entry, locale: locale))
                .font(.app(.body).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(Text(verbatim: GoingWords.move(entry.weeks) ?? ""))
    }
}

/// Each month's move of the day: from where it was to where it went, later
/// up, against the first month's day.
private struct MovesChart: View {
    let moves: [StopDayHistory.Move]

    @Environment(\.locale) private var locale

    var body: some View {
        // A month that moved nothing still shows as a thin bar.
        let levels = moves.flatMap { [$0.from, $0.to] } + [0]
        let thin = Double((levels.max() ?? 0) - (levels.min() ?? 0)) * 0.015
        Chart {
            RuleMark(y: .value("First day", 0))
                .foregroundStyle(Palette.mutedInk)
                .lineStyle(StrokeStyle(lineWidth: 1))
                .accessibilityHidden(true)
            ForEach(moves) { move in
                let low = Double(min(move.from, move.to)), high = Double(max(move.from, move.to))
                BarMark(x: .value("Month", move.month.firstDay.dateValue, unit: .month),
                        yStart: .value("From", low == high ? low - thin : low),
                        yEnd: .value("To", low == high ? high + thin : high), width: .ratio(0.75))
                    .foregroundStyle(move.to > move.from ? BlockTint(.orange).solid : Calm.accent)
                    .cornerRadius(6)
                    .accessibilityLabel(Text(verbatim: GoingWords.month(move.month, locale: locale)))
                    .accessibilityValue(Text(verbatim: GoingWords.move(move.to - move.from) ?? ""))
            }
        }
        .chartYAxis(.hidden)
        .chartXAxis {
            AxisMarks(values: .stride(by: .month)) { _ in
                AxisValueLabel(format: .dateTime.month(.narrow).locale(locale), centered: true)
            }
        }
        .frame(height: 170)
        .privacySensitiveInFeedback()
    }
}

/// The milestones around today: the last two reached, the next with how far
/// there, and the two after it.
private struct GoingMilestones: View {
    let plan: PlanDocument

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(\.locale) private var locale

    var body: some View {
        let milestones = PlanMilestones(plan: plan, library: library.library, valuator: library.valuator,
                                        asOf: library.asOfDate, results: plans.results(of: plan.id),
                                        reached: plans.planProgress(of: plan.id, document: plan).reached)
        let words = PlanMilestoneText(currency: library.settings.baseCurrency, locale: locale)
        let next = milestones.next
        let reached = milestones.reached.suffix(2)
        let later = milestones.ahead.filter { $0.id != next?.milestone.id }.prefix(2)
        if !reached.isEmpty || next != nil {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Text("Milestones")
                    .font(.app(.title2).bold())
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: Metrics.l) {
                    ForEach(Array(reached)) { milestone in
                        row(words.name(milestone.milestone), symbol: "checkmark",
                            detail: AmountSentence("Reached in "
                                + GoingWords.monthAndYear(milestone.date, locale: locale)))
                    }
                    if let next {
                        VStack(alignment: .leading, spacing: Metrics.s) {
                            row(words.name(next.milestone), symbol: "flag",
                                detail: words.caption(next, date: milestones.nextDate))
                            ProgressView(value: next.progress)
                                .tint(Calm.accent)
                                .accessibilityLabel(Text(verbatim: words.progress(next)))
                        }
                    }
                    ForEach(Array(later)) { milestone in
                        row(words.name(milestone.milestone), symbol: "circle",
                            detail: AmountSentence("Typically by " + PlanMilestoneText.when(milestone.date)))
                    }
                }
                .calmCard()
            }
            .privacySensitiveInFeedback()
        }
    }

    private func row(_ name: AmountSentence, symbol: String, detail: AmountSentence?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.m) {
            Image(systemName: symbol)
                .foregroundStyle(Calm.link)
                .frame(width: 24)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                AmountSentenceText(name)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                if let detail {
                    AmountSentenceText(detail)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// The words of ``GoingScreen``.
enum GoingWords {
    /// "In January it was 15 August 2044"; `nil` with one month alone.
    static func before(_ history: StopDayHistory, locale: Locale = .current) -> String? {
        guard let first = history.reference, let last = history.entries.last else { return nil }
        let month = first.month.year == last.month.year ? AmountFormat.monthName(first.month.firstDay, locale: locale)
            : monthAndYear(first.month.firstDay, locale: locale)
        return switch first.day {
        case .monday(let date): "In \(month) it was \(AmountFormat.longDate(date, locale: locale))"
        case .now: "In \(month) you could stop at once"
        case .never: "In \(month) there was no date"
        }
    }

    /// "November", or "November 2025" in another year.
    static func month(_ month: YearMonth, today: CalendarDate = .today(), locale: Locale = .current) -> String {
        month.year == today.year ? AmountFormat.monthName(month.firstDay, locale: locale)
            : monthAndYear(month.firstDay, locale: locale)
    }

    static func monthAndYear(_ date: CalendarDate, locale: Locale = .current) -> String {
        date.dateValue.formatted(.dateTime.month(.wide).year().locale(locale))
    }

    /// "21 Mar 2044", "No date".
    static func day(_ entry: StopDayHistory.Entry, locale: Locale = .current) -> String {
        switch entry.day {
        case .monday(let date): AmountFormat.mediumDate(date, locale: locale)
        case .now: "At once"
        case .never: "No date"
        }
    }

    /// An arrow for sooner (down, as on the chart) and later.
    static func symbol(_ weeks: Int?) -> String {
        guard let weeks, weeks != 0 else { return "equal" }
        return weeks < 0 ? "arrow.down" : "arrow.up"
    }

    /// "8 weeks sooner", "The same day".
    static func move(_ weeks: Int?) -> String? {
        guard let weeks else { return nil }
        if weeks == 0 { return "The same day" }
        return "\(StopWords.length(ofWeeks: abs(weeks))) \(weeks < 0 ? "sooner" : "later")"
    }

    /// What moved with the day: "The plan changed, and you added 1.402 €".
    static func causes(_ causes: [StopDayHistory.Cause], currency: CurrencyCode, locale: Locale = .current)
        -> AmountSentence? {
        func text(_ amount: Decimal) -> String {
            AmountFormat.amount(abs(amount), currency: currency, locale: locale)
        }
        let parts = causes.map { cause -> AmountSentence in
            switch cause {
            case .plan: "the plan changed"
            case .calculations: "the app calculates differently"
            case .saved(let amount):
                amount > 0 ? "you added \(amount: text(amount))" : "you took out \(amount: text(amount))"
            case .markets(let amount):
                amount > 0 ? "markets added \(amount: text(amount))" : "markets took \(amount: text(amount))"
            }
        }
        guard !parts.isEmpty else { return nil }
        return parts.joined(separator: ", ").capitalizedFirst
    }
}

#Preview("How it's going") {
    NavigationStack { GoingScreen() }.previewEnvironment()
}
