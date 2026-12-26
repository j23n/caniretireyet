import Foundation
import Model
import Observation
import Planner
import Prices
import Tracker

/// The check-in in progress (UI.md, "Check-in"). It opens as if the month
/// went as usual: every account without a number yet has an estimate
/// (``estimates``), and ``summary`` and ``outlook``, your last Monday, count
/// them. This month's files, each written by its own import with a backup
/// (the Import screen, opened for the check-in's date), and what you type
/// or confirm (``confirm(_:)``) take their place, and once none is left it
/// can be saved.
///
/// - ``begin(on:)`` opens a check-in on a date and fetches the prices and
///   FX rates it needs, unless that's turned off in Settings.
/// - ``save()`` writes the fetched prices, FX rates and index values, and
///   asks the plan store for this month's answer, unless it's a past
///   check-in (a later one exists): answers and baselines are only
///   recorded for the latest.
/// - An open check-in is only its date and its fetch: its numbers are in
///   the library already. The device keeps the date of one that was closed
///   with some of its numbers in (`AppPreferences.unfinishedCheckIn`), so it
///   goes on where it was.
@Observable @MainActor
final class CheckInStore {
    /// The date of the check-in in progress; `nil` when none is open.
    private(set) var date: CalendarDate?
    /// What a check-in on ``date`` was when it began: new, editing a saved
    /// one, or between or before them (``CheckInDateMenu/kind(of:in:)``).
    /// Kept, since the check-in saves values on its date as it goes.
    private(set) var dateKind: CheckInDateKind?
    /// The latest fetch for ``date``: prices, FX rates and index values,
    /// with each one's source and time, or why it failed.
    private(set) var priceList: FetchedPrices?
    private(set) var isFetchingPrices = false
    /// Your last Monday if the check-in were saved as it is now.
    private(set) var outlook = CheckInOutlook.none

    /// Works out when a plan can stop, near a day, for a plan that starts on
    /// a day.
    typealias Finder = @Sendable (PlanDocument, Library, CalendarDate?, CalendarDate) async throws -> StopDay

    private let library: LibraryStore
    private let prices: PriceStore
    private let plans: PlanStore
    private let preferences: AppPreferences
    @ObservationIgnored private var fetchTask: Task<Void, Never>?
    @ObservationIgnored private let find: Finder
    @ObservationIgnored private var outlookTask: Task<Void, Never>?
    /// What ``outlook`` was, or is being, worked out for.
    @ObservationIgnored private var outlookKey: OpenKey?
    @ObservationIgnored private let pricedLibraries = Memo<PricedKey, PricedLibrary>()
    @ObservationIgnored private let openMonths = Memo<OpenKey, OpenMonth>()

    init(library: LibraryStore, prices: PriceStore, plans: PlanStore, preferences: AppPreferences,
         find: @escaping Finder = { plan, library, near, today in
             try await Planner.stopDay(of: plan, library: library, near: near, options: PlannerOptions(today: today))
         }) {
        self.library = library
        self.prices = prices
        self.plans = plans
        self.preferences = preferences
        self.find = find
    }

    // MARK: Status

    /// Whether a check-in is open (Today's attention list).
    var hasDraft: Bool { date != nil }

    /// Where the monthly check-in stands, for Today, Accounts and the sidebar.
    var status: CheckInStatus {
        CheckInSchedule.status(today: .today(), lastCheckIn: library.latestCheckIn, openOn: date ?? unfinished)
    }

    /// The date of a check-in closed with only some of its numbers in: the
    /// library's latest one, without an answer recorded for it, as another
    /// device's *Save* would have.
    var unfinished: CalendarDate? {
        guard let date = preferences.unfinishedCheckIn, library.latestCheckIn == date, !hasAnswer(since: date)
        else { return nil }
        return date
    }

    /// Whether the main plan has an answer recorded on or after `date`.
    private func hasAnswer(since date: CalendarDate) -> Bool {
        guard let main = library.settings.mainPlan else { return false }
        return library.library.headlines(for: main).contains { $0.date >= date }
    }

    /// Whether the library's latest check-in has accounts without a number
    /// of their own. Then it wasn't saved, whichever device it was closed
    /// on, and its answer has to wait.
    var latestIsMissingNumbers: Bool {
        guard let date = library.latestCheckIn, !hasAnswer(since: date) else { return false }
        let groups = library.valuator.checkInGroups(on: date, in: library.library)
        return !library.valuator.checkInEstimates(groups, in: library.library).isEmpty
    }

