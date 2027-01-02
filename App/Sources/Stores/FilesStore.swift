import Foundation
import Importer
import Model
import Observation
import Tracker

/// Adding files from banks and brokers, any of them at any time (UI.md,
/// "Files"): it reads what was picked, dropped or opened from another app,
/// keeps what only you can say about it, and after every change fetches
/// today's prices and works the plan's answer out again.
///
/// Everything it changes can be taken back with ``undo()``, until the next change.
@Observable @MainActor
final class FilesStore {
    /// What just happened, in the line that floats over the page.
    struct Notice: Equatable {
        var text: AmountSentence
        fileprivate var change: LibraryChange?
        var canUndo: Bool { change != nil }
    }

    /// The files added last, until the app is closed.
    struct Latest: Equatable {
        var batch: ImportMark
        /// How many transactions and trades are new, by account.
        var counts: [AccountID: Int]
    }

    /// A file that couldn't be read, or only once someone says what's in its columns.
    struct Unread: Identifiable, Equatable {
        var file: UnreadFile
        fileprivate(set) var data: AddedFile?
        let id = UUID()
        /// Whether naming its columns can help.
        var asksForColumns: Bool { data != nil && (file.reason == .columns || file.reason == .rows) }
    }

    /// Whether the system's file picker shows (``AddingFiles``).
    var isPicking = false
    private(set) var isAdding = false
    private(set) var notice: Notice?
    private(set) var latest: Latest?
    private(set) var unread: [Unread] = []
    /// The rows of an added file that couldn't be read.
    private(set) var leftOut: [ImportID: [ImportCellError]] = [:]
    /// Words for a kind of trade that nothing knows, by file.
    private(set) var unknownTypes: [ImportID: [String: Int]] = [:]
    /// What was read of the files whose account isn't known.
    private(set) var unknown: [ImportID: UnknownFile] = [:]

    private let library: LibraryStore
    private let prices: PriceStore
    private let plans: PlanStore
    private let navigation: AppNavigation
    private let preferences: AppPreferences
    /// What was opened before the library was ready.
    @ObservationIgnored private var early: [URL] = []
    /// One thing after the other.
    @ObservationIgnored private var work: Task<Void, Never>?
    @ObservationIgnored private var shownOverview: (key: OverviewKey, value: FilesOverview)?

    init(library: LibraryStore, prices: PriceStore, plans: PlanStore, navigation: AppNavigation, preferences: AppPreferences) {
        self.library = library
        self.prices = prices
        self.plans = plans
        self.navigation = navigation
        self.preferences = preferences
    }

    // MARK: What the page shows

    private struct OverviewKey: Equatable {
        var revision: Int
        var reading: Int
        var batch: ImportMark?
        var today: CalendarDate
    }

    func overview(today: CalendarDate = .today()) -> FilesOverview {
        // It follows an edit a moment later, without another revision.
        let reading = library.reading
        let key = OverviewKey(revision: library.revision, reading: library.readRevision, batch: latest?.batch, today: today)
        if let shownOverview, shownOverview.key == key { return shownOverview.value }
        let overview = FilesOverview(library.records, reading: reading, valuator: library.valuator,
                                     latest: latest?.batch, today: today)
        shownOverview = (key, overview)
        return overview
    }

    /// How many transactions and trades the files added last brought to each
    /// account, as long as they're there.
    var newCounts: [AccountID: Int] {
        guard let latest else { return [:] }
        let accounts = Set(library.records.imports.values.filter { $0.batch == latest.batch }.flatMap(\.accounts))
        return latest.counts.filter { accounts.contains($0.key) }
    }

    // MARK: Adding

    /// Opens the system's file picker, once a sheet that's open has closed.
    func pick() {
        guard library.canEdit else { return }
        if navigation.sheet == nil { isPicking = true } else { navigation.leaveSheet { [weak self] _ in self?.isPicking = true } }
    }

