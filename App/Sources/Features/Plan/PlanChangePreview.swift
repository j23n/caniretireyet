import Glance
import Model
import Planner
import SwiftUI

// *With this change* (UI.md, "With this change"): what a change does to the
// plan before it's made, under the form that makes it. The What if sheet
// shows the levers' what-if this way, and every edit sheet its edited copy
// of the plan.

/// How far a change moves your last Monday, in months: "10 months sooner",
/// "A year later", "Same date".
struct PlanDateMove: Hashable {
    /// Months later; below zero when sooner, 0 when it didn't move.
    let months: Int

    /// The move from `base`'s last Monday to `changed`'s; `nil` when either
    /// has no date (you could stop today, or no age works out).
    init?(from base: RetirementAnswer, to changed: RetirementAnswer) {
        let (base, changed) = Self.alike(base, changed)
        guard let before = LastMonday(base), let after = LastMonday(changed) else { return nil }
        months = (after.date.year - before.date.year) * 12 + after.date.month - before.date.month
    }

    /// The two answers with dates found the same way. A quick run doesn't
    /// look for the exact Monday, so beside one both go by the birthday of
    /// the earliest age.
    static func alike(_ base: RetirementAnswer, _ changed: RetirementAnswer) -> (RetirementAnswer, RetirementAnswer) {
        guard base.earliestMonday == nil || changed.earliestMonday == nil else { return (base, changed) }
        var (base, changed) = (base, changed)
        base.earliestMonday = nil
        changed.earliestMonday = nil
        return (base, changed)
    }

    var words: String {
        guard months != 0 else { return "Same date" }
        let count = abs(months)
        let span: String = if count % 12 == 0 {
            count == 12 ? "A year" : "\(count / 12) years"
        } else {
            count == 1 ? "A month" : "\(count) months"
        }
        return "\(span) \(months < 0 ? "sooner" : "later")"
    }
}

/// How far a change moved the date, as a small capsule: green when sooner,
/// amber when later, grey when the same.
struct PlanMoveChip: View {
    let move: PlanDateMove

