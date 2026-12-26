import CloudSync
#if FEEDBACK
import FeedbackKit
#endif
import Foundation
import Model
import Observation
import Prices

/// Every store the app has, created once and injected into each scene's
/// environment (`.appEnvironment(model)`). Screens read the stores from the
/// environment, never from here.
@MainActor
final class AppModel {
    let preferences: AppPreferences
    let navigation: AppNavigation
    let library: LibraryStore
    let prices: PriceStore
    let plans: PlanStore
    let checkIn: CheckInStore
    /// The accounts brought up to date today.
    let updates: AccountUpdateStore
    /// The change to the plan's budgets being tried.
    let trials: TrialStore
    /// What ideas do to the day you could stop.
    let ideas: IdeaStore
    /// The budget, month by month.
    let budgets: BudgetStore
    let widgets: WidgetStore
    let notes: NoteStore
    /// First launch's answers and step, while it shows.
    let onboarding: OnboardingModel
    /// Plus, the paid tier: whether this person has it, and the paywall.
    let plus: PlusStore
    /// End-to-end encrypted sync between the person's devices.
    let encryptedSync: EncryptedSyncStore
    /// Whether the app waits for Face ID, Touch ID or the passcode.
    let lock: AppLock
    #if FEEDBACK
    /// In-app feedback, in Debug builds (`Feedback.swift`).
    let feedback: FeedbackCenter
    #endif

    init(preferences: AppPreferences, library: LibraryStore, prices: PriceStore, planEngine: any PlanEngine,
         plus: PlusStore, planResults: PlanResultsArchive? = nil, widgetSnapshotURL: URL? = nil,
         schedulesNotes: Bool = false, syncsDevices: Bool = false,
         syncTrial: SyncTrial? = nil, locator: LibraryLocator = LibraryLocator()) {
        self.preferences = preferences
        lock = AppLock(preferences: preferences)
        navigation = AppNavigation()
        self.library = library
        self.prices = prices
        plans = PlanStore(library: library, engine: planEngine, archive: planResults)
        checkIn = CheckInStore(library: library, prices: prices, plans: plans, preferences: preferences)
        updates = AccountUpdateStore(library: library)
        trials = TrialStore(library: library, plans: plans, runsPlan: true)
        ideas = IdeaStore(library: library)
        budgets = BudgetStore(library: library)
        widgets = WidgetStore(library: library, plans: plans, budgets: budgets,
                              snapshotURL: widgetSnapshotURL)
        notes = NoteStore(preferences: preferences, widgets: widgets, schedules: schedulesNotes)
        onboarding = OnboardingModel()
        self.plus = plus
        encryptedSync = EncryptedSyncStore(library: library, preferences: preferences, locator: locator, trial: syncTrial,
                                           isEnabled: syncsDevices || syncTrial != nil)
        #if FEEDBACK
        feedback = .caniretireyet(navigation: navigation)
        #endif
    }

    /// The real app: the library in iCloud Drive or on this device, prices
    /// from the network, each plan's latest results in the app's caches, the
    /// widgets' snapshot in the App Group's container, and Plus from the App Store.
    static func live() -> AppModel {
        let preferences = AppPreferences()
        return AppModel(
            preferences: preferences,
            library: LibraryStore(locator: LibraryLocator(), preferences: preferences),
            prices: PriceStore(service: .standard()),
            planEngine: PlannerPlanEngine(),
            plus: .live,
            planResults: PlanResultsArchive.standard(),
            widgetSnapshotURL: AppGroup.snapshotURL, schedulesNotes: true, syncsDevices: true)
    }

    /// The app in a test profile (``TestProfile``): as ``live()``, but the
    /// library is in the profile's folder on this device, never in iCloud
    /// Drive, this device's settings are the profile's, and it neither
    /// writes the widgets' snapshot nor schedules notes, which stay the
    /// real library's. Plus is the Apple Account's, as in the real app. A
    /// Debug build may sync the profile through a folder (``SyncTrial``).
    static func live(in profile: TestProfile, root: URL) -> AppModel {
        let preferences = AppPreferences(defaults: profile.defaults)
        #if DEBUG
        let trial = SyncTrial(profile, root: root)
        #else
        let trial: SyncTrial? = nil
        #endif
        let locator = LibraryLocator(localFolder: profile.libraryFolder(in: root), usesICloud: false, container: trial?.container)
        return AppModel(
            preferences: preferences,
            library: LibraryStore(locator: locator, preferences: preferences),
            prices: PriceStore(service: .standard()),
            planEngine: PlannerPlanEngine(),
            plus: .live,
            planResults: PlanResultsArchive.standard(), syncTrial: trial, locator: locator)
    }