    /// Adds files and shows the page with what came of them.
    func add(_ urls: [URL]) {
        guard !urls.isEmpty else { return }
        guard library.phase == .ready, !navigation.finishesOnboarding else {
            early += urls
            return
        }
        navigation.sheet = nil
        navigation.showFiles()
        enqueue { [self] in
            isAdding = true
            defer { isAdding = false }
            let read = await AddedFileReader.read(urls)
            await add(read.files, unread: read.unread)
        }
    }

    /// Adds what was opened from another app while the library wasn't open yet.
    func addEarlyFiles() {
        guard !early.isEmpty, library.phase == .ready, !navigation.finishesOnboarding else { return }
        let urls = early
        early = []
        add(urls)
    }

    /// Adds files that were read, and says what came of it.
    func add(_ files: [AddedFile], unread failed: [UnreadFile] = []) async {
        let today = CalendarDate.today(), now = Int(Date().timeIntervalSince1970)
        let batch = ImportMark(on: today, device: EncryptedSyncStore.deviceName)
        let guess = preferences.guessedMonth
        let result = await change(files) { records, library in
            let result = records.add(files, in: batch, library: library, addedAt: now, today: today)
            if !result.added.isEmpty { records.replaceGuesses(month: guess, since: library, today: today) }
            return result
        }
        guard let result else { return }
        unknown.merge(result.value.unknown) { $1 }
        leftOut.merge(result.value.leftOut) { $1 }
        unknownTypes.merge(result.value.unknownTypes) { $1 }
        // The same file again takes the place of its card.
        let again = failed + result.value.unread
        unread.removeAll { card in again.contains { $0.id == card.file.id && ($0.id != nil || $0.name == card.file.name) } }
        unread += failed.map { Unread(file: $0) }
        unread += result.value.unread.map { file in Unread(file: file, data: files.first { $0.id == file.id }) }
        let count = result.value.added.count
        if count > 0 {
            latest = Latest(batch: batch, counts: result.counts)
            notice = Notice(text: AmountSentence(FilesWords.added(count)), change: result.change)
            changed()
        } else {
            notice = result.value.known.isEmpty ? nil : Notice(text: "Already here. Nothing changed.")
        }
    }

    /// Says which account a file is for.
    func file(_ id: ImportID, to account: AccountID) {
        let name = library.records.accounts[account]?.name ?? ""
        enqueue { [self] in
            guard let record = library.records.imports[id], let original = await original(of: id) else {
                library.reportError("The file couldn't be opened, so it wasn't added to \(name). Check your connection, then try again.")
                return
            }
            await add(original, record: record, to: account, session: nil, saying: "Added to \(name)")
        }
    }

    /// Adds a file whose columns were set by hand.
    func add(_ unread: Unread, session: ImportSession) {
        guard let file = unread.data else { return }
        enqueue { [self] in
            self.unread.removeAll { $0.id == unread.id }
            await add(file, record: nil, to: nil, session: session, saying: FilesWords.added(1))
        }
    }

    private func add(_ file: AddedFile, record: ImportRecord?, to account: AccountID?, session: ImportSession?,
                     saying words: String) async {
        let today = CalendarDate.today(), now = Int(Date().timeIntervalSince1970)
        let batch = record?.batch ?? ImportMark(on: today, device: EncryptedSyncStore.deviceName)
        let guess = preferences.guessedMonth
        let result = await change([file]) { records, library in
            let result = records.add(file, to: account, session: session, in: batch, library: library,
                                     addedAt: record?.addedAt ?? now, today: today)
            if !result.added.isEmpty { records.replaceGuesses(month: guess, since: library, today: today) }
            return result
        }
        guard let result else { return }
        unknown[file.id] = result.value.unknown[file.id]
        leftOut.merge(result.value.leftOut) { $1 }
        unknownTypes.merge(result.value.unknownTypes) { $1 }
        unread += result.value.unread.map { Unread(file: $0, data: file) }
        guard !result.value.added.isEmpty else {
            notice = result.value.known.isEmpty ? nil : Notice(text: "Already here. Nothing changed.")
            return
        }
        let counts = latest?.batch == batch ? latest?.counts ?? [:] : [:]
        latest = Latest(batch: batch, counts: counts.merging(result.counts) { $0 + $1 })
        notice = Notice(text: AmountSentence(words), change: result.change)
        changed()
    }