    /// What a check-in on `date` is. One with values on its date is new all
    /// the same while it's unfinished: here, or on another device, which
    /// shows in the answer its *Save* would have recorded.
    private func kind(of date: CalendarDate) -> CheckInDateKind {
        let waitsForAnswer = date == library.latestCheckIn && library.mainPlan != nil && !hasAnswer(since: date)
        return date == unfinished || waitsForAnswer ? .new : CheckInDateMenu.kind(of: date, in: library.library)
    }

    /// The date a new check-in starts on: the unfinished one's, else today,
    /// or the end of last month in a month's first days
    /// (`CheckInDates.suggested`).
    var suggestedDate: CalendarDate {
        unfinished ?? CheckInDates.suggested(today: .today(), lastCheckIn: library.latestCheckIn)
    }

    /// What the open check-in shows: net worth on its date with the prices
    /// fetched for it and the estimates still standing, the change since the
    /// previous check-in, and the accounts this month's imports updated and
    /// those they didn't.
    var summary: CheckInSummary? { openMonth?.summary }

    /// The open check-in's accounts by what each needs.
    var groups: CheckInGroups? { openMonth?.groups }

    /// The accounts without a number yet, each as it would be if the month
    /// went as usual. Only a new check-in has them: one that was saved, or
    /// that comes before a later one, keeps what it has.
    var estimates: CheckInEstimates? { openMonth?.estimates }

    /// What the month looks like with the estimates: what came in, what was
    /// spent and what was saved, and the budget count them.
    var estimatedValuator: Valuator? { openMonth?.valuator }

    /// The library with the estimates still standing in it, never saved.
    var estimatedLibrary: Library? { openMonth?.library }

    /// The month Budget would open on once it's saved, with the estimates.
    var budgetMonth: BudgetMonth? { openMonth?.budget }

    /// Whether the open check-in can be saved: every number in it is real.
    var canSave: Bool { date != nil && library.canEdit && estimates?.isEmpty != false }

    /// What a check-in's pages value with on `date`: on the open check-in's
    /// date, the library with the prices and rates fetched for it on top,
    /// so its groups and an investment's month show what markets did before
    /// it's saved. A price typed in by hand for the date stays, as
    /// ``save()`` keeps it. On any other date, or without a fetch, the
    /// library's own valuator. It has none of the estimates.
    func valuator(on date: CalendarDate) -> Valuator {
        priced(on: date).valuator
    }

    /// A library with the check-in's prices, and its valuator.
    private struct PricedLibrary {
        var library: Library
        var valuator: Valuator
    }

    private func priced(on date: CalendarDate) -> PricedLibrary {
        guard date == self.date, let fetched = priceList, fetched.date == date,
              !fetched.prices.isEmpty || !fetched.fx.isEmpty
        else { return PricedLibrary(library: library.library, valuator: library.valuator) }
        return pricedLibraries.value(for: PricedKey(revision: library.revision, fetched: fetched)) {
            var priced = library.library
            fetched.merge(into: &priced, policy: .replaceFetched)
            return PricedLibrary(library: priced, valuator: Valuator(library: priced))
        }
    }

    /// A library revision with a fetch on top (``valuator(on:)``).
    private struct PricedKey: Equatable {
        var revision: Int
        var fetched: FetchedPrices
    }

    /// The open check-in as it would be saved now.
    private struct OpenMonth {
        var groups: CheckInGroups
        var estimates: CheckInEstimates
        /// With the prices and the estimates.
        var library: Library
        var valuator: Valuator
        var summary: CheckInSummary
        var budget: BudgetMonth
    }

    /// What the open check-in is worked out from.
    private struct OpenKey: Equatable {
        var date: CalendarDate
        var isNew: Bool
        var revision: Int
        var fetched: FetchedPrices?
    }

    private var openKey: OpenKey? {
        guard let date else { return nil }
        return OpenKey(date: date, isNew: dateKind == .new, revision: library.revision,
                       fetched: priceList?.date == date ? priceList : nil)
    }

    private var openMonth: OpenMonth? {
        guard let key = openKey else { return nil }
        return openMonths.value(for: key) {
            let priced = priced(on: key.date)
            let groups = priced.valuator.checkInGroups(on: key.date, in: priced.library)
            let estimates = key.isNew ? priced.valuator.checkInEstimates(groups, in: priced.library)
                : CheckInEstimates(date: key.date, accounts: [])
            let estimated = estimates.isEmpty ? priced.library : priced.library.with(estimates)
            let valuator = estimates.isEmpty ? priced.valuator : Valuator(library: estimated)
            return OpenMonth(groups: groups, estimates: estimates, library: estimated, valuator: valuator,
                             summary: CheckInSummary(date: key.date, library: estimated),
                             budget: valuator.budgetMonth(estimated.latestBudgetMonth(today: key.date), in: estimated))
        }
    }