    var body: some View {
        let months = move.months
        let color = months == 0 ? Palette.secondaryInk : months < 0 ? Palette.positive : Palette.warning
        Label {
            Text(verbatim: move.words)
                .lineLimit(1)
        } icon: {
            Image(systemName: months == 0 ? "equal" : months < 0 ? "arrow.left" : "arrow.right")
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

/// *With this change*: your last Monday with the change and how far it
/// moved ("10 months sooner", "Was 27 March 2051, at 63."), the plan's
/// chart with the change, the plan as it is dashed under it, then tiles for
/// how sure, saving and spending a month and what's left at the end, each
/// with how it moved in a capsule. Before a change, the same for the plan
/// as it is, without the capsules, so the chart is there to follow the
/// first edit. While the change's results are being worked out, the last
/// ones dim.
struct PlanChangeSummary: View {
    let session: PlanSession
    /// The results with the change; `nil` until they're worked out.
    let changed: PlanResults?
    /// The plan with the change, whose chapters the chart shows.
    let document: PlanDocument?
    /// Whether newer results are being worked out.
    var isUpdating = false
    /// Why the change can't be worked out.
    var error: String?
    /// What the chart calls the change: "With the change", "With the levers".
    var label = "With the change"
    /// What to do to see a change, under the plan as it is.
    var hint = "Change something above to see what it does to your date."

    @Environment(\.locale) private var locale

    private var base: PlanResults? { session.baseResults }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            if let changed, let plan = session.plan {
                answer(changed, plan: document ?? plan, against: base)
                    .opacity(isUpdating ? Metrics.dimmedOpacity : 1)
                chart(plan: document ?? plan, results: changed, against: base)
                    .opacity(isUpdating ? Metrics.dimmedOpacity : 1)
                tiles(changed, plan: document ?? plan, against: base)
                    .opacity(isUpdating ? Metrics.dimmedOpacity : 1)
            } else if error == nil, let base, let plan = session.plan {
                answer(base, plan: plan, against: nil)
                chart(plan: plan, results: base, against: nil)
                    .opacity(isUpdating ? Metrics.dimmedOpacity : 1)
                tiles(base, plan: plan, against: nil)
                    .opacity(isUpdating ? Metrics.dimmedOpacity : 1)
            } else if let error {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            } else if isUpdating {
                HStack(spacing: Metrics.s) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Working out what it does…")
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                }
            } else {
                Text(hint)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The plan's chart for `results`, with `against`'s typical future
    /// dashed under it.
    private func chart(plan: PlanDocument, results: PlanResults, against: PlanResults?) -> some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            DecadesLegend(compared: against == nil ? nil : "As it is", changed: label)
            DecadesChart(plan: plan, results: results, compared: against, today: .today(), chartHeight: 210)
        }
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    // MARK: Your last Monday

    /// The date `changed` gives, with how far it moved from `against` and
    /// what `against` said; without `against` (the plan as it is), the hint,
    /// or that the change is being worked out. With an age set in `plan`, the
    /// day work stops then too, which is the one the chart has.
    private func answer(_ changed: PlanResults, plan: PlanDocument, against: PlanResults?) -> some View {
        let compared = against.map { PlanDateMove.alike($0.headline, changed.headline) }
        let headline = compared?.1 ?? changed.headline
        let move = compared.flatMap { PlanDateMove(from: $0.0, to: $0.1) }
        return VStack(alignment: .leading, spacing: Metrics.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                Text(PlanResultsText.dayTitle(in: plan))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                Spacer(minLength: Metrics.s)
                if isUpdating {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Updating")
                }
                if let move {
                    PlanMoveChip(move: move)
                }
            }
            Text(verbatim: Self.dateAndAge(headline, locale: locale))
                .font(.figure)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .privacySensitiveInFeedback()
            if let set = PlanResultsText.setAge(in: plan, results: changed, locale: locale) {
                Text(verbatim: set)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            }
            if let was = compared?.0 {
                Text(verbatim: "Was \(Self.dateAndAge(was, locale: locale)).")
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            } else {
                Text(isUpdating ? "Working out what it does…" : hint)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, Metrics.xs)
        .accessibilityElement(children: .combine)
    }

    /// "2 June 2050, at 62", "You could stop today", "Not yet".
    static func dateAndAge(_ answer: RetirementAnswer, locale: Locale) -> String {
        if let lastMonday = LastMonday(answer) {
            return "\(GlanceText.lastMonday(lastMonday.date, locale: locale)), at \(lastMonday.age)"
        }
        return answer.canRetireNow ? "You could stop today" : "Not yet"
    }

    // MARK: Tiles

    /// How many futures last when work stops at `age` in `results`, so the
    /// pill compares the same age even when the change moves it.
    static func success(of results: PlanResults?, at age: Int) -> Double? {
        guard let results else { return nil }
        if results.details.focus.age == age, let success = results.details.focus.success { return success }
        return results.successByAge.first { $0.age == age }?.success
    }

    /// The tiles for `changed`, each with how it moved from `against` in a
    /// capsule; none without `against`.
    private func tiles(_ changed: PlanResults, plan: PlanDocument, against: PlanResults?) -> some View {
        let focus = changed.details.focus
        let was = against?.details.focus
        let currency = session.currency
        return TileGrid {
            if let success = focus.success {
                PlanChangeTile(tint: .sky, title: "How sure", emoji: "🎯",
                               figure: .text(PlanChangeTile.inTen(success)),
                               caption: changed.stopsOnTheAnswer(in: plan) ? "stopping then"
                                   : "stopping at \(focus.age)",
                               change: Self.success(of: against, at: focus.age).map {
                                   PlanChangeTile.Change.share(from: $0, to: success)
                               })
                    .tileSize(.small)
            }
            if let saving = focus.monthlySaving {
                PlanChangeTile(tint: .mint, title: "Saved a month", emoji: "💰", figure: .amount(saving),
                               caption: "while working", currency: currency,
                               change: was?.monthlySaving.map { PlanChangeTile.Change.amount(saving - $0, good: nil) })
                    .tileSize(.small)
            }
            if let spending = changed.headline.sustainableSpending {
                let from = PlanResultsText.spendingFrom(changed, in: plan)
                let before = against?.headline.sustainableSpending
                PlanChangeTile(tint: .butter, title: "You could spend", emoji: "🛍️", figure: .amount(spending / 12),
                               caption: "a month" + (from.map { " \($0)" } ?? ""), currency: currency,
                               change: before.map { PlanChangeTile.Change.amount((spending - $0) / 12, good: true) })
                    .tileSize(.small)
            }
            if let left = focus.medianAtEnd {
                let leftAmount = Decimal(wholeNumber: left)
                PlanChangeTile(tint: .peach, title: "Money left at the end", emoji: "🏁",
                               figure: .amount(leftAmount), caption: "at \(changed.details.endAge), typically",
                               currency: currency,
                               change: was?.medianAtEnd.map {
                                   PlanChangeTile.Change.amount(leftAmount - Decimal(wholeNumber: $0), good: true)
                               })
                    .tileSize(.small)
            }
        }
    }
}

/// One of *With this change*'s tiles: its title, its figure with the
/// change, a few words under it, and how it moved from the plan as it is
/// in a capsule ("▲ 500 €", "Same as now"), green when that's good news,
/// orange when not, the tile's ink when it's neither.
struct PlanChangeTile: View {
    enum Figure {
        case text(String)
        case amount(Decimal)
    }

    enum Change {
        /// A share of futures, from one to the other.
        case share(from: Double, to: Double)
        /// An amount more, or less below zero; `good` says whether more is
        /// good news (`nil`: neither).
        case amount(Decimal, good: Bool?)
    }

    let tint: TileTint
    let title: String
    let emoji: String
    let figure: Figure
    let caption: String
    var currency: CurrencyCode = .eur
    let change: Change?

    @Environment(\.locale) private var locale

    var body: some View {
        ColorTile(tint: tint) {
            TileLabel(title, emoji: emoji)
            Spacer(minLength: Metrics.s)
            switch figure {
            case .text(let text):
                Text(verbatim: text)
                    .font(.figure)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .privacySensitiveInFeedback()
            case .amount(let amount):
                AmountText(amount, currency: currency, tabular: false)
                    .font(.figure)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            TileCaption(verbatim: caption)
                .privacySensitiveInFeedback()
            if let change {
                pill(change)
                    .padding(.top, Metrics.s)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func pill(_ change: Change) -> some View {
        let (text, direction, good, isAmount) = Self.words(change, currency: currency, locale: locale)
        let color: Color = direction == 0 || good == nil ? tint.ink
            : (direction > 0) == good ? Palette.positive : Palette.orangeStroke
        Text(verbatim: text)
            .font(.app(.footnote).weight(.semibold))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, Metrics.xs)
            .background(Palette.card.opacity(0.75), in: Capsule())
            .privacySensitive(isAmount && direction != 0)
            .privacySensitiveInFeedback()
    }

    /// The capsule's words, which way it moved, whether more is good, and
    /// whether the words are an amount.
    static func words(_ change: Change, currency: CurrencyCode, locale: Locale)
        -> (text: String, direction: Int, good: Bool?, isAmount: Bool) {
        switch change {
        case .share(let from, let to):
            let before = Self.tenths(from)
            let after = Self.tenths(to)
            guard before != after else { return ("Same as now", 0, true, false) }
            return ("\(after > before ? "▲" : "▼") from \(Self.inTen(from))", after > before ? 1 : -1, true, false)
        case .amount(let difference, let good):
            let whole = difference.rounded(scale: 0)
            guard whole != 0 else { return ("Same as now", 0, good, false) }
            let amount = AmountFormat.amount(abs(whole), currency: currency, locale: locale)
            return ("\(whole > 0 ? "▲" : "▼") \(amount)", whole > 0 ? 1 : -1, good, true)
        }
    }

    /// A share of futures in tenths, as the plan says it: 9 for 0.9.
    static func tenths(_ share: Double) -> Int {
        PlanTimelineText.tenths(share)
    }

    /// "9 in 10".
    static func inTen(_ share: Double) -> String {
        "\(tenths(share)) in 10"
    }
}

// MARK: - Working out a change

/// Works out *With this change* for an edited copy of the plan: the
/// results the engine kept for it at once, else, once the form rests for a
/// moment, a quick estimate, then every run. A newer copy replaces the
/// one being worked out. The plan as it is needs nothing worked out.
struct PlanChangePreview: View {
    let session: PlanSession
    /// The plan with the change; `nil`, or the plan as it is, before a change.
    let candidate: PlanDocument?

    @State private var results: PlanResults?
    @State private var resultsFor: PlanDocument?
    @State private var isUpdating = false
    @State private var error: String?

    /// How long the form rests before the change is worked out.
    private static let delay: Duration = .milliseconds(250)

    private var changed: PlanDocument? {
        guard let candidate, candidate != session.plan else { return nil }
        return candidate
    }

    var body: some View {
        PlanChangeSummary(session: session, changed: changed == nil ? nil : results, document: changed,
                          isUpdating: isUpdating || (changed != nil && error == nil && resultsFor != changed),
                          error: changed == nil ? nil : error)
            .task(id: changed) { await workOut(changed) }
    }

    private func workOut(_ document: PlanDocument?) async {
        error = nil
        guard let document else {
            isUpdating = false
            return
        }
        if let kept = await session.cachedPreview(document) {
            guard !Task.isCancelled else { return }
            results = kept
            resultsFor = document
            isUpdating = kept.mode != .full
            if kept.mode == .full { return }
        }
        isUpdating = true
        try? await Task.sleep(for: Self.delay)
        guard !Task.isCancelled else { return }
        do {
            if resultsFor != document {
                let quick = try await session.preview(document, mode: .fast)
                guard !Task.isCancelled else { return }
                results = quick
                resultsFor = document
            }
            let full = try await session.preview(document, mode: .full)
            guard !Task.isCancelled else { return }
            results = full
            resultsFor = document
            isUpdating = false
        } catch is CancellationError {
            return
        } catch {
            guard !Task.isCancelled else { return }
            // An earlier copy's results would show over the error.
            results = nil
            resultsFor = nil
            self.error = PlanStore.describe(error)
            isUpdating = false
        }
    }
}
