import Model
import Planner
import SwiftUI

/// Plan in the new design (UI.md, "The Plan screen"): the day you could
/// stop, how much longer you work for each group of spending, one thing
/// that would move the day, your money until the plan's end, and the pages
/// behind them. It shows the main plan, or the first.
struct PlanHomeScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans

    var body: some View {
        if let plan = library.mainPlan ?? library.sortedPlans.first {
            PlanHomeView(planID: plan.id, library: library, plans: plans)
                .id(plan.id)
        } else {
            VStack(spacing: 0) {
                // Why there's no plan, when its file can't be read.
                if LibraryStatusBanners.showsAny(for: library) { LibraryStatusBanners().padding(Metrics.l) }
                PlanEmptyView()
            }
            .background(Palette.page)
        }
    }
}

private struct PlanHomeView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(AppNavigation.self) private var navigation
    @Environment(PlusStore.self) private var plus
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.locale) private var locale
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// Calculates the plan, as today's Ahead does.
    @State private var session: PlanSession

    init(planID: PlanID, library: LibraryStore, plans: PlanStore) {
        _session = State(initialValue: PlanSession(planID: planID, library: library, plans: plans))
    }

    /// What decides whether the plan needs calculating.
    private struct Calculation: Equatable {
        var revision: Int
        var isUpToDate: Bool
        var isRunning: Bool
    }

    var body: some View {
        let isUpToDate = session.baseIsUpToDate
        let plan = trials.plan(session.planID)
        // The group beside the blocks on the Mac and iPad.
        let blocks = plan.map {
            GroupBlocks(plan: $0, results: session.baseResults, settings: library.settings, locale: locale)
        }
        let group = blocks.flatMap {
            SideChoice.group(navigation.planGroup, in: $0.groups, hidesAmounts: redactionReasons.hidesAmounts)
        }
        CalmPage(hasSide: group != nil) { isSplit in
            SyncOffer(spacing: Metrics.l) { answer }
            if LibraryStatusBanners.showsAny(for: library) { LibraryStatusBanners() }
            PlanResultsBanners(session: session)
            if session.runError != nil, !session.isRunning {
                Button("Try Again") { session.calculate() }
                    .buttonStyle(.calm(.quiet))
                    .disabled(!session.canEdit)
            }
            if let bridge = TodayAttention.bridge(session.baseResults?.details.focus.bridges.first) {
                StatusBanner(.warning, bridge.title, message: bridge.detail, personal: .message)
            }
            PlanResultWarnings(session: session)
            if !library.library.openStartingEstimates.isEmpty {
                RoughAmountsCard()
            } else if library.latestCheckIn == nil {
                FirstCheckInCard()
            }
            if let plan, let blocks {
                SpendingTimes(plan: plan, blocks: blocks, results: session.baseResults, isWorking: !isUpToDate,
                              chosen: isSplit ? group : nil)
                if !isSplit { suggestion }
                if let results = session.baseResults, !results.portfolio.isEmpty {
                    PlanMoneyCard(results: results)
                }
                pages(plan)
            }
            if shown.day != nil { NotesOfferCard() }
        } side: {
            suggestion
            if let group {
                SpendingGroupView(group: group).id(group)
            }
        }
        .navigationTitle("Plan")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
        .task(id: Calculation(revision: library.revision, isUpToDate: isUpToDate, isRunning: session.isRunning)) {
            // A moment's pause, so a burst of changes runs once.
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            await session.refresh()
            guard !Task.isCancelled else { return }
            if session.baseIsUpToDate {
                await plans.findGroupTimes(of: session.planID)
            } else {
                session.calculateIfNeeded()
            }
        }
    }

    // MARK: The day

    private var shown: StopDayShown { .of(session.planID, trials: trials, plans: plans) }

    private var answer: some View {
        let shown = shown
        return VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: Metrics.s) {
                Text(shown.day == .never ? "With this plan" : "You can stop")
                    .font(.app(.callout).weight(.semibold))
                    .foregroundStyle(Calm.link)
                if shown.isWorking {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel("Working out the date")
                }
            }
            if let title = shown.title(locale: locale) {
                Text(verbatim: title)
                    .font(.app(.largeTitle).bold())
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                    .privacySensitiveInFeedback()
                if let detail = detail(shown.day) {
                    Text(verbatim: detail)
                        .font(.app(.title3))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback()
                }
            } else {
                Text(session.runError == nil ? "Working out the date…" : "No date yet")
                    .font(.app(.title2).bold())
                    .foregroundStyle(Palette.secondaryInk)
                if let progress = session.runProgress {
                    PlanRunProgressView(progress: progress, isCheckIn: session.isCheckInRun)
                }
            }
        }
        .animation(reduceMotion ? nil : .default, value: shown)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// "In 17 years, at 55", or why there's no date.
    private func detail(_ day: StopDay?) -> String? {
        switch day {
        case .monday(let date):
            return StopWords.wait(until: date, from: .today(), birthDate: library.settings.person?.birthDate)
        case .never:
            guard let oldest = session.baseResults?.successByAge.last?.age else { return nil }
            return "Even stopping at \(oldest) isn't sure enough. Spending less or earning more brings a date."
        case .now, nil:
            return nil
        }
    }

    @ViewBuilder
    private var suggestion: some View {
        if trials.trial == nil { PlanSuggestionCard(planID: session.planID) }
    }

    // MARK: The pages

    private func pages(_ plan: PlanDocument) -> some View {
        VStack(spacing: 0) {
            CalmRow("Your life ahead", emoji: "🛤️", detail: life(plan)) {
                navigation.planPath.append(PlanPage.life)
            }
            CalmRow("A month once you stop", emoji: "🌴", detail: "What goes out, and who pays") {
                navigation.planPath.append(PlanPage.laterMonth)
            }
            CalmRow("Pick your own date", emoji: "🎯", detail: AmountSentence(pickWords)) {
                plus.unlock(.pickDay) { navigation.showPlanPage(.pickDay) }
            }
            CalmRow("What if", emoji: "🔮", detail: "A shorter week, a child, a year off") {
                plus.unlock(.ideas) { navigation.showPlanPage(.ideas) }
            }
            CalmRow("Plans side by side", emoji: "🗂️",
                    detail: AmountSentence(PlansWords.count(library.sortedPlans.count))) {
                navigation.planPath.append(PlanPage.plans)
            }
            CalmRow("How sure", emoji: "🎲", detail: sure(plan)) {
                navigation.planPath.append(PlanPage.howSure)
            }
            let before = GoingWords.before(plans.dayHistory(of: plan.id), locale: locale)
            CalmRow("How it's going", emoji: "📈", detail: before.map { AmountSentence($0) }) {
                navigation.planPath.append(PlanPage.going)
            }
        }
        .calmCard()
    }

    /// "What stopping earlier would take", until the plan could stop today.
    private var pickWords: String {
        shown.day == .now ? "What stopping later would give you" : "What stopping earlier would take"
    }

    /// "The day has to work in 90 of 100 futures".
    private func sure(_ plan: PlanDocument) -> AmountSentence {
        let level = (plan.simulation.effectiveConfidence.doubleValue * 100).rounded()
        return AmountSentence("The day has to work in \(Int(level)) of 100 futures")
    }

    /// "17 years of work, then 40 of your own".
    private func life(_ plan: PlanDocument) -> AmountSentence? {
        guard case .monday(let date) = shown.day, let birthDate = library.settings.person?.birthDate else { return nil }
        let work = CalendarDate.today().wholeYears(to: date)
        let after = plan.effectiveEndAge - birthDate.wholeYears(to: date)
        guard work > 0, after > 0 else { return nil }
        return AmountSentence("\(Wording.count(work, "year")) of work, then \(after) of your own")
    }
}

#Preview("Plan") {
    NavigationStack { PlanHomeScreen() }.previewEnvironment()
}

#Preview("No plan") {
    NavigationStack { PlanHomeScreen() }.previewEnvironment(PreviewLibrary.empty)
}