    // MARK: A number confirmed

    /// The backup label of ``confirm(_:)``.
    nonisolated static let confirmBackupLabel = "check-in-number"

    /// Records `estimate`, as it was or typed over, as its account's number
    /// on the check-in's date (Tracker's `Library.record(_:)`), with the
    /// files it changes backed up first. A starting estimate becomes an
    /// account of your own.
    func confirm(_ estimate: AccountEstimate) async throws {
        _ = try await library.commit(backingUpAs: Self.confirmBackupLabel) { library in
            if library.accounts[estimate.account]?.isStartingEstimate == true {
                library.adoptStartingEstimates(only: [estimate.account])
            }
            library.record(estimate)
        }
    }

    // MARK: Your last Monday

    /// Works out your last Monday for the check-in as it is now, a moment
    /// after its latest change. Nothing for a past check-in, whose answer
    /// isn't recorded, or without a main plan and a birth date.
    func updateOutlook() {
        guard let key = openKey, let month = openMonth, let plan = library.mainPlan,
              let person = library.settings.person, person.birthDate != nil,
              Self.laterCheckIn(than: key.date, in: library.library) == nil else {
            outlookTask?.cancel()
            outlookKey = nil
            outlook = .none
            return
        }
        guard key != outlookKey else { return }
        outlookKey = key
        outlook = .working(outlook.answer)
        outlookTask?.cancel()
        let near = CheckInAnswer.previousHeadline(before: key.date, in: library.library)?.earliestMonday
        outlookTask = Task { [weak self, find] in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let found: CheckInOutlook
            do {
                let day = try await find(plan, month.library, near, min(key.date, .today()))
                found = .found(CheckInOutlook.answer(day, plan: plan, person: person))
            } catch {
                found = .none
            }
            guard !Task.isCancelled, let self, self.outlookKey == key else { return }
            self.outlook = found
        }
    }

    // MARK: Starting

    /// Opens a check-in on `date` (by default the suggested date), or moves
    /// the open one there, and fetches its prices unless that's turned off
    /// in Settings.
    func begin(on date: CalendarDate? = nil) {
        let date = date ?? self.date ?? suggestedDate
        if date != self.date {
            fetchTask?.cancel()
            fetchTask = nil
            isFetchingPrices = false
            priceList = nil
            self.date = date
            dateKind = kind(of: date)
            if dateKind == .new { preferences.unfinishedCheckIn = date }
        }
        if preferences.fetchPricesOnCheckIn { fetchPrices() }
    }

    /// Closes the check-in without saving. What its imports wrote and what
    /// was confirmed stays, and the check-in goes on from there next time.
    func cancel() {
        fetchTask?.cancel()
        fetchTask = nil
        outlookTask?.cancel()
        outlookTask = nil
        outlookKey = nil
        outlook = .none
        date = nil
        dateKind = nil
        priceList = nil
        isFetchingPrices = false
    }

    // MARK: Prices

    /// Fetches the prices, FX rates and index values the check-in's date
    /// needs for what the library holds then, in the background. With
    /// `refresh`, cached values are fetched again. Called again after an
    /// import, which can add holdings.
    func fetchPrices(refresh: Bool = false) {
        guard let date, prices.canFetch else { return }
        fetchTask?.cancel()
        let snapshot = library.library
        isFetchingPrices = true
        fetchTask = Task { [weak self] in
            guard let self else { return }
            let fetched = await prices.fetch(for: snapshot, on: date, refresh: refresh)
            guard !Task.isCancelled else { return }
            adopt(fetched)
            isFetchingPrices = false
        }
    }

    /// Takes a fetch's result for the open check-in's date (the previews
    /// hand it one).
    func adopt(_ fetched: FetchedPrices) {
        guard fetched.date == date else { return }
        priceList = fetched
    }

    // MARK: Saving

