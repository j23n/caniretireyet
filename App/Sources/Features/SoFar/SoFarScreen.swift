import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// So far (UI.md, "So far"): how you've been doing, from your own records,
/// always against the main plan, one year at a time: the chosen year's chart
/// against what you planned in January; its tiles; what of its pay was
/// saved, by month or by year; the year month by month; and the milestones
/// on the way to your last Monday.
struct SoFarScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans

    init() {}

    /// The main plan, else the first.
    private var plan: PlanDocument? {
        library.mainPlan ?? library.sortedPlans.first
    }

    var body: some View {
        Group {
            if let plan, !library.hasNoAccounts {
                SoFarContentView(planID: plan.id, library: library, plans: plans)
                    .id(plan.id)
            } else {
                ContentUnavailableView {
                    Label("Nothing to show yet", systemImage: AppSymbol.soFar)
                } description: {
                    Text(library.hasNoAccounts
                         ? "So far starts with your first values. Import a file to add them."
                         : "So far follows your main plan. Create one first.")
                }
                .background(Palette.page)
            }
        }
        .navigationTitle("So far")
    }
}

/// So far for one plan: its session, the page, and the eye in the bar.
private struct SoFarContentView: View {
    let planID: PlanID

    @Environment(LibraryStore.self) private var library
    @State private var session: PlanSession

    init(planID: PlanID, library: LibraryStore, plans: PlanStore) {
        self.planID = planID
        _session = State(initialValue: PlanSession(planID: planID, library: library, plans: plans))
    }

    var body: some View {
        SoFarView(session: session)
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    HideAmountsButton()
                }
            }
            .task(id: library.revision) {
                await session.refresh()
            }
            .onDisappear { session.saveNow() }
    }
}

/// So far's page (UI.md, "So far"): one year at a time.
struct SoFarView: View {
    let session: PlanSession

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    /// The year chosen; the latest when `nil`.
    @State private var selectedYear: Int?
    @State private var showsAllMilestones = false
    @State private var width: CGFloat = 0

    /// The narrowest page with *In and out* and *Month by month* beside each
    /// other, and the tiles in one row.
    private static let twoColumns: CGFloat = 640

    private var isWide: Bool { layout.isWide }

    private var milestoneText: PlanMilestoneText {
        PlanMilestoneText(currency: library.baseCurrency, locale: locale)
    }

    /// The year's card, which a year in *In and out* scrolls back to.
    private static let yearCard = "year"

