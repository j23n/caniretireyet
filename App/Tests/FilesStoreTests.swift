import Foundation
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// Adding files in the app (UI.md, "Files"), with the US example library
/// and the made-up files of ``PreviewFiles``.
@MainActor
struct FilesStoreTests {
    private func model(_ name: String = #function) async -> AppModel {
        let suite = "files-\(name)"
        UserDefaults().removePersistentDomain(forName: suite)
        let model = AppModel.preview(PreviewLibrary.us, defaults: suite)
        await model.start()
        return model
    }

    private func add(_ files: [PreviewFiles.File], to model: AppModel) async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let urls = try files.map { file in
            let url = folder.appendingPathComponent(file.name)
            try Data(file.text.utf8).write(to: url)
            return url
        }
        model.files.add(urls)
        await model.files.settle()
    }

    @Test func filesFindTheirAccounts() async throws {
        let model = await model()
        try await add(PreviewFiles.all, to: model)
        #expect(model.navigation.todayPath.count == 1 || model.navigation.sidebarSelection == .files)
        #expect(model.files.notice?.text.text == "3 files added")
        #expect(model.files.latest?.counts["checking"] == 10)
        #expect(model.files.latest?.counts["savings"] == 2)
        #expect(model.library.library.valuations(for: "checking").last?.balance == PreviewLibrary.d("16781.15"))
        #expect(model.files.overview().unfiled.map(\.file) == ["brokerage-trades.csv"])
        #expect(model.files.unread.map(\.file.name) == ["notes.csv"])

        // A file taken back has nothing new any more.
        let savings = try #require(model.library.records.imports(of: "savings").first { $0.file == "export-2.csv" })
        model.files.remove(savings.id)
        await model.files.settle()
        #expect(model.files.newCounts == ["checking": 10])
        model.files.undo()
        await model.files.settle()
        #expect(model.files.newCounts == ["checking": 10, "savings": 2])
    }

    @Test func undoTakesTheFilesBack() async throws {
        let model = await model()
        let before = model.library.library
        try await add(PreviewFiles.all, to: model)
        model.files.undo()
        await model.files.settle()
        #expect(model.library.library.valuations(for: "checking") == before.valuations(for: "checking"))
        #expect(model.library.library.months == before.months)
        #expect(model.files.notice == nil && model.files.latest == nil)
    }

    @Test func aWaitingFileGoesToTheAccountYouName() async throws {
        let model = await model()
        try await add([PreviewFiles.brokerage], to: model)
        let waiting = try #require(model.files.overview().unfiled.first)
        #expect(model.files.unknown[waiting.id]?.accounts == ["brokerage", "roth-ira"])
        let trades = model.library.library.trades(for: "brokerage").count
        model.files.file(waiting.id, to: "brokerage")
        await model.files.settle()
        #expect(model.files.overview().unfiled.isEmpty)
        #expect(model.library.library.trades(for: "brokerage").count == trades + 3)
        #expect(model.files.notice?.text.text == "Added to Brokerage")
    }

    @Test func theSameFileAgainChangesNothing() async throws {
        let model = await model()
        try await add([PreviewFiles.checking], to: model)
        let library = model.library.library
        try await add([PreviewFiles.checking], to: model)
        #expect(model.files.notice?.text.text == "Already here. Nothing changed.")
        #expect(model.files.notice?.canUndo == false)
        #expect(model.library.library == library)
    }

    @Test func aTypedValueCanBeTakenBack() async throws {
        let model = await model()
        model.files.type(160_000, of: "401k", saying: "401(k) is now $160,000")
        await model.files.settle()
        #expect(model.library.library.valuations(for: "401k").last?.balance == 160_000)
        model.files.undo()
        await model.files.settle()
        #expect(model.library.library.valuations(for: "401k") == PreviewLibrary.us.valuations(for: "401k"))
    }

    @Test func aFileOpenedDuringFirstLaunchIsAddedAfterIt() async throws {
        let model = await model()
        model.navigation.finishesOnboarding = true
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent(PreviewFiles.checking.name)
        try Data(PreviewFiles.checking.text.utf8).write(to: url)
        model.files.add([url])
        await model.files.settle()
        #expect(model.files.latest == nil)
        model.navigation.finishesOnboarding = false
        // The model notices by itself.
        for _ in 0..<100 where model.files.latest == nil { try await Task.sleep(for: .milliseconds(50)) }
        #expect(model.files.latest?.counts["checking"] == 10)
    }

    @Test func anAccountTakesWhatItHoldsOffARoundAmount() async throws {
        let suite = "files-\(#function)"
        UserDefaults().removePersistentDomain(forName: suite)
        var library = Library()
        library.settings.baseCurrency = .usd
        StarterSetup.addEstimates(StarterAnswers(cash: 40_000), to: &library, on: "2026-10-15")
        let model = AppModel.preview(library, defaults: suite)
        await model.start()
        let estimate = try #require(model.library.library.openStartingEstimates.first)
        try await add([PreviewFiles.checking], to: model)
        #expect(model.library.library.valuations(for: estimate.id).last?.balance == PreviewLibrary.d("23218.85"))
        model.files.undo()
        await model.files.settle()
        #expect(model.library.library.valuations(for: estimate.id).map(\.balance) == [40_000])
    }

    @Test func aSetBalanceCorrectsTheDifference() async throws {
        let model = await model()
        try await add([PreviewFiles.checking], to: model)
        let account = try #require(model.library.account("checking"))
        #expect(model.library.canSetBalance(account))
        let day: CalendarDate = "2026-12-31"
        model.files.setBalance(16_700, of: "checking", on: day, saying: "Set")
        await model.files.settle()
        let lines = model.library.library.lines(for: "checking")
        let corrected = lines.first { $0.isCorrection }
        let correction = try #require(corrected)
        #expect(correction.amount == PreviewLibrary.d("-81.15"))
        #expect(model.library.library.valuations(for: "checking").last?.balance == 16_700)
        #expect(model.library.isSetBalance(ValuationKey(account: "checking", date: day)))
        #expect(model.library.account("checking")?.values == account.values)
        #expect(MonthLineEdit(correction).phrase.isEmpty)

        model.files.removeBalance(of: "checking", on: day)
        await model.files.settle()
        #expect(model.library.library.valuations(for: "checking").last?.balance == PreviewLibrary.d("16781.15"))
        model.files.undo()
        await model.files.settle()
        #expect(model.library.library.valuations(for: "checking").last?.balance == 16_700)
    }

    @Test func theWordsOfASetBalance() {
        let words = FilesWords(today: "2027-01-14", locale: Locale(identifier: "en_US"))
        let checking = Account(id: "a", name: "Checking", kind: .cash, currency: .usd, opened: "2026-01-01")
        let card = Account(id: "b", name: "Card", kind: .creditCard, currency: .usd, opened: "2026-01-01")
        let worked = Records.WorkedOutBalance(amount: 2300, addsUp: false, hasEarlier: true)
        #expect(words.balance(nil, workedOut: worked, in: checking)?.text == "Your transactions come to $2,300.00.")
        #expect(words.balance(2260, workedOut: worked, in: checking)?.text.contains("The difference of $40.00 is added") == true)
        #expect(words.balance(nil, workedOut: .init(amount: -50, addsUp: false, hasEarlier: true), in: card)?.text == "Your transactions come to $50.00.")
        #expect(words.balance(2260, workedOut: .init(amount: 2300, addsUp: true, hasEarlier: true), in: checking)?.text.contains("nothing to correct") == true)
        #expect(words.balance(5, workedOut: .init(addsUp: false, hasEarlier: false), in: checking) == nil)
        // Nothing to count a difference from, so none is added.
        #expect(words.balance(2260, workedOut: .init(amount: 2300, addsUp: false, hasEarlier: false), in: checking)?.text
            == "Your transactions come to $2,300.00.")
        #expect(words.balanceSet(2260, on: "2027-01-14", in: checking).text == "Checking is now $2,260.00")
        #expect(words.balanceSet(2260, on: "2027-01-02", in: checking).text == "Checking is $2,260.00 on Jan 2")
    }

    @Test func theWordsSayWhatIsMissing() {
        let words = FilesWords(today: "2027-01-14", locale: Locale(identifier: "en_US"))
        #expect(words.day("2027-01-13") == "Jan 13")
        #expect(words.lastAdded("2026-12-02") == "Last added Dec 2")
        #expect(words.lastAdded("2027-01-14") == "Last added today")
        #expect(FilesWords.waiting(2) == "2 files need their account")
    }
}