    /// Writes the check-in's fetched prices, FX rates and index values into
    /// the library and waits until the files are written. A value typed in
    /// by hand for the date (under *Prices*) stays
    /// (`MergePolicy.replaceFetched`). Then
    /// closes the check-in, starts the main plan's run that records this
    /// month's answer (`PlanStore.recordCheckInAnswer(on:)`, without waiting
    /// for it: the confirmation shows its progress, then the answer) and
    /// returns what to show in the confirmation.
    ///
    /// The plan runs on today's data, so its answer (and the year's first
    /// baseline) is recorded only when no value is dated after the check-in:
    /// a past check-in records none and returns ``CheckInSaveResult/laterCheckIn``.
    /// If the write fails, the error is thrown and the check-in stays open.
    @discardableResult
    func save() async throws -> CheckInSaveResult {
        guard let date, let summary else { throw CheckInStoreError.noCheckIn }
        guard library.phase == .ready else { throw LibraryStoreError.notLoaded }
        if let left = estimates?.count, left > 0 { throw CheckInStoreError.estimatesLeft(left) }
        let fetched = priceList?.date == date ? priceList : nil
        // Also the values of accounts brought up to date on its day before it began.
        let hasEarlier = library.library.allValuations.contains { $0.date == date && $0.betweenCheckIns }
        if fetched != nil || hasEarlier {
            try await library.commit { library in
                fetched?.merge(into: &library, policy: .replaceFetched)
                library.makeCheckIn(on: date)
            }
        }
        cancel()
        if preferences.unfinishedCheckIn == date { preferences.unfinishedCheckIn = nil }
        let later = Self.laterCheckIn(than: date, in: library.library)
        if later == nil { plans.recordCheckInAnswer(on: date) }
        return CheckInSaveResult(date: date, netWorth: summary.netWorth.total, change: summary.change?.total,
                                 laterCheckIn: later)
    }

    /// The library's latest check-in when it's after `date`, i.e. when a
    /// check-in on `date` is a past one: then saving it records no answer
    /// and no baseline. `nil` when `date` is the latest check-in (or later).
    nonisolated static func laterCheckIn(than date: CalendarDate, in library: Library) -> CalendarDate? {
        library.latestCheckInDate.flatMap { $0 > date ? $0 : nil }
    }
}

/// What a saved check-in produced, for the confirmation:
/// "Saved · Net worth 312.480 € (▲ 4.210)".
struct CheckInSaveResult: Hashable, Sendable {
    var date: CalendarDate
    /// Net worth on the check-in date.
    var netWorth: Decimal
    /// The change since the previous check-in; `nil` for the first one.
    var change: ValueChange?
    /// The library's latest check-in, when it's after this one: this was a
    /// past check-in, so no answer was recorded for it.
    var laterCheckIn: CalendarDate?

    /// Whether this was a past check-in (see ``laterCheckIn``).
    var isPast: Bool { laterCheckIn != nil }
}

enum CheckInStoreError: Error, Equatable, Sendable, LocalizedError {
    case noCheckIn
    /// This many accounts are still estimated.
    case estimatesLeft(Int)

    var errorDescription: String? {
        switch self {
        case .noCheckIn: "There's no check-in in progress."
        case .estimatesLeft(let count):
            "\(Wording.count(count, "account")) still \(count == 1 ? "needs" : "need") a real number."
        }
    }
}

/// Your last Monday if a check-in were saved as it is, worked out as its
/// numbers come in. The full answer is recorded once it's saved.
enum CheckInOutlook: Equatable, Sendable {
    /// There's none to work out, or it couldn't be.
    case none
    /// It's being worked out; the last one found, if any, is from before
    /// the latest change.
    case working(RetirementAnswer?)
    case found(RetirementAnswer)

    /// The latest answer found, also while the next is worked out.
    var answer: RetirementAnswer? {
        switch self {
        case .none: nil
        case .working(let last): last
        case .found(let answer): answer
        }
    }

    var isWorking: Bool { if case .working = self { true } else { false } }

    /// `day` as an answer, with the age on it.
    static func answer(_ day: StopDay, plan: PlanDocument, person: Person) -> RetirementAnswer {
        let confidence = plan.simulation.effectiveConfidence.doubleValue
        switch day {
        case .now: return RetirementAnswer(confidence: confidence, canRetireNow: true)
        case .never: return RetirementAnswer(confidence: confidence)
        case .monday(let monday):
            let age = person.age(on: monday)
            let birthday = age.flatMap { age in person.birthDate?.adding(years: age) }
            return RetirementAnswer(confidence: confidence, earliestAge: age, earliestDate: birthday,
                                    earliestMonday: monday)
        }
    }
}
