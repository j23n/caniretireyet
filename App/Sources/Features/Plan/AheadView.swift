import Glance
import Model
import Planner
import SwiftUI

/// Ahead (UI.md, "Ahead"): what would change your date. Your last Monday
/// on a card with the plan's chart to its end, *Try a change*, *Your life
/// ahead*, the plan's chapters, *A month in retirement*, and *What your plan
/// says*, four numbers. On
/// iPhone one after the other, with the plan menu and the eye in the bar; on
/// the Mac and iPad *Try a change* is a panel beside your date and your life
/// ahead, and the numbers go across the page.
///
/// While something is tried, your date, the chart and the numbers are the
/// plan's with it, and the bar at the bottom undoes or keeps it
/// (``TrialBar``).
///
/// What every chapter shares (*Assumptions…*, *Target Mix…*, *Flexible
/// Spending…*) is in the plan menu. The plan calculates on its own: when it
/// or the library changes, its results run again in the background, and what's
/// tried runs once it rests. Recalculate stays a Plan menu command (⌘R).
struct AheadView: View {
    let session: PlanSession
    /// A sheet to open, from a route (``PlanRoute``): taken once, then cleared.
    @Binding var opening: PlanRoute.Sheet?
    /// What the plan menu does that the screen handles: New, Duplicate,
    /// Rename, Set as Main, Export Calculations, Delete.
    var actions = PlanActions()

    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @Environment(LibraryStore.self) private var library
    @Environment(PlusStore.self) private var plus
    @State private var editing: PlanEditTarget?
    @State private var sheet: AheadSheet?

    /// A sheet over Ahead, besides an input's (``PlanEditTarget``).
    private enum AheadSheet: Hashable, Identifiable {
        case targetMix, assumptions, chapter, retirementMonth
        case change(TryDoor)

        var id: Self { self }
    }

    private var words: PlanWords {
        PlanWords(currency: session.currency, locale: locale)
    }

    /// The plan menu's actions, with the sheets this page opens.
    private var menuActions: PlanActions {
        var menu = actions
        menu.assumptions = { sheet = .assumptions }
        menu.targetMix = { sheet = .targetMix }
        menu.flexibleSpending = { editing = .flexibleSpending(session.editablePlan.spending) }
        return menu
    }

    /// What decides whether the plan needs calculating.
    private struct AutoRun: Equatable {
        var revision: Int
        var upToDate: Bool
        var running: Bool
    }

    /// What decides whether what's tried needs calculating: it runs once the
    /// plan's own results are there, which it's compared with.
    private struct TriedRun: Equatable {
        var tried: PlanDocument?
        var revision: Int
        var upToDate: Bool
    }