    /// Previews, the screen tests and ``ScreenLaunch``: `library` in memory (by default
    /// the made-up example library), no network, no files (not even the
    /// widgets' snapshot, nor the plans' results without `planResults`),
    /// plans run on `planEngine` (made-up results by default), this
    /// device's settings in the `UserDefaults` suite named `defaults`, and
    /// Plus as `plus` says, without the App Store (lifetime by default, so
    /// every screen shows as it does with Plus; the paywall shows made-up prices).
    static func preview(_ library: Library = PreviewLibrary.library, planEngine: any PlanEngine = PreviewPlanEngine(),
                        planResults: PlanResultsArchive? = nil, defaults suite: String = "preview",
                        plus: PlusAccess = .lifetime) -> AppModel {
        let defaults = UserDefaults(suiteName: suite) ?? .standard
        return AppModel(
            preferences: AppPreferences(defaults: defaults), library: .inMemory(library),
            prices: PriceStore(service: nil), planEngine: planEngine, plus: PlusStore(access: plus, prices: .sample),
            planResults: planResults)
    }

    /// Whether ``keepInStep()`` runs.
    private var keepsInStep = false
    /// Whether the library was open when ``keepInStep()`` last looked.
    private var wasReady = false
    /// The widgets' inputs their snapshot was last written for.
    private var widgetInputs: WidgetStore.Inputs?
    /// Finding and loading the library, once for each model: ``start()``
    /// waits for it. Trying again goes through `LibraryStore.start()`.
    private var opening: Task<Void, Never>?

    /// Launch work: ask the App Store about Plus, find and load the
    /// library, and keep the stores in step from then on. Each window and
    /// the Mac's menu bar item call it; the first call does the work, and
    /// the others wait for it.
    func start() async {
        plus.start()
        if !keepsInStep {
            keepsInStep = true
            keepInStep()
        }
        if opening == nil {
            opening = Task { [library, encryptedSync] in
                // A made-up library is open already.
                if library.phase == .starting { await library.start() }
                await encryptedSync.start()
            }
        }
        await opening?.value
    }

    /// Keeps the stores in step for as long as the model lives, one step
    /// each time what they read changes. It holds the model only while a
    /// step runs, so a preview's or a test's model still goes away.
    private func keepInStep() {
        Task { [weak self] in
            while let changes = await self?.step() {
                for await _ in changes {}
            }
        }
    }

    /// One step: when the library has opened (again), the plans' results
    /// kept from the last launch, then a check-in's answer the app was
    /// closed before recording; when the widgets' inputs changed, their
    /// snapshot, a second later, so a burst of changes (a check-in's files,
    /// a sync) writes it once, and then the notes scheduled from it.
    /// Returns what finishes at the next change, one during the step too.
    private func step() async -> AsyncStream<Void> {
        let (changes, continuation) = AsyncStream<Void>.makeStream()
        withObservationTracking {
            _ = library.phase
            _ = widgets.inputs
        } onChange: {
            continuation.finish()
        }
        let isReady = library.phase == .ready
        if isReady && !wasReady {
            // First, so recording a missing answer finds results of exactly this library.
            await plans.restoreKeptResults()
            // A check-in that isn't saved yet, here or on another device, has no answer to record.
            if !checkIn.latestIsMissingNumbers { plans.recordMissingCheckInAnswer() }
        }
        wasReady = isReady
        if widgets.inputs != widgetInputs {
            try? await Task.sleep(for: .seconds(1))
            widgetInputs = widgets.inputs
            await widgets.refresh()
            // The notes read the same snapshot (UI.md, "Notifications").
            await notes.reschedule()
        }
        return changes
    }
}
