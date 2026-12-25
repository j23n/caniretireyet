import Model
import Planner
import SwiftUI

/// Compare Plans (UI.md, "Compare Plans"): each plan with your last Monday,
/// how much sooner or later than the main plan's it is, and who pays for
/// your life with it.
struct ComparePlansScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(AppNavigation.self) private var navigation
    @Environment(PlusStore.self) private var plus
    @Environment(\.pageLayout) private var layout
    /// The days found here, for the plans as they were then.
    @State private var found: [PlanID: Found] = [:]
    @State private var error: String?

    /// Across the card on iPhone and iPad; as wide as its words on the Mac.
    fileprivate static let buttonWidth: CGFloat? = {
        #if os(macOS)
        nil
        #else
        .infinity
        #endif
    }()

    private struct Found: Equatable {
        var plan: PlanDocument
        var revision: Int
        /// `nil` for a plan that can't run.
        var day: StopDay?
    }

    private var main: PlanDocument? { library.mainPlan ?? library.sortedPlans.first }

    var body: some View {
        let saved = library.sortedPlans
        let main = main
        let mainDay = main.flatMap { shown($0).day }
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                if let error {
                    StatusBanner(.error, "Your change wasn't saved", message: error, personal: .message)
                }
                ForEach(saved) { plan in
                    PlanSideCard(plan: plan, shown: shown(plan), isFailed: isFailed(plan),
                                 isMain: plan.id == main?.id, mainDay: mainDay, use: { use(plan.id) },
                                 open: { navigation.showPlan(plan.id) })
                }
                if let main {
                    Button {
                        plus.unlock(.morePlans) { copy(main.id) }
                    } label: {
                        Text(verbatim: "Copy \(main.name)")
                            .frame(maxWidth: Self.buttonWidth)
                            .privacySensitiveInFeedback()
                    }
                    .buttonStyle(.bordered)
                    .disabled(!library.canEdit)
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, layout.isWide ? layout.gutter : Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
            .task(id: Search(revision: library.revision, running: running)) { await find() }
        }
        .background(Palette.page)
        .navigationTitle("Compare Plans")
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

    /// Copies the plan and opens the copy, to rename and change it.
    private func copy(_ id: PlanID) {
        save { navigation.showPlan(try library.duplicatePlan(id)) }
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

/// One plan: its name, its day, who pays for the life with it, and a button
/// to make it the main one.
private struct PlanSideCard: View {
    let plan: PlanDocument
    let shown: StopDayShown
    let isFailed: Bool
    let isMain: Bool
    /// The main plan's day, to compare with.
    let mainDay: StopDay?
    let use: () -> Void
    let open: () -> Void

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    private var start: CalendarDate { plan.startDate(in: library.library, today: library.asOfDate) }

    var body: some View {
        Card {
            Button(action: open) { summary.contentShape(Rectangle()) }
                .buttonStyle(.plain)
                .accessibilityHint(Text("Opens the plan"))
            if !isMain {
                Button(action: use) { Text("Use This Plan").frame(maxWidth: ComparePlansScreen.buttonWidth) }
                    .buttonStyle(.bordered)
                    .disabled(!library.canEdit)
                    .accessibilityLabel(Text(verbatim: "Use \(plan.name)"))
            }
        }
        .overlay {
            if isMain {
                RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                    .strokeBorder(Palette.accent, lineWidth: 2)
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            LineOrStack(name, place, spread: true)
            HStack(spacing: Metrics.s) {
                Text(verbatim: isFailed ? "This plan can’t run" : title)
                    .font(.figure)
                    .foregroundStyle(shown.isWorking || isFailed ? Palette.secondaryInk : Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .privacySensitiveInFeedback()
                if shown.isWorking { ProgressView().controlSize(.small).accessibilityLabel("Working out the date") }
            }
            if isFailed {
                Text("Open it to see why.")
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
            } else if let birthDate = library.settings.person?.birthDate,
                      let stop = plan.stop(earliest: shown.day, start: start, birthDate: birthDate) {
                let life = PlanLife(plan: plan, library: library.library, valuator: library.valuator, stop: stop,
                                    birthDate: birthDate, today: library.asOfDate)
                LifeStrip(stages: life.stages)
                AmountSentenceText(PlansWords.detail(life, currency: library.settings.baseCurrency, locale: locale))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .multilineTextAlignment(.leading)
    }

    private var title: String {
        LastMondayChange(day: shown.day, start: start, birthDate: library.settings.person?.birthDate, age: shown.age)
            .title(locale: locale)
    }

    private var name: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
            if isMain {
                Image(systemName: "star.fill")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.accent)
                    .accessibilityHidden(true)
            }
            Text(verbatim: plan.name)
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
        }
    }

    /// "Main plan", or how far from the main plan's day this one's is.
    private var place: some View {
        Group {
            if isMain {
                Text("Main plan").foregroundStyle(Palette.accent)
            } else if !isFailed, let weeks = shown.day.flatMap({ mainDay?.weeks(until: $0, from: start) }) {
                Text(verbatim: PlansWords.move(weeks, locale: locale))
                    .foregroundStyle(weeks == 0 ? Palette.secondaryInk
                        : weeks < 0 ? Palette.positive : Palette.warning)
                    .privacySensitiveInFeedback()
            }
        }
        .font(.app(.footnote).weight(.semibold))
    }
}

/// The words of ``ComparePlansScreen``.
enum PlansWords {
    /// "2.500 € saved a month until you stop, then 4.167 € spent."
    static func detail(_ life: PlanLife, currency: CurrencyCode, locale: Locale = .current) -> AmountSentence {
        func text(_ amount: Decimal) -> String { AmountFormat.amount(amount, currency: currency, locale: locale) }
        let work = life.stages.first { $0.payer == .work }.map(\.month)
        let after = life.stages.first { $0.payer != .work }.map(\.month)
        switch (work, after) {
        case (let work?, let after?) where work.kept > 0:
            return "\(amount: text(work.kept)) saved a month until you stop, then \(amount: text(after.spending)) spent."
        case (_, let after?): return "\(amount: text(after.spending)) spent a month once you stop."
        case (let work?, nil): return "\(amount: text(work.spending)) spent a month."
        case (nil, nil): return ""
        }
    }

    /// "18 months sooner", "Same date".
    static func move(_ weeks: Int, locale: Locale = .current) -> String {
        guard weeks != 0 else { return "Same date" }
        return "\(StopWords.length(ofWeeks: abs(weeks), locale: locale)) \(weeks < 0 ? "sooner" : "later")"
    }
}

#Preview("Compare Plans") {
    NavigationStack { ComparePlansScreen() }.previewEnvironment()
}
