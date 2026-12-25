import Glance
import Model
import Planner
import SwiftUI

/// A stop on the way (UI.md, "Milestones"): a milestone reached or ahead,
/// now, or your last Monday.
struct MilestoneStop: Identifiable {
    enum Kind: Equatable {
        case reached, now, ahead, lastMonday
    }

    var id: String
    var kind: Kind
    var emoji: String
    var tint: TileTint
    /// "Aug 2026", "Now", "early 2027".
    var when: String
    /// "400.000 €", "10 years".
    var title: AmountSentence
    /// "of spending", "95% there", "at 51".
    var detail: String?

    /// The stops in order: `reached`'s last ones, now, then those ahead and
    /// your last Monday, those that come after it too. No more than `most`,
    /// when that's given, with your last Monday always among them.
    static func all(_ milestones: PlanMilestones, netWorth: Decimal, lastMonday: LastMonday?, most: Int? = nil,
                    text: PlanMilestoneText) -> [MilestoneStop] {
        let locale = text.locale
        let next = milestones.next
        var reached = milestones.reached.sorted { $0.date < $1.date }.map { reached in
            stop(reached.milestone, .reached, when: GlanceText.shortMonthAndYear(reached.date, locale: locale),
                 progress: nil, text: text)
        }
        let monday = lastMonday.map { lastMonday in
            MilestoneStop(id: "last-monday", kind: .lastMonday, emoji: "🌅", tint: .peach,
                          when: GlanceText.shortLastMonday(lastMonday.date, locale: locale), title: "Last Monday",
                          detail: "at \(lastMonday.age)")
        }
        func ahead(_ milestones: [ProjectedMilestone]) -> [MilestoneStop] {
            milestones.map { item in
                stop(item.milestone, .ahead, when: PlanMilestoneText.when(item.date),
                     progress: item.id == next?.milestone.id ? next?.progress : nil, text: text)
            }
        }
        var before = milestones.ahead, after: [ProjectedMilestone] = []
        if let day = lastMonday?.date {
            before = milestones.ahead.filter { $0.date < day }
            after = milestones.ahead.filter { $0.date >= day }
        }
        if let most {
            // Now and your last Monday, then up to three reached, and the
            // soonest ahead for the rest.
            let room = most - 1 - (monday == nil ? 0 : 1)
            reached = Array(reached.suffix(min(3, room)))
            before = Array(before.prefix(room - reached.count))
            after = Array(after.prefix(room - reached.count - before.count))
        }
        let now = MilestoneStop(id: "now", kind: .now, emoji: "", tint: .sky, when: "Now",
                                title: .amount(AmountFormat.amount(netWorth, currency: text.currency, locale: locale)))
        return reached + [now] + ahead(before) + [monday].compactMap { $0 } + ahead(after)
    }

    private static func stop(_ milestone: Milestone, _ kind: Kind, when: String, progress: Double?,
                             text: PlanMilestoneText) -> MilestoneStop {
        let words: (AmountSentence, String?) = switch milestone.kind {
        case .roundAmount: (text.name(milestone), nil)
        case .yearsOfSpending(let years): (AmountSentence(years == 1 ? "A year" : "\(years) years"), "of spending")
        case .shareOfNeeded(let share, let of):
            (AmountSentence(PlanMilestoneText.shareName(share, of)), "of what you need")
        case .crossover: ("Crossover", "growth matches saving")
        case .coastPoint: ("Coast point", "you could stop saving")
        }
        let there = progress.map {
            "\(AmountFormat.percent(min($0, 0.99), digits: 0, locale: text.locale)) there"
        }
        return MilestoneStop(id: milestone.id, kind: kind, emoji: milestone.tileEmoji, tint: milestone.tileTint,
                             when: when, title: words.0, detail: there ?? words.1)
    }
}

/// *Milestones* on So far (UI.md, "Milestones"): the way from those reached
/// to your last Monday, on a line. A wide page has the nearest across it;
/// on iPhone it scrolls sideways, and opens on now.
struct MilestoneTimelineCard: View {
    let stops: [MilestoneStop]
    /// Whether they all fit across the page.
    let isWide: Bool
    /// Opens every milestone, with what they mean.
    let explain: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            HStack(spacing: Metrics.s) {
                Text("Milestones")
                    .font(.app(.headline))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Metrics.s)
                Button("What they mean", action: explain)
                    .buttonStyle(.plain)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.accent)
            }
            .padding(.horizontal, Metrics.l)
            if isWide {
                EqualColumns(spacing: 0) { line }
                    .padding(.horizontal, Metrics.s)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 0) {
                            line.frame(width: 112)
                        }
                        .padding(.horizontal, Metrics.s)
                    }
                    .onAppear { proxy.scrollTo("now", anchor: .center) }
                }
            }
        }
        .padding(.vertical, Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
    }

    private var line: some View {
        ForEach(Array(stops.enumerated()), id: \.element.id) { index, stop in
            MilestoneStopView(stop: stop, before: index > 0 ? stops[index - 1].kind : nil,
                              hasNext: index < stops.count - 1)
                .id(stop.id)
        }
    }
}

/// A stop: its emoji on the line, when, and what it is.
private struct MilestoneStopView: View {
    let stop: MilestoneStop
    /// What the stop before it is; `nil` for the first.
    let before: MilestoneStop.Kind?
    let hasNext: Bool

    var body: some View {
        VStack(spacing: 2) {
            HStack(spacing: 0) {
                segment(isBehind: stop.kind == .reached || stop.kind == .now)
                    .opacity(before == nil ? 0 : 1)
                mark
                segment(isBehind: stop.kind == .reached)
                    .opacity(hasNext ? 1 : 0)
            }
            .frame(height: 46)
            .accessibilityHidden(true)
            words
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .frame(maxWidth: .infinity)
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
    }

    /// When, and what it is: a detail too long for its column takes more
    /// lines, and none runs into the next stop's.
    private var words: some View {
        VStack(spacing: 2) {
            Text(verbatim: stop.when)
                .font(.app(.caption).weight(stop.kind == .now ? .semibold : .regular))
                .foregroundStyle(stop.kind == .now ? Palette.accent : Palette.secondaryInk)
            AmountSentenceText(stop.title)
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Palette.ink)
            Text(verbatim: stop.detail ?? " ")
                .font(.app(.caption2))
                .foregroundStyle(Palette.secondaryInk)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(1)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 3)
    }

    /// The line on either side: solid behind you, dashed ahead.
    private func segment(isBehind: Bool) -> some View {
        Canvas { context, size in
            var path = Path()
            path.move(to: CGPoint(x: 0, y: size.height / 2))
            path.addLine(to: CGPoint(x: size.width, y: size.height / 2))
            context.stroke(path, with: .color(isBehind ? Palette.accent : Palette.mutedInk),
                           style: StrokeStyle(lineWidth: isBehind ? 2 : 1.5, dash: isBehind ? [] : [5, 4]))
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private var mark: some View {
        if stop.kind == .now {
            Circle()
                .fill(Palette.accent)
                .frame(width: 16, height: 16)
                .padding(5)
                .background(Palette.accent.opacity(0.2), in: Circle())
        } else {
            Text(verbatim: stop.emoji)
                .font(.system(size: 18))
                .frame(width: 36, height: 36)
                .background(stop.tint.surface, in: Circle())
                .padding(4)
                .overlay {
                    if stop.kind == .reached { Circle().strokeBorder(Palette.accent, lineWidth: 2) }
                }
        }
    }
}
