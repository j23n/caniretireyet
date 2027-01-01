import Foundation
import Importer
import Model
import Testing
@testable import CanIRetireYet

/// Banks' and brokers' files in one import (UI.md, "Import"; IMPORT.md,
/// "Banks and brokers together"): the files listed together, the Words step
/// for a broker's word the app doesn't know, and the broker's trades on
/// Review. Made-up accounts and files.
struct ImportBrokerTests {
    private static let locale = Locale(identifier: "en_US")
    private static let today: CalendarDate = "2026-02-12"

    private static var library: Library {
        var library = Library(accounts: [
            Account(id: "checking", name: "Checking", kind: .cash, currency: .usd, opened: "2020-01-01",
                    institution: "Example Bank"),
            Account(id: "broker", name: "Brokerage", kind: .brokerage, currency: .usd, opened: "2020-01-01",
                    institution: "Example Brokerage", valuation: .trades),
        ], instruments: [
            Instrument(id: "vti", name: "Total Market", kind: .etf, currency: .usd, unit: .share,
                       assetClasses: .single(.equity), ticker: "VTI"),
        ])
        library.settings.baseCurrency = .usd
        library.upsert(Valuation(account: "checking", date: "2025-12-31", balance: 5000))
        return library
    }

    private static let statement = """
        Date,Amount,Description,Balance
        01/15/2026,-1000.00,Online transfer,4000.00
        01/20/2026,-40.00,Corner Books,3960.00
        """

    private static let trades = """
        Date,Type,Symbol,Quantity,Price,Amount
        01/16/2026,Deposit,,,,1000.00
        01/22/2026,Buy,VTI,2,300.00,-600.00
        """

    private static let strangeWord = "\n01/25/2026,Journaled shares,VTI,1,,"

    private static func flow(trades: String = trades, library: Library = library) -> ImportFlow {
        var flow = ImportFlow(library: library)
        flow.open(files: [(name: "example-brokerage.csv", data: Data(trades.utf8)),
                          (name: "checking-jan.csv", data: Data(statement.utf8))])
        return flow
    }

    @Test func aBrokersFileIsListedAfterTheBanks() {
        let flow = Self.flow()
        let rows = flow.fileRows(today: Self.today, locale: Self.locale)
        #expect(rows.map(\.name) == ["checking-jan.csv", "example-brokerage.csv"])
        #expect(rows.map(\.accountName) == ["Checking", "Brokerage"])
        #expect(rows.map(\.covers) == ["Jan 1 – 31", "Jan 16 – 22"])
        #expect(rows.map(\.check) == [.addsUp, .allRead])
        #expect(rows.map(\.detail) == ["Example Bank · 2 lines", "Example Brokerage · 2 trades"])
        #expect(rows.map(\.offersDays) == [true, false])
        #expect(flow.steps == [.file, .preview, .done])
        #expect(flow.stepText == "Step 1 of 2")
        #expect(flow.displayName == "2 files")
    }

    @Test func aWordTheAppDoesntKnowIsAskedBeforeReview() throws {
        var flow = Self.flow(trades: Self.trades + Self.strangeWord)
        #expect(flow.steps == [.file, .types, .preview, .done])
        flow.goForward()
        #expect(flow.step == .types)
        #expect(flow.wordsTitle == "What is “Journaled shares”?")
        #expect(flow.nextStep == nil)
        #expect(flow.continueHint == "Say what “Journaled shares” is to continue.")
        let word = try #require(flow.askedWords.first)
        #expect(word.detail(today: Self.today, locale: Self.locale).text
            == "1 row in example-brokerage.csv, Jan 25: 1 VTI, no money in or out.")
        // The file is read but for the word, which isn't a row that can't be.
        #expect(flow.fileRow(0, today: Self.today, locale: Self.locale)?.check == .allRead)

        flow.answer(word: "Journaled shares", with: .transferIn)
        // It stays, to change it.
        #expect(flow.askedWords.map(\.type) == [.transferIn])
        #expect(flow.nextStep == .preview)
        #expect(flow.fileRow(0, today: Self.today, locale: Self.locale)?.linesText == "3 trades")