    var body: some View {
        // Without the progress: only the progress view follows every update.
        let state = session.state
        let derived = session.derived(locale: locale)
        ScrollView {
            Group {
                if layout.isWide {
                    wide(state: state, derived: derived)
                } else {
                    narrow(state: state, derived: derived)
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, layout.isWide ? Metrics.l : Metrics.s)
            .frame(maxWidth: layout.isWide ? Metrics.wideReadableWidth : Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .toolbar { narrowToolbar }
        .task(id: AutoRun(revision: library.revision, upToDate: session.baseIsUpToDate, running: state.isRunning)) {
            // A moment's pause, so a burst of edits runs once.
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            session.calculateIfNeeded()
        }
        .task(id: TriedRun(tried: session.tried, revision: library.revision, upToDate: session.baseIsUpToDate)) {
            // A moment's rest, so a slider being dragged doesn't start a run at every step.
            try? await Task.sleep(for: .milliseconds(350))
            guard !Task.isCancelled, session.baseIsUpToDate else { return }
            await session.runTried()
        }
        .trialBar()
        .sheet(item: $editing) { target in
            PlanItemSheet(session: session, target: target, issues: session.inputIssues)
        }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .targetMix: PlanTargetMixSheet(session: session)
            case .assumptions: PlanAlwaysSheet(session: session)
            case .chapter: PlanChapterSheet(session: session)
            case .retirementMonth: RetirementMonthSheet(planID: session.planID)
            case .change(let door):
                TryDoorSheet(door: door, planID: session.planID) { self.sheet = .targetMix }
            }
        }
        .onChange(of: opening, initial: true) { _, sheet in
            if let sheet { open(sheet) }
        }
        .onDisappear { session.saveNow() }
    }

    /// Opens a route's sheet, once.
    private func open(_ sheet: PlanRoute.Sheet) {
        opening = nil
        switch sheet {
        case .targetMix:
            self.sheet = .targetMix
        case .change(let door):
            self.sheet = .change(door)
        case .retirementMonth:
            self.sheet = .retirementMonth
        case .newEvent:
            if let plan = session.plan {
                editing = .event(index: plan.events.count,
                                 event: PlanEditing.newEvent(in: plan, asOf: library.asOfDate))
            }
        }
    }

    // MARK: iPhone

    /// The plan menu and the eye in the bar on iPhone, as Today has its
    /// buttons there.
    @ToolbarContentBuilder
    private var narrowToolbar: some ToolbarContent {
        if !layout.isWide {
            ToolbarItem(placement: .primaryAction) {
                PlanMenu(session: session, actions: menuActions, inToolbar: true)
            }
            ToolbarSpacer(.fixed, placement: .primaryAction)
            ToolbarItem(placement: .primaryAction) {
                HideAmountsButton()
            }
        }
    }

    @ViewBuilder
    private func narrow(state: PlanResultsState, derived: PlanDerived) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            PlanResultsBanners(session: session)
            tryAgain(state: state)
            if let plan = session.plan {
                AheadAnswerCard(session: session, plan: plan, chartHeight: 230,
                                onPick: openPick)
                TriedChangesCard(planID: session.planID)
                PlanResultWarnings(session: session)
                TryDoors(planID: session.planID) { sheet = .change($0) }
                life(isWide: false)
                retirementMonth
                numbers(state: state, derived: derived)
                disclaimer
            }
        }
    }

    // MARK: Mac and iPad

    @ViewBuilder
    private func wide(state: PlanResultsState, derived: PlanDerived) -> some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            header
            PlanResultsBanners(session: session)
            tryAgain(state: state)
            PlanResultWarnings(session: session)
            if let plan = session.plan {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: Metrics.m) {
                        VStack(alignment: .leading, spacing: Metrics.m) {
                            AheadAnswerCard(session: session, plan: plan, chartHeight: 440,
                                            onPick: openPick)
                            TriedChangesCard(planID: session.planID)
                            life(isWide: true)
                            retirementMonth
                        }
                        .frame(minWidth: Self.chartWidth, idealWidth: Self.chartWidth, maxWidth: .infinity)
                        TryPanel(planID: session.planID, onTargetMix: { sheet = .targetMix }) { sheet = .change($0) }
                            .frame(width: Self.panelWidth)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: Metrics.m) {
                        AheadAnswerCard(session: session, plan: plan, chartHeight: 380,
                                        onPick: openPick)
                        TriedChangesCard(planID: session.planID)
                        TryPanel(planID: session.planID, onTargetMix: { sheet = .targetMix }) { sheet = .change($0) }
                        life(isWide: true)
                        retirementMonth
                    }
                }
                numbers(state: state, derived: derived)
                disclaimer
            }
        }
    }

    /// Opens *Stop on a day you pick*; it comes with Plus.
    private func openPick() {
        plus.unlock(.pickDay) { sheet = .change(.pickDay) }
    }

    /// *Try a change*'s width beside the answer and the chart.
    private static let panelWidth: CGFloat = 350
    /// The narrowest the chart gets beside it before it goes under.
    private static let chartWidth: CGFloat = 420

    /// The header row on the Mac and iPad: "Ahead", the plan menu under
    /// it, and how the results shown were calculated.
    private var header: some View {
        HStack(alignment: .center, spacing: Metrics.s) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ahead")
                    .font(.app(.title2).weight(.bold))
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                HStack(spacing: Metrics.s) {
                    PlanMenu(session: session, actions: menuActions)
                    Text(session.shownResults.map { PlanRunText.calculated($0, locale: locale) }
                         ?? "Not calculated yet")
                        .font(.app(.caption))
                        .foregroundStyle(Palette.secondaryInk)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: Metrics.m)
        }
    }

    // MARK: Shared

    /// *Your life ahead*, with the problems no chapter shows above it and
    /// the inputs outside the plan's years under it; without a birth date,
    /// what to add. It's the saved plan's, which its sheets change.
    @ViewBuilder
    private func life(isWide: Bool) -> some View {
        @Bindable var session = session
        let derived = session.baseDerived(locale: locale)
        PlanUnplacedIssues(issues: session.inputIssues)
        if let model = derived.chapters, derived.timeline != nil {
            if model.chapters.chapters.isEmpty {
                PlanNoChapters(plan: $session.editablePlan)
            } else {
                AheadLifeSection(session: session, model: model, results: session.baseResults, words: words,
                                 isWide: isWide, editing: $editing,
                                 onChapter: { index in
                                     self.session.selectChapter(index, in: model)
                                     sheet = .chapter
                                 },
                                 onTargetMix: { sheet = .targetMix },
                                 onSomethingAhead: { sheet = .change(.somethingAhead) })
            }
            if !model.chapters.outside.isEmpty {
                PlanOutsideCard(model: model, plan: $session.editablePlan, issues: session.inputIssues,
                                words: words, onOpen: show)
            }
        } else {
            PlanChaptersNeedBirthDate()
        }
    }

    /// The way to *A month in retirement*.
    private var retirementMonth: some View {
        CardRows {
            Button { sheet = .retirementMonth } label: {
                EmojiRow("A month in retirement", emoji: "🌅", tint: CategoryTint(.orange),
                         detail: "Who pays for it, and what’s left by then")
            }
            .buttonStyle(.plain)
        }
    }

    /// *What your plan says*, with what's tried in it.
    @ViewBuilder
    private func numbers(state: PlanResultsState, derived: PlanDerived) -> some View {
        if let results = state.results {
            PlanNumbers(session: session, results: results, milestones: derived.milestones)
                .opacity(state.dimsResults ? Metrics.dimmedOpacity : 1)
        }
    }

    /// *Try Again* after a failed run.
    @ViewBuilder
    private func tryAgain(state: PlanResultsState) -> some View {
        if session.runError != nil, !state.isRunning {
            Button("Try Again") { session.calculate() }
                .buttonStyle(.bordered)
                .disabled(!session.canEdit)
        }
    }

    private var disclaimer: some View {
        Text(AboutText.disclaimer)
            .font(.app(.footnote))
            .foregroundStyle(Palette.mutedInk)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Metrics.xs)
            .padding(.top, Metrics.s)
    }

    /// Opens a setting's sheet: spending's, an item's, or the target mix's.
    private func show(_ sheet: PlanSettingSheet) {
        guard let plan = session.plan else { return }
        if sheet.isTargetMix {
            self.sheet = .targetMix
        } else {
            editing = PlanEditTarget(sheet, in: plan)
        }
    }
}

