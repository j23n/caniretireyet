import Glance
import Model
import SwiftUI
import WidgetKit

/// What a widget draws at one moment: the snapshot the app last wrote, and
/// the day, which the countdowns are worked out from.
struct GlanceEntry: TimelineEntry {
    var date: Date
    /// `nil` until the app has written one (it hasn't been opened since the
    /// widgets were added, or this build has no App Group).
    var snapshot: GlanceSnapshot?

    /// The entry's day.
    var today: CalendarDate { CalendarDate(date, in: .current) }
}

/// Reads the snapshot the app writes into the App Group (``AppGroup``). The
/// numbers only change when the app writes a new snapshot, which reloads
/// every widget; the countdowns change with the day, so the timeline has an
/// entry for each of the next days, starting at midnight.
struct GlanceProvider: TimelineProvider {
    /// Days the timeline reaches ahead before asking again.
    static let days = 7

    func placeholder(in context: Context) -> GlanceEntry {
        GlanceEntry(date: .now, snapshot: Self.madeUp())
    }

    /// The widget gallery shows made-up numbers, never yours.
    func getSnapshot(in context: Context, completion: @escaping (GlanceEntry) -> Void) {
        completion(GlanceEntry(date: .now, snapshot: context.isPreview ? Self.madeUp() : Self.stored()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<GlanceEntry>) -> Void) {
        let snapshot = Self.stored()
        let now = Date.now
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: now)
        let midnights = (1...Self.days).compactMap { calendar.date(byAdding: .day, value: $0, to: startOfToday) }
        let entries = [GlanceEntry(date: now, snapshot: snapshot)]
            + midnights.map { GlanceEntry(date: $0, snapshot: snapshot) }
        let next = midnights.last ?? now.addingTimeInterval(86_400)
        completion(Timeline(entries: entries, policy: .after(next)))
    }

    /// Made-up numbers, in the design the app shows: the new one until the
    /// app has written a snapshot.
    static func madeUp() -> GlanceSnapshot {
        var snapshot = GlanceSnapshot.placeholder()
        let written = stored()
        snapshot.usesNewDesign = written == nil ? true : written?.usesNewDesign
        return snapshot
    }

    /// The snapshot in the App Group's container, if the app has written one.
    static func stored() -> GlanceSnapshot? {
        AppGroup.snapshotURL.flatMap(GlanceFile.read(at:))
    }
}

extension GlanceSnapshot {
    /// Made-up numbers, for the widget gallery and while a widget loads:
    /// the mockups' 312.480 €, and a last Monday at 54, 15 years and 6
    /// months away, a year sooner than at the check-in before. The dates
    /// are around `today`, so the countdowns read as they would.
    static func placeholder(today: CalendarDate = .today()) -> GlanceSnapshot {
        let last = today.startOfMonth.adding(days: -1)
        let values: [Decimal] = [271_300, 268_900, 266_200, 273_600, 279_100, 276_400, 270_800, 281_500, 288_000,
                                 293_900, 301_200, 308_270, 312_480]
        let history = values.enumerated().map { index, value in
            GlancePoint(date: last.adding(months: index - (values.count - 1)).endOfMonth, value: value)
        }
        let change = NetWorthChange(from: history[history.count - 2].date, to: last, start: 308_270, markets: 2_950,
                                    saved: 1_500, other: -240, end: 312_480)
        let owned: [(String, String, Decimal)] = [
            ("cash", "Cash", 53_100), ("equity", "Equity", 182_400), ("gold", "Gold", 6_100),
            ("crypto", "Crypto", 40_100), ("other", "Other", 30_780),
        ]
        let allocation = owned.map { key, name, value in
            AllocationSlice(key: key, name: name, value: value, share: value.doubleValue / 312_480)
        }
        let ages = [55, 55, 55, 55, 55, 55, 55, 55, 54]
        let answers = ages.enumerated().map { index, age in
            AnswerPoint(date: last.adding(months: index - (ages.count - 1)).endOfMonth, earliestAge: age)
        }
        let stop = today.adding(months: 186).adding(days: 7)
        let answer = RetirementAnswer(confidence: 0.9, earliestAge: 54, earliestDate: stop,
                                      earliestMonday: stop.mondayOnOrBefore, targetAge: 55,
                                      sustainableSpending: 38_400, readiness: 0.58)
        return GlanceSnapshot(
            currency: .eur,
            netWorth: NetWorthGlance(date: last, total: 312_480, isComplete: true, sinceLastCheckIn: change,
                                     thisYear: 0.142, history: history),
            allocation: allocation,
            retirement: RetirementGlance(answer: answer, history: answers),
            checkIn: CheckInGlance(last: last, next: today.endOfMonth),
            milestone: MilestoneGlance(kind: .roundAmount, amount: 400_000, progress: 0.78,
                                       typically: today.adding(months: 20)),
            journey: JourneyGlance(birthDate: stop.adding(months: -12 * 54)), budget: .placeholder(today: today))
    }
}

