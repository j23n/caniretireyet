import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// *What your plan says* (UI.md): four numbers on colored tiles, with what's
/// tried in them. Tapping one says what it means and what it depends on, in
/// a popover on the Mac and iPad and a sheet on iPhone.
struct PlanNumbers: View {
    let session: PlanSession
    let results: PlanResults
    let milestones: PlanMilestones?

    @State private var width: CGFloat = 0
    @State private var opened: PlanNumber?

    var body: some View {
        let numbers = PlanNumber.allCases.filter(isKnown)
        let slots = width >= 720 ? 4 : 2
        VStack(alignment: .leading, spacing: Metrics.s) {
            AheadHeading("What your plan says")
            VStack(spacing: Metrics.m) {
                ForEach(Array(stride(from: 0, to: numbers.count, by: slots)), id: \.self) { first in
                    EqualColumns(spacing: Metrics.m, equalHeights: true) {
                        ForEach(numbers[first..<min(first + slots, numbers.count)]) { tile($0) }
                    }
                }
            }
            .measuringPageWidth($width)
        }
    }

    private func isKnown(_ number: PlanNumber) -> Bool {
        switch number {
        case .afford: results.headline.sustainableSpending != nil
        case .coast: milestones?.knowsCoastAge == true
        case .needed: results.details.assetsNeeded?.outcome != nil
        case .left: results.details.focus.medianAtEnd != nil
        }
    }

    private func tile(_ number: PlanNumber) -> some View {
        Button {
            opened = number
        } label: {
            PlanNumberTile(number: number, results: results, coastAge: milestones?.coastAge, currency: session.currency)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Says what it depends on")
        .popover(isPresented: Binding { opened == number } set: { if !$0 { opened = nil } }) {
            PlanNumberDetail(number: number, session: session, results: results, milestones: milestones)
        }
    }
}

/// One of the four numbers of *What your plan says*.
enum PlanNumber: String, CaseIterable, Identifiable {
    case afford, coast, needed, left

    var id: String { rawValue }

    var emoji: String {
        switch self {
        case .afford: "🛍️"
        case .coast: "⛵️"
        case .needed: "🧮"
        case .left: "🏁"
        }
    }

    var title: String {
        switch self {
        case .afford: "Spending you can afford"
        case .coast: "If you stopped saving now"
        case .needed: "Needed to stop today"
        case .left: "Money left at the end"
        }
    }

    var tint: TileTint {
        switch self {
        case .afford: .butter
        case .coast: .mint
        case .needed: .sky
        case .left: .lilac
        }
    }
}

/// A number on its tile: its name, the figure and a few words.
private struct PlanNumberTile: View {
    let number: PlanNumber
    let results: PlanResults
    let coastAge: Int?
    let currency: CurrencyCode

    @Environment(\.locale) private var locale

