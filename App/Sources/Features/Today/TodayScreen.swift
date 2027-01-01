import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// The home screen (UI.md, "Today"): when you can stop, and what changed.
///
/// One order at every width: your last Monday (``TodayHero``), the day you
/// picked instead if any (``YourPickLabel``), the files
/// (``TodayFilesCard``), what's to do while something is
/// (``ToDoCard``), *The latest* (``TodayLatest``) and *At
/// a glance*, a card for each of the app's other places (``TodayGlance``).
/// A wide page has two columns and shows the way to your last Monday.
///
/// When the main plan's results are out of date, Today calculates it in
/// the background: there's no *Calculate* here.
struct TodayScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppPreferences.self) private var preferences
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(TrialStore.self) private var trials
    @Environment(IdeaStore.self) private var ideas
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    /// The page's width inside its margins, which sets its columns.
    @State private var pageWidth: CGFloat = 0

    init() {}

    var body: some View {
        Group {
            if library.hasNoAccounts {
                TodayEmptyState()
            } else {
                content
            }
        }
        .navigationTitle("Today")
        .task(id: library.revision) { await calculateIfNeeded() }
    }

    private var content: some View {
        let today = CalendarDate.today()
        return ScrollView {
            page(today: today)
                .measuringPageWidth($pageWidth)
                .padding(layout.gutter)
                .frame(maxWidth: layout.isWide ? Metrics.wideReadableWidth : Metrics.readableWidth, alignment: .leading)
                .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
    }

    /// The date, what's to do, the latest, and the other places.
    private func page(today: CalendarDate) -> some View {
        let mainPlan = library.mainPlan
        let latest = mainPlan == nil ? nil : plans.mainAnswer
        let toDo = ToDo(on: today, library: library, plans: plans, budgets: budgets, sync: sync, locale: locale)
        let basis = mainPlan.map { IdeaStore.Basis(plan: $0, library: library, trials: trials, plans: plans) }
        return VStack(alignment: .leading, spacing: Metrics.l) {
            TodayHero(answer: latest?.answer, plan: mainPlan, results: latest?.results, today: today,
                      pageWidth: pageWidth)
            if let mainPlan, let pick = AheadWords.pick(of: mainPlan, results: latest?.results) {
                Button {
                    navigation.showPlan(mainPlan.id)
                } label: {
                    YourPickLabel(pick: pick, birthDate: library.settings.person?.birthDate)
                        .foregroundStyle(Palette.ink)
                        .padding(.horizontal, Metrics.l)
                        .padding(.vertical, Metrics.m)
                        .cardSurface()
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the plan")
            }
            TodayFilesCard(today: today)
            if !toDo.isEmpty { ToDoCard(toDo: toDo) }
            SyncOffer()
            if library.latestCheckIn != nil {
                TodayLatest(plan: mainPlan, results: latest?.results, today: today, pageWidth: pageWidth)
            }
            FirmerDateCard(plan: mainPlan)
            notes(hasAnswer: latest?.answer != nil)
            TodayGlance(plan: mainPlan, today: today, pageWidth: pageWidth)
        }
        .task(id: IdeasNeeded(basis: basis, isWide: pageWidth >= TodayLatest.twoColumns)) {
            if let basis { await findIdeas(basis) }
        }
    }

    /// What the ideas to work out depend on: a page that gets its second
    /// column also shows the budget to try.
    private struct IdeasNeeded: Equatable {
        var basis: IdeaStore.Basis?
        var isWide: Bool
    }

    /// Works out what the budget to try and Ahead's ideas do to the date.
    private func findIdeas(_ basis: IdeaStore.Basis) async {
        var changes = TodayIdeas.shown(for: basis.plan, library: library).map { IdeaStore.Trial($0) }
        if pageWidth >= TodayLatest.twoColumns, let less = basis.plan.spendLess {
            changes.insert(IdeaStore.Trial(less), at: 0)
        }
        await ideas.find(changes, basis: basis)
    }

    /// The yearly notes, offered once there's an answer and nothing is left
    /// to make it firmer.
    @ViewBuilder
    private func notes(hasAnswer: Bool) -> some View {
        if hasAnswer, !FirmerDateCard.isShown(library: library.library, preferences: preferences) {
            NotesOfferCard()
        }
    }

    /// Calculates the main plan when its results are missing or out of
    /// date, so the date shown is the latest. A plan that failed waits for
    /// the Plan screen.
    private func calculateIfNeeded() async {
        guard library.canEdit, let plan = library.mainPlan?.id, plans.errors[plan] == nil,
              !plans.isRunning(plan, .base), !plans.isRunning(plan, .checkIn) else { return }
        guard plans.results(of: plan) == nil || !plans.staleReasons(of: plan).isEmpty else { return }
        _ = await plans.run(plan)
    }
}

// MARK: - Files

/// The way to the files, with when some were last added or what they wait
/// for, and *Add Files…*.
private struct TodayFilesCard: View {
    let today: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(FilesStore.self) private var files
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        let waiting = files.overview(today: today).unfiled.count
        HStack(spacing: Metrics.m) {
            Button {
                navigation.showFiles()
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Files")
                        .font(.app(.body).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                    Text(verbatim: waiting > 0 ? FilesWords.waiting(waiting)
                         : FilesWords(today: today, locale: locale).lastAdded(library.lastAddedDay) ?? "From your bank or broker")
                        .font(.app(.footnote))
                        .foregroundStyle(waiting > 0 ? Palette.warning : Palette.secondaryInk)
                }
                .frame(maxWidth: .infinity, minHeight: Metrics.touchTarget, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows what you added")
            .accessibilityIdentifier("today.files")
            Button("Add Files…") { files.pick() }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .disabled(!library.canEdit)
                .accessibilityIdentifier("today.addFiles")
        }
        .padding(.horizontal, Metrics.l)
        .padding(.vertical, Metrics.m)
        .cardSurface()
    }
}

/// A new library without accounts: files create them.
private struct TodayEmptyState: View {
    @Environment(AppNavigation.self) private var navigation
    @Environment(FilesStore.self) private var files

    var body: some View {
        ContentUnavailableView {
            Label("No accounts yet", systemImage: AppSymbol.accounts)
        } description: {
            Text("Add CSV files from your bank or broker, for any days.")
        } actions: {
            Button("Add Files…") { files.pick() }
                .buttonStyle(.borderedProminent)
            Button("Add an Account") { navigation.newAccount() }
        }
        .background(Palette.page)
    }
}

#Preview("Today") {
    NavigationStack {
        TodayScreen()
            .todayToolbar()
            .appDestinations()
    }
    .previewEnvironment()
}

#Preview("Hidden amounts") {
    NavigationStack {
        TodayScreen()
            .redacted(reason: .privacy)
    }
    .previewEnvironment()
}

#Preview("Empty") {
    NavigationStack {
        TodayScreen()
    }
    .previewEnvironment(PreviewLibrary.empty)
}
