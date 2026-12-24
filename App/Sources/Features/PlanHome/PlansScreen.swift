import Model
import Planner
import SwiftUI

/// Plans side by side (UI.md, "Plans side by side"): each plan with the day
/// you could stop, who pays for the life after, and what it keeps a month.
struct PlansScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(AppNavigation.self) private var navigation
    @Environment(PlusStore.self) private var plus
    @Environment(\.pageLayout) private var layout
    /// The days found here, for the plans as they were then.
    @State private var found: [PlanID: Found] = [:]
    @State private var error: String?

    private struct Found: Equatable {
        var plan: PlanDocument
        var revision: Int
        /// `nil` for a plan that can't run.
        var day: StopDay?
    }

    var body: some View {
        let saved = library.sortedPlans
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let error {
                    StatusBanner(.error, "Your change wasn't saved", message: error, personal: .message)
                }
                if trials.trial != nil {
                    Text("Without the change you’re trying. Keep it or undo it to use another plan.")
                        .font(.app(.callout))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(saved) { plan in
                    PlanSideCard(plan: plan, shown: shown(plan), isFailed: isFailed(plan),
                                 isMain: plan.id == (library.mainPlan ?? saved.first)?.id,
                                 canUse: library.canEdit && trials.trial == nil,
                                 use: { use(plan.id) },
                                 open: { navigation.planPath.append(PlanPage.whole(plan.id)) })
                }
                Button("Copy Your Plan") { plus.unlock(.morePlans) { copy() } }
                    .buttonStyle(.calm(.quiet))
                    .disabled(!library.canEdit || saved.isEmpty)
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .task(id: Search(revision: library.revision, running: running)) { await find() }
        }
        .background(Palette.page)
        .navigationTitle("Plans Side by Side")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }

    /// What decides which days are looked for.
    private struct Search: Equatable {
        var revision: Int
        var running: [PlanID]
    }

    /// The plans being calculated, which finds their day anyway.
    private var running: [PlanID] { library.sortedPlans.map(\.id).filter { plans.isRunning($0) } }

    private func current(_ plan: PlanDocument) -> Found? {
        found[plan.id].flatMap { $0.plan == plan && $0.revision == library.revision ? $0 : nil }
    }

    /// The day found here for the plan as it is, else its latest, which may
    /// be from before a change until this page has found the new one.
    private func shown(_ plan: PlanDocument) -> StopDayShown {
        if let day = current(plan)?.day { return StopDayShown(day: day) }
        var shown = StopDayShown.saved(plan.id, trials: trials, plans: plans)
        shown.isWorking = trials.day(of: plan.id) == nil && current(plan) == nil
        return shown
    }

    private func isFailed(_ plan: PlanDocument) -> Bool {
        current(plan).map { $0.day == nil } ?? false
    }

    /// Finds the day of each plan that has none for the library as it is, one after the other.
    private func find() async {
        let snapshot = library.library, revision = library.revision
        let options = PlannerOptions(today: library.asOfDate)
        for plan in library.sortedPlans
        where trials.day(of: plan.id) == nil && current(plan) == nil && !plans.isRunning(plan.id) {
            let near = StopDayShown.saved(plan.id, trials: trials, plans: plans).day?.date
            let day = try? await Planner.stopDay(of: plan, library: snapshot, near: near, options: options)
            guard !Task.isCancelled else { return }
            found[plan.id] = Found(plan: plan, revision: revision, day: day)
        }
    }

    private func use(_ id: PlanID) {
        save { try library.setMainPlan(id) }
    }

    /// Copies the main plan and opens the copy, to rename and change it.
    private func copy() {
        guard let plan = library.mainPlan ?? library.sortedPlans.first else { return }
        save {
            let copy = try library.duplicatePlan(plan.id)
            navigation.planPath.append(PlanPage.whole(copy))
        }
    }

    private func save(_ change: () throws -> Void) {
        do {
            try change()
            error = nil
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

/// One plan: its name, its day, who pays for the life after, and a button
/// to make it yours.
private struct PlanSideCard: View {
    let plan: PlanDocument
    let shown: StopDayShown
    let isFailed: Bool
    let isMain: Bool
    let canUse: Bool
    let use: () -> Void
    let open: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            Button(action: open) { summary.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Opens the plan"))
            if !isMain {
                Button("Use This Plan", action: use)
                    .buttonStyle(.calm(.quiet))
                    .disabled(!canUse)
                    .accessibilityLabel(Text(verbatim: "Use \(plan.name)"))
            }
        }
        .calmCard()
        .overlay {
            if isMain {
                RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous)
                    .strokeBorder(Calm.accent, lineWidth: 2)
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                Text(verbatim: plan.name)
                    .font(.app(.headline))
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
                Spacer(minLength: Metrics.s)
                if isMain {
                    Text("Your plan")
                        .font(.app(.footnote).weight(.semibold))
                        .foregroundStyle(Calm.link)
                }
                Image(systemName: "chevron.forward")
                    .font(.app(.footnote).weight(.semibold))
                    .foregroundStyle(Palette.mutedInk)
                    .accessibilityHidden(true)
            }
            HStack(spacing: Metrics.s) {
                Text(verbatim: isFailed ? "This plan can’t run"
                    : shown.title(locale: locale) ?? "Working out the date…")
                    .font(.app(.title).bold())
                    .foregroundStyle(shown.isWorking || isFailed ? Palette.secondaryInk : Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .privacySensitiveInFeedback()
                if shown.isWorking { ProgressView().controlSize(.small).accessibilityLabel("Working out the date") }
            }
            if isFailed {
                Text("Open it to see why.")
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
            } else if let stop = shown.day?.date(orNow: plan.startDate(in: library.library, today: library.asOfDate)),
                      let birthDate = library.settings.person?.birthDate {
                let life = PlanLife(plan: plan, library: library.library, valuator: library.valuator, stop: stop,
                                    birthDate: birthDate, today: library.asOfDate)
                LifeStrip(stages: life.stages)
                AmountSentenceText(PlansWords.detail(life, birthDate: birthDate,
                                                     currency: library.settings.baseCurrency, locale: locale))
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
    }
}

/// The words of ``PlansScreen``.
enum PlansWords {
    /// "1.103 € kept a month, stops at 55".
    static func detail(_ life: PlanLife, birthDate: CalendarDate, currency: CurrencyCode,
                       locale: Locale = .current) -> AmountSentence {
        let stops: AmountSentence = "stops at \(birthDate.wholeYears(to: life.stop))"
        guard let work = life.stages.first(where: { $0.payer == .work }), work.month.kept > 0 else {
            return stops.capitalizedFirst
        }
        let kept = AmountFormat.amount(work.month.kept, currency: currency, locale: locale)
        return "\(amount: kept) kept a month, \(stops)"
    }

    /// Under the row on Plan: "4 saved".
    static func count(_ count: Int) -> String {
        count > 1 ? "\(count) saved" : "Compare your plan with another"
    }
}

#Preview("Plans side by side") {
    NavigationStack { PlansScreen() }.previewEnvironment()
}