    var body: some View {
        let words = PlanNumberWords(results: results, coastAge: coastAge, currency: currency, locale: locale)
        ColorTile(tint: number.tint) {
            TileLabel(number.title, emoji: number.emoji)
            Spacer(minLength: Metrics.m)
            AmountSentenceText(words.figure(number))
                .font(.figure)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .privacySensitiveInFeedback()
            TileCaption(verbatim: words.caption(number))
                .privacySensitiveInFeedback()
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The words of *What your plan says*.
struct PlanNumberWords {
    let results: PlanResults
    let coastAge: Int?
    let currency: CurrencyCode
    var locale: Locale = .current

    private var words: PlanWords { PlanWords(currency: currency, locale: locale) }
    private var futures: String { GlanceText.futures(results.headline.confidence) }

    func figure(_ number: PlanNumber) -> AmountSentence {
        switch number {
        case .afford: words.monthly(results.headline.sustainableSpending ?? 0)
        case .coast: AmountSentence(coastAge.map { "\($0)" } ?? "No age yet")
        case .needed: results.details.assetsNeeded.flatMap { PlanResultsText.neededToday($0, words: words) } ?? "None"
        case .left: words.amount(PlanResultsText.whole(results.details.focus.medianAtEnd ?? 0))
        }
    }

    func caption(_ number: PlanNumber) -> String {
        switch number {
        case .afford: "a month, in \(futures) futures"
        case .coast: coastAge == nil ? "works for stopping" : "is when you could stop"
        case .needed: share.map { "you have \($0)" } ?? "to last to \(results.details.endAge)"
        case .left: "typically, at \(results.details.endAge)"
        }
    }

    /// "9 of 10", also for "8 of 10" and "5 of 10", so the levels compare.
    static func outOf(_ level: Double) -> String {
        let tenths = (level * 10).rounded()
        return abs(level * 10 - tenths) < 0.001 ? "\(Int(tenths)) of 10" : GlanceText.futures(level)
    }

    /// "21%", or "80% or more".
    var share: String? {
        results.headline.readiness.map {
            AmountFormat.percent(Readiness.shown($0), digits: 0, locale: locale)
                + (results.headline.readinessIsLowerBound ? " or more" : "")
        }
    }

    /// "Your plan spends 4.167 €, so 321 € a month is spare."
    func spare(planned: Decimal) -> AmountSentence {
        let afford = ((results.headline.sustainableSpending ?? 0) / 12).rounded(scale: 0)
        let planned = planned.rounded(scale: 0)
        let start: AmountSentence = "Your plan spends \(words.amount(planned))"
        if afford > planned { return start + ", so \(words.amount(afford - planned)) a month is spare." }
        if afford < planned { return start + ", which is \(words.amount(planned - afford)) a month too much." }
        return start + ", which is just that."
    }

    /// "What you have would keep growing. You would work 14 years longer,
    /// but every month's pay would be yours to spend."
    func coasting() -> String {
        guard let coastAge else { return "What you have now wouldn’t grow to enough before the plan’s end." }
        let longer = results.headline.earliestAge.map { coastAge - $0 } ?? 0
        guard longer > 0 else {
            return "What you have would keep growing, and you could stop just as early."
        }
        return "What you have would keep growing. You would work \(Wording.count(longer, "year")) longer, but every "
            + "month’s pay would be yours to spend."
    }
}

// MARK: - What it depends on

/// A number of *What your plan says*, with what it depends on.
struct PlanNumberDetail: View {
    let number: PlanNumber
    let session: PlanSession
    let results: PlanResults
    let milestones: PlanMilestones?

    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials
    @Environment(PlusStore.self) private var plus
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    /// Spending you can afford when it has to work in fewer futures, a year.
    @State private var others: [Double: Decimal] = [:]

    private var words: PlanWords { PlanWords(currency: session.currency, locale: locale) }
    private var numberWords: PlanNumberWords {
        PlanNumberWords(results: results, coastAge: milestones?.coastAge, currency: session.currency, locale: locale)
    }

    var body: some View {
        ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(minWidth: 300, idealWidth: 372, maxWidth: 480)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "\(number.emoji) \(number.title)")
                    .font(.app(.headline))
                    .foregroundStyle(Palette.ink)
                    .accessibilityLabel(Text(verbatim: number.title))
                    .accessibilityAddTraits(.isHeader)
                note(subtitle)
            }
            VStack(alignment: .leading, spacing: 2) {
                AmountSentenceText(numberWords.figure(number))
                    .font(.app(.title).weight(.bold))
                    .foregroundStyle(Palette.ink)
                Text(verbatim: numberWords.caption(number))
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
            }
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .combine)
            switch number {
            case .afford: afford
            case .coast: coast
            case .needed: needed
            case .left: left
            }
        }
        .padding(Metrics.l)
        .padding(.top, Metrics.s)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var subtitle: String {
        let end = results.details.endAge
        return switch number {
        case .afford:
            "A month, \(PlanResultsText.spendingFrom(results, in: session.shownPlan) ?? "in retirement"), in today’s money"
        case .coast: "What your money does without you"
        case .needed: "To pay for every year to \(end), in \(GlanceText.futures(results.headline.confidence)) futures"
        case .left: "At \(end), in today’s money"
        }
    }

    // MARK: Spending you can afford

