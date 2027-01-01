import Glance
import Model
import Planner
import SwiftUI

// Today's hero (UI.md, "Today"): your last Monday on the app icon's dusk.
// On a wide page it's the way there from now, with what's on it.

/// The answer: the way to your last Monday where the page is wide enough
/// for it and there's a date, else the date alone; before there's an
/// answer, the next step. Today shows it, and so does the check-in once
/// it's saved.
struct TodayHero: View {
    let answer: RetirementAnswer?
    let plan: PlanDocument?
    let results: PlanResults?
    let today: CalendarDate
    /// The page's width inside its margins.
    let pageWidth: CGFloat

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if let answer, let plan {
            if pageWidth >= TodayWayCard.minimumWidth, !typeSize.isAccessibilitySize,
               let lastMonday = LastMonday(answer), lastMonday.date > today {
                TodayWayCard(answer: answer, lastMonday: lastMonday, plan: plan, results: results, today: today)
            } else {
                TodayAnswerCard(answer: answer, plan: plan, results: results, today: today)
            }
        } else {
            TodayPlanCard()
        }
    }
}

extension LastMondayMove {
    /// How the main plan's date moved since the check-in before the latest.
    @MainActor
    init?(_ answer: RetirementAnswer, of plan: PlanID, library: LibraryStore, plans: PlanStore) {
        guard let latest = library.latestCheckIn else { return nil }
        self.init(answer: answer, history: plans.recordedHeadlines(for: plan).map { AnswerPoint($0) },
                  latestCheckIn: latest)
    }
}

/// On the dusk: a calculation going on, or why the plan can't be calculated.
private struct AnswerStatus: View {
    let plan: PlanID

    @Environment(PlanStore.self) private var plans
    @Environment(\.locale) private var locale

    var body: some View {
        let ink = Color.white.opacity(0.85)
        if let progress = plans.progress(of: plan, .checkIn) ?? plans.progress(of: plan, .base) {
            HStack(spacing: Metrics.s) {
                ProgressView(value: min(1, max(0, progress.fraction)), total: 1)
                    .tint(ink)
                    .frame(maxWidth: 120)
                Text(verbatim: "Updating \(PlanRunText.overall(progress, locale: locale))")
                    .monospacedDigit()
            }
            .font(.app(.footnote))
            .foregroundStyle(ink)
        } else if let error = plans.errors[plan] {
            Label("Can't be calculated: \(error)", systemImage: "exclamationmark.triangle")
                .font(.app(.footnote))
                .foregroundStyle(ink)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
        }
    }
}

// MARK: - The answer

/// "Your last Monday", the date, and how sure, on the app icon's
/// dusk (UI.md, "Today"); the whole card opens the plan. In white: the day
/// and month in large type and the year under them in the sun's light,
/// "At 63 · in 9 of 10 futures", "About 25 years from now.", a chip with
/// how it moved since the check-in before, and a calculation going on or
/// why the plan can't be calculated; the horizon and the sun under them.
/// Beside tiles it fills their height, and the horizon stays at its
/// bottom.
struct TodayAnswerCard: View {
    let answer: RetirementAnswer
    let plan: PlanDocument
    var results: PlanResults?
    let today: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    #if os(iOS)
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    #endif
    /// The date's size; it grows with Dynamic Type, and shrinks only when
    /// the date wouldn't fit on one line.
    @ScaledMetric(relativeTo: .largeTitle) private var dateSize: CGFloat = 64

    /// A short screen (iPhone in landscape): the date on one line and less
    /// room for the horizon, so the card fits the screen's height.
    private var isShort: Bool {
        #if os(iOS)
        verticalSizeClass == .compact
        #else
        false
        #endif
    }

    init(answer: RetirementAnswer, plan: PlanDocument, results: PlanResults? = nil, today: CalendarDate) {
        self.answer = answer
        self.plan = plan
        self.results = results
        self.today = today
    }