extension BudgetGlance {
    /// Made-up numbers for this month: the mockups'.
    static func placeholder(today: CalendarDate) -> BudgetGlance {
        let spent: [(CategoryID, Decimal, Decimal)] = [
            ("home", 780, 780), ("groceries", 393, 565), ("eating-out", 154, 250), ("transport", 110, 150),
            ("health", 60, 110), ("shopping", 122, 170), ("travel", 140, 250), ("bills", 95, 180),
        ]
        let groups = spent.map { id, spent, budget in
            let group = SpendingCategory.builtIn.first { $0.id == id } ?? .unlisted(id)
            return GroupGlance(id: id, name: group.name, emoji: group.effectiveEmoji, color: group.effectiveColor,
                               spent: spent, budget: budget)
        }
        return BudgetGlance(month: today.yearMonth, groups: groups, kept: 1402,
                            spent: spent.reduce(0) { $0 + $1.1 }, budget: spent.reduce(0) { $0 + $1.2 })
    }
}

/// A widget's size: the home screen's (on the Mac, the desktop's) or the
/// lock screen's, which only iPhone and iPad have. Widgets name these, so
/// only this type knows which platform has which.
enum GlanceFamily: CaseIterable {
    case small, medium, large
    /// The lock screen's.
    case inline, circular, rectangular

    /// WidgetKit's family; `nil` for the lock screen's on the Mac.
    var widgetFamily: WidgetFamily? {
        switch self {
        case .small: return .systemSmall
        case .medium: return .systemMedium
        case .large: return .systemLarge
        #if os(iOS)
        case .inline: return .accessoryInline
        case .circular: return .accessoryCircular
        case .rectangular: return .accessoryRectangular
        #else
        case .inline, .circular, .rectangular: return nil
        #endif
        }
    }

    init(_ family: WidgetFamily) {
        self = Self.allCases.first { $0.widgetFamily == family } ?? .small
    }
}

extension Widget {
    /// A widget that draws the app's snapshot (``GlanceProvider``): `content`
    /// draws an entry in each of `families` this platform has, and a tap
    /// opens `link`.
    func glance<Content: View>(kind: String, name: LocalizedStringKey, description: LocalizedStringKey,
                               families: [GlanceFamily], link: GlanceLink,
                               @ViewBuilder content: @escaping (GlanceEntry, GlanceFamily) -> Content)
        -> some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: GlanceProvider()) { entry in
            GlanceFamilyReader { content(entry, $0) }
                .widgetURL(link.url)
        }
        .configurationDisplayName(name)
        .description(description)
        .supportedFamilies(families.compactMap(\.widgetFamily))
    }
}

/// Hands its content the family the widget is drawn in.
private struct GlanceFamilyReader<Content: View>: View {
    let content: (GlanceFamily) -> Content
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content(GlanceFamily(family))
    }
}