    /// How sure it could have to be: as the plan says, and less.
    private var levels: [Double] {
        let own = results.headline.confidence
        return [own] + [0.8, 0.5].filter { $0 < own - 0.04 }
    }

    @ViewBuilder
    private var afford: some View {
        let own = results.headline.confidence
        let yearly = results.headline.sustainableSpending ?? 0
        let planned = (session.shownPlan?.spending.retired ?? 0) / 12
        AmountSentenceText(numberWords.spare(planned: planned))
            .font(.app(.subheadline))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
        if levels.count > 1 {
            let most = max(yearly, others.values.max() ?? 0)
            Text("It depends on how sure you want to be")
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Palette.secondaryInk)
            ForEach(levels, id: \.self) { level in
                let amount = level == own ? yearly : others[level]
                bar(AmountSentence("In \(PlanNumberWords.outOf(level)) futures"), value: amount.map { words.monthly($0) },
                    share: most > 0 ? ((amount ?? 0) / most).doubleValue : 0, isOwn: level == own, tint: Palette.yellow)
            }
            .task(id: session.shownPlan) { await findOthers() }
        }
        trySpending(planned: planned, afford: yearly / 12)
    }

    /// "Try spending 4.450 €", on the lever's steps, when it's more than planned.
    @ViewBuilder
    private func trySpending(planned: Decimal, afford: Decimal) -> some View {
        let step = PlanLever.spending.step
        let amount = (afford.doubleValue / step).rounded(.down) * step
        if amount >= planned.doubleValue + step, library.canEdit {
            Divider()
            Button {
                plus.unlock(.tryChanges) {
                    trials.move(session.planID) { $0.setting(.spending, to: amount) }
                    dismiss()
                }
            } label: {
                AmountSentenceText("Try spending \(words.amount(Decimal(wholeNumber: amount)))")
                    .font(.app(.subheadline).weight(.semibold))
            }
            .buttonStyle(.borderless)
        }
    }

    /// Runs the plan for the lower levels, stopping at the same age, with
    /// the quick run's fewer futures.
    private func findOthers() async {
        guard var plan = session.shownPlan else { return }
        others = [:]
        plan.retirement.age = .age(results.details.sustainableSpendingAge ?? results.details.focus.age)
        for level in levels.dropFirst() {
            plan.simulation.confidence = Decimal(Int((level * 100).rounded())) / 100
            guard let found = try? await session.preview(plan, mode: .fast), !Task.isCancelled else { return }
            others[level] = found.headline.sustainableSpending
        }
    }

    // MARK: If you stopped saving now

    @ViewBuilder
    private var coast: some View {
        let now = results.details.currentAge
        let stop = results.headline.earliestAge
        let coastAge = milestones?.coastAge
        let pace = results.details.agesWithout.pace?.earliestAge
        let last = [stop, coastAge, pace].compactMap { $0 }.max() ?? now + 1
        let share = { (age: Int?) -> Double in
            age.map { Double($0 - now) / Double(max(1, last - now)) * 0.9 } ?? 0
        }
        let saving = results.details.focus.monthlySaving
        bar(saving.map { AmountSentence("Saving ") + words.amount($0) + " a month" } ?? "Saving as planned", value: age(stop),
            share: share(stop), isOwn: false, tint: Palette.accent)
        if results.details.agesWithout.pace != nil {
            bar("Saving as much as last year", value: age(pace), share: share(pace), isOwn: false, tint: Palette.accent)
        }
        bar("Saving nothing more", value: age(coastAge), share: share(coastAge), isOwn: true, tint: Palette.green)
        note(numberWords.coasting())
            .privacySensitiveInFeedback()
        if let milestones, let target = milestones.ladder.coastTarget {
            note(PlanMilestoneText.coastCaption(coastAge, target: target, reached: milestones.coastPointReached,
                                                asOf: library.asOfDate, locale: locale))
                .privacySensitiveInFeedback()
        }
    }

    private func age(_ age: Int?) -> AmountSentence {
        AmountSentence(age.map { "\($0)" } ?? "No age")
    }

    // MARK: Needed to stop today