    var body: some View {
        Button {
            navigation.showPlan()
        } label: {
            hero
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the plan")
    }

    /// The room under the words for the dusk's horizon and its sun.
    private var horizonRoom: CGFloat { isShort ? 90 : 150 }

    private var hero: some View {
        let lastMonday = LastMonday(answer)
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return VStack(alignment: .leading, spacing: Metrics.xs) {
            Text(lastMonday == nil ? "Can I retire yet?" : "Your last Monday")
                .font(.app(.subheadline).weight(.semibold))
                .opacity(0.85)
                .lineLimit(1)
            Group {
                if let lastMonday {
                    let layout = isShort ? AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
                        : AnyLayout(VStackLayout(alignment: .leading, spacing: 0))
                    layout {
                        Text(verbatim: lastMonday.date.dateValue
                            .formatted(.dateTime.day().month(.wide).locale(locale)))
                        Text(verbatim: String(lastMonday.date.year))
                            .foregroundStyle(DuskBackground.sunLight)
                    }
                    .font(.system(size: isShort ? dateSize * 0.7 : dateSize, weight: .heavy))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                    .padding(.top, Metrics.xs)
                    Text(verbatim: TodayText.ageAndFutures(lastMonday))
                        .font(.app(.headline))
                        .padding(.top, Metrics.s)
                    if let away = TodayText.away(lastMonday, today: today) {
                        Text(verbatim: away.capitalizedFirst + ".")
                            .font(.app(.subheadline))
                            .opacity(0.85)
                    }
                } else {
                    Text(verbatim: answer.canRetireNow ? "Yes" : "Not yet")
                        .font(.system(size: dateSize, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(verbatim: line)
                        .font(.app(.body))
                        .opacity(0.85)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .privacySensitiveInFeedback()
            if let move = LastMondayMove(answer, of: plan.id, library: library, plans: plans) {
                TodayMoveChip(move: move, onDusk: true)
                    .padding(.top, Metrics.s)
            }
            AnswerStatus(plan: plan.id)
                .padding(.top, Metrics.xs)
        }
        .foregroundStyle(.white)
        .padding(.top, 22)
        .padding(.horizontal, 22)
        .padding(.bottom, horizonRoom)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            DuskBackground(horizonHeight: horizonRoom)
                .clipShape(shape)
                .accessibilityHidden(true)
        }
        .contentShape(shape)
    }

    /// Without an age that works: whether you could stop today, and in how
    /// many futures.
    private var line: String {
        let futures = GlanceText.futures(answer.confidence)
        return answer.canRetireNow
            ? "You could stop working today, in \(futures) futures."
            : "No age works out in \(futures) futures yet. The plan shows what would change that."
    }
}

/// "2 weeks sooner since September" in a tinted capsule: blue when sooner,
/// orange when later, grey when it stayed; on Today's dusk, white.
struct TodayMoveChip: View {
    let move: LastMondayMove
    /// What it says, when not since when (the plan's levers).
    var words: String?
    /// White on a translucent capsule, for Today's dusk.
    var onDusk = false
    @Environment(\.locale) private var locale

    /// A move's colour: the accent when sooner, orange when later, grey
    /// when it stayed.
    static func color(of move: LastMondayMove) -> Color {
        move.isSame ? Palette.secondaryInk : move.isSooner ? Palette.accent : Palette.warning
    }

    var body: some View {
        let color = onDusk ? Color.white : Self.color(of: move)
        Label {
            Text(verbatim: words ?? GlanceText.move(move, relativeTo: .today(), locale: locale))
                .lineLimit(1)
                // The check-in's column on the iPad is narrow for "since November 2026".
                .minimumScaleFactor(0.8)
        } icon: {
            Image(systemName: move.isSame ? "equal" : move.isSooner ? "arrow.left" : "arrow.right")
        }
        .font(.app(.subheadline).weight(.semibold))
        .foregroundStyle(color)
        .padding(.horizontal, Metrics.m)
        .padding(.vertical, 6)
        .background(color.opacity(onDusk ? 0.18 : 0.12), in: Capsule())
        .privacySensitiveInFeedback()
    }
}

// MARK: - The way there

/// Something on the way to your last Monday: a milestone, or something the
/// plan pays for or gets once.
struct WayFlag: Hashable, Identifiable {
    var name: AmountSentence
    /// "mid 2029", "2031".
    var when: String
    var date: CalendarDate
    /// How far across the way it is, from 0 (now) to 1 (your last Monday).
    var share: Double

    var id: CalendarDate { date }

    /// What there's room for, in order: the plan's one-offs first, then the
    /// milestones by date, each only when it's far enough from the others,
    /// from now and from the end.
    static func flags(milestones: [ProjectedMilestone], events: [PlanEvent], from today: CalendarDate,
                      to lastMonday: CalendarDate, birthDate: CalendarDate?, text: PlanMilestoneText) -> [WayFlag] {
        let days = Double(today.days(to: lastMonday))
        guard days > 0 else { return [] }
        func flag(_ name: AmountSentence, _ when: String, _ date: CalendarDate) -> WayFlag? {
            guard date > today, date < lastMonday else { return nil }
            return WayFlag(name: name, when: when, date: date, share: Double(today.days(to: date)) / days)
        }
        let planned = events.filter(\.isInDeterministicRun).compactMap { event -> WayFlag? in
            guard let year = event.year(birthDate: birthDate),
                  let date = CalendarDate(year: year, month: event.month ?? 7, day: 1) else { return nil }
            return flag(AmountSentence(event.name), String(year), date)
        }
        let reached = milestones.compactMap { flag(text.name($0.milestone), PlanMilestoneText.when($0.date), $0.date) }
        var flags: [WayFlag] = []
        for flag in planned.sorted(by: { $0.date < $1.date }) + reached.sorted(by: { $0.date < $1.date }) {
            let isClear = flag.share >= edge && flag.share <= 1 - lastEdge
                && flags.allSatisfy { abs($0.share - flag.share) >= apart }
            if isClear { flags.append(flag) }
        }
        return flags.sorted { $0.date < $1.date }
    }

    /// How far flags are from each other, from now and from the end, so the
    /// words under them never touch on the narrowest card.
    private static let apart = 0.2, edge = 0.12, lastEdge = 0.2
}

extension PlanEvent {
    /// The year it's in; `nil` for an age without a birth date.
    fileprivate func year(birthDate: CalendarDate?) -> Int? {
        switch timing {
        case .year(let year): year
        case .age(let age): birthDate.map { $0.year + age }
        }
    }
}

/// The way from now to your last Monday (UI.md, "Today"), across a wide
/// page: the date and how sure over the sky, and under them the horizon
/// climbing from now, with what you have, past flags for milestones and
/// what the plan pays for, to the sun setting at your last Monday. The
/// whole card opens the plan.
private struct TodayWayCard: View {
    let answer: RetirementAnswer
    let lastMonday: LastMonday
    let plan: PlanDocument
    let results: PlanResults?
    let today: CalendarDate

    /// The narrowest page it has room on.
    static let minimumWidth: CGFloat = 640
    private static let height: CGFloat = 276

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        Button {
            navigation.showPlan()
        } label: {
            ZStack(alignment: .topLeading) {
                WayView(flags: flags, year: lastMonday.date.year, netWorth: library.valuator.netWorth(on: today).total)
                words
                    .padding(.vertical, 20)
                    .padding(.horizontal, Metrics.xl)
            }
            .frame(maxWidth: .infinity, minHeight: Self.height, maxHeight: Self.height)
            .foregroundStyle(.white)
            .background { DuskBackground.sky }
            .clipShape(shape)
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the plan")
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("Your last Monday")
                .font(.app(.subheadline).weight(.semibold))
                .opacity(0.9)
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Text(verbatim: lastMonday.date.dateValue.formatted(.dateTime.day().month(.wide).locale(locale)))
                Text(verbatim: String(lastMonday.date.year))
                    .foregroundStyle(DuskBackground.sunLight)
            }
            .font(.system(size: 50, weight: .heavy))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .privacySensitiveInFeedback()
            HStack(spacing: Metrics.m) {
                Text(verbatim: TodayText.ageAndFutures(lastMonday))
                    .font(.app(.subheadline).weight(.semibold))
                    .privacySensitiveInFeedback()
                if let move = LastMondayMove(answer, of: plan.id, library: library, plans: plans) {
                    TodayMoveChip(move: move, onDusk: true)
                }
                AnswerStatus(plan: plan.id)
            }
            .lineLimit(1)
            // Leaves the sun alone.
            .padding(.trailing, 160)
        }
    }

    private var flags: [WayFlag] {
        WayFlag.flags(milestones: TodayMilestones.of(plan, results: results, library: library, plans: plans).ahead,
                      events: plan.events, from: today, to: lastMonday.date,
                      birthDate: library.settings.person?.birthDate,
                      text: PlanMilestoneText(currency: library.baseCurrency, locale: locale))
    }
}

/// ``TodayWayCard``'s horizon with now, the flags and the sun, and the
/// words under them.
private struct WayView: View {
    let flags: [WayFlag]
    let year: Int
    let netWorth: Decimal

    /// Where now and your last Monday are across it.
    private static let now: CGFloat = 0.066, end: CGFloat = 0.879
    private static let sun: CGFloat = 124

    var body: some View {
        GeometryReader { proxy in
            let size = proxy.size
            let sunHeight = WayHorizon.height(at: Self.end) * size.height
            Circle()
                .fill(DuskBackground.sun(Self.sun))
                .frame(width: Self.sun, height: Self.sun)
                .position(x: Self.end * size.width, y: sunHeight - 0.35 * Self.sun / 2)
            WayHorizon(closesArea: true)
                .fill(DuskBackground.horizon)
            WayHorizon(closesArea: false)
                .stroke(DuskBackground.horizonLine, style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
            let start = point(0, in: size)
            Circle()
                .stroke(.white.opacity(0.45), lineWidth: 3)
                .frame(width: 22, height: 22)
                .position(start)
            Circle()
                .fill(.white)
                .frame(width: 12, height: 12)
                .position(start)
            label(at: start) {
                Text("Now")
            } detail: {
                AmountText(netWorth)
            }
            ForEach(flags) { flag in
                let foot = point(flag.share, in: size)
                WayFlagShape(isCloth: false)
                    .stroke(.white, lineWidth: 2)
                    .frame(width: 16, height: 24)
                    .position(x: foot.x + 8, y: foot.y - 12)
                WayFlagShape(isCloth: true)
                    .fill(DuskBackground.sunLight)
                    .frame(width: 16, height: 24)
                    .position(x: foot.x + 8, y: foot.y - 12)
                label(at: foot) {
                    AmountSentenceText(flag.name)
                } detail: {
                    Text(verbatim: flag.when)
                }
                .privacySensitiveInFeedback()
            }
            label(at: CGPoint(x: Self.end * size.width, y: sunHeight)) {
                Text("Your last Monday")
            } detail: {
                Text(verbatim: String(year)).privacySensitiveInFeedback()
            }
        }
    }

    /// The point of the horizon `share` of the way.
    private func point(_ share: Double, in size: CGSize) -> CGPoint {
        let x = Self.now + CGFloat(share) * (Self.end - Self.now)
        return CGPoint(x: x * size.width, y: WayHorizon.height(at: x) * size.height)
    }

    /// Two short lines under a point of the horizon.
    private func label(at point: CGPoint, @ViewBuilder title: () -> some View,
                       @ViewBuilder detail: () -> some View) -> some View {
        VStack(spacing: 1) {
            title()
                .font(.app(.footnote).weight(.semibold))
            detail()
                .font(.app(.caption))
                .foregroundStyle(DuskBackground.horizonLine)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(width: 128)
        .position(x: point.x, y: point.y + 34)
    }
}

/// The way's climbing horizon.
struct WayHorizon: Shape {
    var closesArea: Bool

    /// Its corners, as fractions of the card's width and height.
    static let corners: [(x: CGFloat, y: CGFloat)] = [
        (0, 0.84), (0.066, 0.804), (0.13, 0.812), (0.222, 0.743), (0.284, 0.768), (0.346, 0.681), (0.44, 0.721),
        (0.549, 0.609), (0.648, 0.652), (0.758, 0.529), (0.879, 0.58), (1, 0.428),
    ]

    /// How high it is at `x`, both as fractions, from the top.
    static func height(at x: CGFloat) -> CGFloat {
        guard let after = corners.firstIndex(where: { $0.x >= x }) else { return corners.last?.y ?? 0 }
        guard after > 0 else { return corners[0].y }
        let from = corners[after - 1], to = corners[after]
        return from.y + (to.y - from.y) * (x - from.x) / (to.x - from.x)
    }

    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.addLines(Self.corners.map { CGPoint(x: rect.minX + $0.x * rect.width, y: rect.minY + $0.y * rect.height) })
        if closesArea {
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
            path.closeSubpath()
        }
        return path
    }
}

/// A flag's pole on its frame's leading edge, or the cloth at its top.
private struct WayFlagShape: Shape {
    var isCloth: Bool

    func path(in rect: CGRect) -> Path {
        var path = Path()
        if isCloth {
            path.addLines([CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY + 5),
                           CGPoint(x: rect.minX, y: rect.minY + 11)])
            path.closeSubpath()
        } else {
            path.addLines([CGPoint(x: rect.minX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.minY)])
        }
        return path
    }
}