// MARK: - Your last Monday

/// Your last Monday on Ahead's card (UI.md, "Ahead"): the date and age
/// large, how sure ("In 9 of 10 futures your money lasts to 95."), a
/// calculation's progress, and the plan's chart. With something tried, how
/// far it moved the date and the date it was, and the plan as it is dashed
/// on the chart. With an age picked, that day and how sure it is over the
/// chart: it never takes your last Monday's place.
struct AheadAnswerCard: View {
    let session: PlanSession
    /// The plan as it's saved.
    let plan: PlanDocument
    let chartHeight: CGFloat
    /// Opens *Stop on a day you pick*, from the day picked.
    var onPick: () -> Void = {}

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(\.locale) private var locale

    var body: some View {
        let state = session.state
        let isTrying = session.tried != nil
        let shownPlan = session.shownPlan ?? plan
        let change = LastMondayChange.of(session.planID, trials: trials, plans: plans, library: library)
        let compared = isTrying && plans.results(of: session.planID, .tried) != nil ? session.baseResults : nil
        let birthDate = library.settings.person?.birthDate
        VStack(alignment: .leading, spacing: Metrics.m) {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                LineOrStack(
                    Text(isTrying ? "Your last Monday, with this" : "Your last Monday")
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk),
                    HStack(spacing: Metrics.s) {
                        if isTrying, change.isWorking || session.isRunningTried {
                            ProgressView()
                                .controlSize(.small)
                                .accessibilityLabel("Updating your date")
                        }
                        if let move = change.move(locale: locale) { MoveChip(words: move.words, weeks: move.weeks) }
                    },
                    spread: true)
                Text(verbatim: title(change, isRunning: state.isRunning))
                    .font(.app(.title).weight(.bold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .opacity(change.isWorking && change.day != nil ? Metrics.dimmedOpacity : 1)
                    .contentTransition(.numericText())
                    .privacySensitiveInFeedback()
                if let line = AheadWords.line(change, plan: shownPlan, locale: locale) {
                    Text(verbatim: line)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback()
                }
                if state.isRunning, !session.isRunningTried, let progress = session.runProgress {
                    PlanRunProgressView(progress: progress, isCheckIn: session.isCheckInRun,
                                        onCancel: session.isCheckInRun ? nil : { session.cancel() })
                        .padding(.top, Metrics.xs)
                }
            }
            if let pick = change.pick ?? AheadWords.pick(of: shownPlan, results: state.results) {
                Button(action: onPick) {
                    YourPickLabel(pick: pick, birthDate: birthDate)
                        .padding(.horizontal, Metrics.m)
                        .padding(.vertical, Metrics.s)
                        .foregroundStyle(CategoryTint(TryDoor.pickDay.color).ink)
                        .background(CategoryTint(TryDoor.pickDay.color).surface,
                                    in: RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows what it takes")
            }
            VStack(alignment: .leading, spacing: Metrics.s) {
                if state.results != nil {
                    DecadesLegend(compared: compared == nil ? nil : "As it is", changed: "With this")
                }
                DecadesChart(plan: shownPlan, results: state.results, compared: compared, lastMonday: change.day,
                             today: .today(), chartHeight: chartHeight)
                    .opacity(state.dimsResults ? Metrics.dimmedOpacity : 1)
            }
        }
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .cardSurface()
    }

    private func title(_ change: LastMondayChange, isRunning: Bool) -> String {
        change.day == nil && change.age == nil && isRunning ? "Working out your date…" : change.title(locale: locale)
    }
}

/// The words of ``AheadAnswerCard``.
enum AheadWords {
    /// "Was February 13, 2040, at 51. In 9 of 10 futures your money lasts to
    /// 95."; without a date, that no day is sure enough; `nil` before an answer.
    static func line(_ change: LastMondayChange, plan: PlanDocument, locale: Locale = .current) -> String? {
        let futures = GlanceText.futures(plan.simulation.effectiveConfidence.doubleValue)
        let sentence: String
        switch change.day {
        case nil where change.age == nil: return nil
        case .never: sentence = "No day works in \(futures) futures yet. Try a change to find one."
        case .monday, .now, nil: sentence = "In \(futures) futures your money lasts to \(plan.effectiveEndAge)."
        }
        return [change.was(locale: locale), sentence].compactMap { $0 }.joined(separator: " ")
    }

    /// The day `plan`'s age is, and how sure it is in `results`; `nil` while
    /// the plan stops as early as it can or already has, and when `results`
    /// stop at another age.
    static func pick(of plan: PlanDocument, results: PlanResults?) -> StopChance? {
        guard let age = plan.retirement.age.age, let results, results.details.focus.age == age,
              let stop = results.stop(in: plan),
              stop.date > results.start.date, let chance = results.details.focus.success else { return nil }
        return StopChance(day: stop.date, chance: chance, runsOutAt: nil)
    }

    /// "April 13, 2037, at 49".
    static func dated(_ day: CalendarDate, birthDate: CalendarDate?, locale: Locale = .current) -> String {
        let date = AmountFormat.longDate(day, locale: locale)
        return birthDate.map { "\(date), at \($0.wholeYears(to: day))" } ?? date
    }
}

/// *Your pick*: the day you picked instead of your last Monday, and how
/// sure it is, on Ahead's card and on Today.
struct YourPickLabel: View {
    let pick: StopChance
    let birthDate: CalendarDate?

    @Environment(\.locale) private var locale

    var body: some View {
        HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: TryDoor.pickDay.emoji, tint: CategoryTint(TryDoor.pickDay.color))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "Your pick: \(AheadWords.dated(pick.day, birthDate: birthDate, locale: locale))")
                    .font(.app(.subheadline).weight(.semibold))
                Text(verbatim: TrialWords.works(pick))
                    .font(.app(.footnote))
                    .opacity(0.85)
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            RowChevron()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
    }
}

#Preview("Ahead · iPhone") {
    PlanPreviewHost(model: AppModel.preview()) { session in
        AheadView(session: session, opening: .constant(nil))
            .environment(\.pageLayout, PageLayout())
    }
}

#Preview("Ahead · Mac") {
    PlanPreviewHost(model: AppModel.preview()) { session in
        AheadView(session: session, opening: .constant(nil))
            .environment(\.pageLayout, PageLayout(isWide: true))
            .frame(width: 1_100, height: 1_000)
    }
}