    /// The file as it was added; `nil` when it can't be had now.
    private func original(of id: ImportID) async -> AddedFile? {
        guard let name = library.records.imports[id]?.file, let data = try? await library.originalFile(of: id) else { return nil }
        return AddedFile(name: name, data: data)
    }

    /// Reads a file that waits for its account once more, to show some of
    /// its rows after the app was opened again.
    func look(at id: ImportID) async {
        guard unknown[id] == nil, let file = await original(of: id) else { return }
        let records = library.records, shown = library.library
        let found = await Task.detached(priority: .userInitiated) {
            records.unknownFile(file, library: shown, today: .today())
        }.value
        if let found, library.records.imports[id]?.unfiled != nil { unknown[id] = found }
    }

    func forget(_ unread: Unread) {
        self.unread.removeAll { $0.id == unread.id }
    }

    // MARK: What you say

    /// Takes one file back.
    func remove(_ id: ImportID) {
        change(saying: "File removed") { $0.removeImport(id) }
        unknown[id] = nil
    }

    func answer(_ gap: Gap, _ kind: GapAnswer.Kind, saying words: AmountSentence) {
        change(saying: words) { $0.answer(gap, kind) }
    }

    func answer(_ pair: PaymentPair, _ answer: PaymentAnswer) {
        change(saying: answer == .onePayment ? "Counted once" : "Counted as two") { $0.answer(pair, answer) }
    }

    /// Notes what an account was worth on a day, and what was paid in since
    /// the value before. A round amount of first launch becomes an account
    /// of yours, and one that has no trades yet takes typed values from then
    /// on. A first value takes its part of the round amount it belongs to.
    func type(_ worth: Decimal, of account: AccountID, on date: CalendarDate = .today(), paidIn: Decimal? = nil,
              saying words: AmountSentence) {
        let batch = ImportMark(on: .today(), device: EncryptedSyncStore.deviceName)
        change(saying: words) { records in
            let before = records.library()
            if records.accounts[account]?.isStartingEstimate == true {
                var after = before
                after.adoptStartingEstimates(only: [account])
                records.record(after, over: before)
            }
            if records.accounts[account]?.recordsTrades == true { records.accounts[account]?.valuation = .balance }
            if records.accounts[account]?.offersTypedValues == true { records.accounts[account]?.values = .typed }
            records.type(worth, of: account, on: date, paidIn: paidIn, batch: batch)
            records.replaceGuesses(month: nil, since: before, today: .today())
        }
    }

    /// Notes what an account really had on a day, where its transactions
    /// don't lead to it. A first balance takes its part of the round amount
    /// of first launch it belongs to.
    func setBalance(_ balance: Decimal, of account: AccountID, on date: CalendarDate, saying words: AmountSentence) {
        let batch = ImportMark(on: .today(), device: EncryptedSyncStore.deviceName)
        change(saying: words) { records in
            let before = records.library()
            records.setBalance(balance, of: account, on: date, batch: batch)
            records.replaceGuesses(month: nil, since: before, today: .today())
        }
    }

    func removeBalance(of account: AccountID, on date: CalendarDate) {
        change(saying: "Balance removed") { $0.typedValues[ValuationKey(account: account, date: date)] = nil }
    }

    /// Takes the last change back.
    func undo() {
        guard let change = notice?.change else { return }
        notice = nil
        enqueue { [self] in
            do {
                try await library.undo(change)
                if let batch = latest?.batch, !library.records.imports.values.contains(where: { $0.batch == batch }) { latest = nil }
                changed()
            } catch {
                library.reportError(LibraryStore.describe(error))
            }
        }
    }