    var body: some View {
        let progress = session.progress
        let timeline = PlanProgressTimeline(progress, text: milestoneText)
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.m) {
                    content(timeline, history: progress.history) { year in
                        selectedYear = year
                        withAnimation(.snappy) { proxy.scrollTo(Self.yearCard, anchor: .top) }
                    }
                }
                .padding(.horizontal, layout.gutter)
                .padding(.vertical, isWide ? layout.gutter : Metrics.s)
                .frame(maxWidth: isWide ? Metrics.wideReadableWidth : Metrics.readableWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
                .measuringPageWidth($width)
            }
            .onChange(of: navigation.soFarOpening, initial: true) { _, opening in
                guard let opening else { return }
                selectedYear = opening.year
                navigation.soFarOpening = nil
            }
        }
        .background(Palette.page)
        .sheet(isPresented: $showsAllMilestones) {
            allMilestones
        }
    }

    @ViewBuilder
    private func content(_ timeline: PlanProgressTimeline, history: PlanAnswerHistory,
                         selectYear: @escaping (Int) -> Void) -> some View {
        let cards = timeline.cards
        let index = selectedYear.flatMap { year in cards.firstIndex { $0.year.year == year } } ?? cards.count - 1
        let card = cards.indices.contains(index) ? cards[index] : nil
        let isBeside = width - 2 * layout.gutter >= Self.twoColumns
        if let card {
            PlanYearChartCard(timeline: timeline, index: index) { target in
                if cards.indices.contains(target) { selectedYear = cards[target].year.year }
            }
            .id(Self.yearCard)
            SoFarTiles(card: card, current: plans.latestAnswer(of: session.planID)?.answer, isRow: isBeside)
            let months = SoFarMonthsCard(card: card, history: history,
                                         headlines: library.library.headlines(for: session.planID))
                .id(card.year.year)
            if isBeside {
                EqualColumns(spacing: Metrics.m, equalHeights: true) {
                    inAndOut(card, years: Set(cards.map(\.year.year)), select: selectYear)
                    months
                }
            } else {
                inAndOut(card, years: Set(cards.map(\.year.year)), select: selectYear)
                months
            }
        } else {
            Card {
                Text("Your year shows here from your first check-in.")
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
            inAndOut(nil, years: [], select: selectYear)
        }
        if let milestones = session.baseDerived(locale: locale).milestones {
            let money = library.valuator.total(on: library.asOfDate, in: .planAssets).total
            let lastMonday = plans.latestAnswer(of: session.planID).flatMap { LastMonday($0.answer) }
            let stops = MilestoneStop.all(milestones, netWorth: money, lastMonday: lastMonday,
                                          most: isBeside ? 8 : nil, text: milestoneText)
            MilestoneTimelineCard(stops: stops, isWide: isBeside) { showsAllMilestones = true }
        }
    }

    /// *In and out*, or why there's none.
    @ViewBuilder
    private func inAndOut(_ card: PlanProgressTimeline.Card?, years: Set<Int>,
                          select: @escaping (Int) -> Void) -> some View {
        let typedAccounts = library.library.accountsTurningOffTrends
        let monthly = session.trends(grain: .months, lastYears: nil).money
        // The year shown: the card's, else the latest with money in and out.
        let year = card?.year.year ?? monthly.end.year
        if !typedAccounts.isEmpty {
            PlanTrendsOffCard(accounts: typedAccounts)
        } else if monthly.isEmpty {
            PlanMoneyInOutEmptyCard()
        } else {
            InAndOutCard(months: monthly.year(year), years: session.trends(grain: .years, lastYears: nil).money,
                         year: year, planRate: moneyReference(on: monthly.end).savingsRate, shownYears: years,
                         select: select)
        }
    }

    /// *All Milestones*: every milestone, reached and ahead, as wide tiles
    /// and lists.
    @ViewBuilder
    private var allMilestones: some View {
        if let milestones = session.baseDerived(locale: locale).milestones {
            NavigationStack {
                ScrollView {
                    PlanAllMilestones(milestones: milestones, text: milestoneText, planName: session.plan?.name ?? "",
                                      asOf: library.asOfDate, hasResults: session.baseResults != nil)
                        .padding(Metrics.l)
                }
                .background(Palette.page)
                .sheetTitle("Milestones") { showsAllMilestones = false }
            }
            #if os(macOS)
            .frame(minWidth: 460, minHeight: 520)
            #endif
        }
    }

    /// The plan's references for money in and out on the latest check-in:
    /// its spending while working and its own savings rate. From the plan
    /// as shown, so an edit moves them at once.
    private func moneyReference(on date: CalendarDate) -> PlanMoneyReference {
        PlanMoneyReference(plan: session.plan, on: date,
                           earliestAge: library.library.headlines(for: session.planID).last?.earliestAge,
                           birthDate: library.settings.person?.birthDate)
    }
}

#Preview("So far") {
    PlanPreviewHost(model: AppModel.preview()) { session in
        SoFarView(session: session)
            .environment(\.pageLayout, PageLayout())
    }
}

#Preview("So far · Mac") {
    PlanPreviewHost(model: AppModel.preview()) { session in
        SoFarView(session: session)
            .environment(\.pageLayout, PageLayout(isWide: true))
            .frame(width: 1_100, height: 1_000)
    }
}