    @ViewBuilder
    private var needed: some View {
        if let readiness = results.headline.readiness {
            let have = library.valuator.total(on: library.asOfDate, in: .planAssets).total
            VStack(spacing: Metrics.xs) {
                TileBar(progress: min(1, Readiness.shown(readiness)))
                    .tint(Palette.accent)
                HStack {
                    AmountSentenceText("You have \(words.amount(have))")
                    Spacer(minLength: Metrics.s)
                    Text(verbatim: numberWords.share ?? "")
                        .privacySensitiveInFeedback()
                }
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
            }
            .accessibilityElement(children: .combine)
        }
        let steps = shares
        if !steps.isEmpty {
            Text("On the way there, typically")
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Palette.secondaryInk)
            VStack(spacing: Metrics.s) {
                ForEach(steps) { step in
                    if step.id != steps.first?.id { Divider() }
                    HStack(alignment: .firstTextBaseline) {
                        AmountSentenceText(step.name)
                        Spacer(minLength: Metrics.s)
                        Text(verbatim: PlanMilestoneText.when(step.date))
                            .fontWeight(.semibold)
                            .privacySensitiveInFeedback()
                    }
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.ink)
                }
            }
        }
        note("It falls as you get older, because there are fewer years to pay for.")
    }

    private struct Share: Identifiable {
        var id: Double
        var name: AmountSentence
        var date: CalendarDate
    }

    /// The shares of what's needed still ahead: "Half, 926.000 €".
    private var shares: [Share] {
        (milestones?.ahead ?? []).compactMap { item in
            guard case .shareOfNeeded(let part, let whole) = item.milestone.kind else { return nil }
            return Share(id: Double(part) / Double(whole),
                         name: "\(PlanMilestoneText.shareName(part, whole)), \(words.amount(item.milestone.amount))",
                         date: item.date)
        }
    }

    // MARK: Money left at the end

    @ViewBuilder
    private var left: some View {
        if let end = results.portfolio.last {
            VStack(spacing: Metrics.s) {
                outcome("Things go well", "1 future in 4 ends above this", end.p75)
                Divider()
                outcome("Typical", nil, end.p50)
                Divider()
                outcome("Things go badly", "1 in 4 ends below this", end.p25)
                Divider()
                outcome("Things go very badly", end.p10 > 0 ? "1 in 10 ends below this" : "1 in 10 runs out", end.p10)
                Divider()
                outcome("Taxes from now to the end", "In total, typically", results.details.focus.lifetimeTaxes)
            }
        }
        note("There is this much because the plan has to survive the bad futures too.")
        trySpending(planned: (session.shownPlan?.spending.retired ?? 0) / 12,
                    afford: (results.headline.sustainableSpending ?? 0) / 12)
    }

    private func outcome(_ name: LocalizedStringKey, _ detail: LocalizedStringKey?, _ value: Double) -> some View {
        HStack(spacing: Metrics.s) {
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.ink)
                if let detail {
                    Text(detail)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            Spacer(minLength: Metrics.s)
            AmountText(PlanResultsText.whole(max(0, value)), currency: session.currency)
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Pieces

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.app(.footnote))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// A name and a value over a bar; a spinner until the value is known.
    private func bar(_ name: AmountSentence, value: AmountSentence?, share: Double, isOwn: Bool, tint: Color)
        -> some View {
        VStack(spacing: Metrics.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                AmountSentenceText(name)
                Spacer(minLength: Metrics.s)
                if let value {
                    AmountSentenceText(value).monospacedDigit()
                } else {
                    ProgressView().controlSize(.small)
                }
            }
            .font(.app(.subheadline).weight(isOwn ? .semibold : .regular))
            .foregroundStyle(Palette.ink)
            TileBar(progress: share)
                .tint(tint.opacity(isOwn ? 1 : 0.6))
        }
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
    }
}

#Preview("What your plan says") {
    PreviewResultsView { results in
        ForEach(PlanNumber.allCases) { number in
            PlanNumberTile(number: number, results: results, coastAge: 62, currency: .eur)
        }
    }
}