    func clearNotice() { notice = nil }

    // MARK: Changing the records

    private func change(saying words: AmountSentence, _ edit: @escaping (inout Records) -> Void) {
        enqueue { [self] in
            do {
                guard let change = try await library.updateRecords({ edit(&$0) }) else { return }
                notice = Notice(text: words, change: change)
                changed()
            } catch {
                library.reportError(LibraryStore.describe(error))
            }
        }
    }

    /// Works a change out in the background, since a file can have
    /// thousands of rows, and again when something else changed meanwhile.
    private func change<Value: Sendable>(
        _ files: [AddedFile], _ edit: @escaping @Sendable (inout Records, Library) -> Value
    ) async -> (value: Value, change: LibraryChange?, counts: [AccountID: Int])? {
        while !Task.isCancelled {
            guard library.canEdit else { return nil }
            let before = library.records, shown = library.library
            let (after, value) = await Task.detached(priority: .userInitiated) {
                var records = before
                let value = edit(&records, shown)
                return (records, value)
            }.value
            guard library.records == before else { continue }
            do {
                let added = files.filter { after.imports[$0.id] != nil }.map { ($0.id, $0.data) }
                let change = try await library.updateRecords(files: Dictionary(added) { $1 }) { $0 = after }
                return (value, change, library.library.countsOfNew(since: shown))
            } catch {
                library.reportError(LibraryStore.describe(error))
                return nil
            }
        }
        return nil
    }

    private func enqueue(_ step: @escaping @MainActor () async -> Void) {
        let before = work
        work = Task {
            await before?.value
            await step()
        }
    }

    /// Waits until everything asked for is done, for tests.
    func settle() async { await work?.value }

    // MARK: After a change

    @ObservationIgnored private var pricing: Task<Void, Never>?

    /// Works the answer out with what changed, and again once today's prices are in.
    private func changed() {
        let today = CalendarDate.today()
        plans.recordCheckInAnswer(on: today)
        pricing?.cancel()
        guard preferences.fetchesPrices, prices.canFetch else { return }
        pricing = Task { [weak self] in
            await self?.findPriceSources()
            await self?.fetchPrices(on: today)
            await self?.fillPastPrices()
        }
    }

    /// Finds where the prices of instruments that files brought come from:
    /// the first listing in their currency. The others wait under *Prices*.
    private func findPriceSources() async {
        let instruments = library.library.instruments.values.filter { $0.priceSource == nil && ($0.isin ?? $0.ticker) != nil }
            .map(\.id).sorted()
        guard !instruments.isEmpty else { return }
        let finder = PriceSourceFinder()
        finder.prepare(instruments, library: library.library)
        await finder.searchAll(prices: prices)
        // An ISIN is one thing; a ticker can be another company's elsewhere.
        let sources = finder.chosenSources.filter { id, source in
            guard let instrument = library.library.instruments[id] else { return false }
            return instrument.isin != nil || source.symbol.caseInsensitiveCompare(instrument.ticker ?? "") == .orderedSame
        }
        guard !Task.isCancelled, !sources.isEmpty else { return }
        try? library.setPriceSources(sources)
    }

    /// Fetches the prices of the past days that files brought. What can't be
    /// fetched is among what's to do on Today.
    private func fillPastPrices() async {
        guard !Task.isCancelled else { return }
        let filler = PastPriceFiller()
        filler.prepare(library: library, prices: prices)
        await filler.run(library: library, prices: prices)
    }

    private func fetchPrices(on date: CalendarDate) async {
        let fetched = await prices.fetch(for: library.library, on: date)
        guard !Task.isCancelled, library.canEdit, !(fetched.prices.isEmpty && fetched.fx.isEmpty) else { return }
        let before = library.library
        do {
            try library.update { fetched.merge(into: &$0, policy: .replaceFetched) }
            if library.library != before { plans.recordCheckInAnswer(on: date) }
        } catch {
            library.reportError(LibraryStore.describe(error))
        }
    }
}