        flow.answer(word: "Journaled shares", with: TradeTypeWords.ignore)
        #expect(flow.nextStep == .preview)
        #expect(flow.fileRow(0, today: Self.today, locale: Self.locale)?.linesText == "2 trades")
    }

    @Test func aWordAnsweredBeforeIsntAskedAgain() throws {
        var flow = Self.flow(trades: Self.trades + Self.strangeWord)
        flow.answer(word: "Journaled shares", with: .transferIn)
        let batch = try #require(flow.batch)
        var library = Self.library
        for remembered in batch.rememberedProfiles(in: library) {
            library.importProfiles[remembered.profile.id] = remembered.profile
        }
        let again = Self.flow(trades: Self.trades + Self.strangeWord, library: library)
        #expect(again.askedWords.isEmpty)
        #expect(again.steps == [.file, .preview, .done])
        #expect(ImportRemembered.list(batch.rememberedProfiles(in: Self.library),
                                      fileNames: [0: "example-brokerage.csv", 1: "checking-jan.csv"],
                                      before: Self.library, after: library).map(\.scope).sorted()
            == ["its bank's next statement", "its broker's next file"])
    }

    @Test func reviewListsTheBrokersTradesAndItsDepositsLine() throws {
        let flow = Self.flow()
        #expect(flow.batchPairedTransfers == 1)
        let accounts = flow.reviewAccounts
        #expect(accounts.map(\.linesText) == ["2 lines", "2 trades"])
        #expect(accounts.map(\.hasTrades) == [false, true])
        #expect(accounts.map(\.isNew) == [false, true])
        #expect(accounts.first?.balance == 3960)

        let trades = try #require(flow.reviewTrades(of: "broker", today: Self.today, locale: Self.locale))
        #expect(trades.items.map(\.title.text) == ["Paid in", "Bought 2 VTI"])
        #expect(trades.items.map(\.subtitle) == ["Jan 16", "Jan 22 · at $300.00"])
        #expect(trades.items.map(\.amount) == [1000, -600])
        #expect(trades.matches.map(\.title.text) == ["Checking's $1,000 on Jan 15 is this deposit"])
    }

    /// A broker's file that names two accounts: each has its own trades.
    @Test func aFileOfTwoAccountsIsCountedOnEach() throws {
        var library = Self.library
        library.accounts["broker"]?.name = "Individual"
        library.accounts["ira"] = Account(id: "ira", name: "Retirement", kind: .brokerage, currency: .usd,
                                          opened: "2020-01-01")
        var flow = ImportFlow(library: library)
        flow.open(files: [(name: "export.csv", data: Data("""
            Date,Account,Type,Symbol,Quantity,Price,Amount
            01/16/2026,Individual,Deposit,,,,1000.00
            01/22/2026,Individual,Buy,VTI,2,300.00,-600.00
            01/23/2026,Retirement,Deposit,,,,500.00
            """.utf8))])
        flow.setBatchAccount("broker", forFile: 0)
        #expect(flow.reviewAccounts.map(\.account) == ["broker", "ira"])
        #expect(flow.reviewAccounts.map(\.linesText) == ["2 trades", "1 trade"])
        #expect(flow.reviewTrades(of: "ira", today: Self.today, locale: Self.locale)?.items.count == 1)
    }

    /// A broker's file alone has a Review too, over its trades' days.
    @Test func aBrokersFileAloneIsReviewed() throws {
        var flow = ImportFlow(library: Self.library)
        flow.open(Data(Self.trades.utf8), fileName: "history.csv")
        #expect(flow.isBatch)
        #expect(flow.hasTrades)
        let row = try #require(flow.fileRows(today: Self.today, locale: Self.locale).first)
        #expect(row.needsAccount)
        #expect(row.detail == "Broker not known · 2 trades")
        #expect(flow.firstLines(ofFile: 0, today: Self.today, locale: Self.locale).map(\.text)
            == ["Jan 16 · Paid in", "Jan 22 · Bought · Total Market"])
        flow.setBatchAccount("broker", forFile: 0)
        #expect(flow.reviewDay == "2026-01-22")
        #expect(flow.reviewAccounts.map(\.linesText) == ["2 trades"])
        #expect(flow.statementCharts == nil)
        #expect(flow.batchPairedTransfers == 0)
        #expect(flow.blockers.isEmpty)
    }
}
