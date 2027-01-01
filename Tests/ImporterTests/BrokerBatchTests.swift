import Foundation
@testable import Importer
import Model
import Testing
import TestSupport

/// Bank statements and a broker's files imported together (IMPORT.md,
/// "Banks and brokers together"): the account decides how a file is read,
/// and a deposit is the line that paid it. Made-up accounts and files.
struct BrokerBatchTests {
    static let today: CalendarDate = "2026-02-12"

    static func library() -> Library {
        var library = Library(accounts: [
            Account(id: "checking", name: "Checking", kind: .cash, currency: .usd, opened: "2020-01-01",
                    institution: "Example Bank"),
            Account(id: "savings", name: "High-yield savings", kind: .savings, currency: .usd, opened: "2020-01-01",
                    institution: "Other Bank"),
            Account(id: "broker", name: "Brokerage", kind: .brokerage, currency: .usd, opened: "2020-01-01",
                    institution: "Example Brokerage", valuation: .trades),
        ], instruments: [
            Instrument(id: "vti", name: "Total Market", kind: .etf, currency: .usd, unit: .share,
                       assetClasses: .single(.equity), ticker: "VTI"),
        ])
        library.upsert(Valuation(account: "checking", date: "2025-12-31", balance: 5000))
        return library
    }

    static let statement = """
        Date,Amount,Description,Balance
        01/15/2026,-1000.00,Online transfer,4000.00
        01/20/2026,-40.00,Corner Books,3960.00
        """

    static let trades = """
        Date,Type,Symbol,Quantity,Price,Amount
        01/16/2026,Deposit,,,,1000.00
        01/22/2026,Buy,VTI,2,300.00,-600.00
        01/25/2026,Journaled shares,VTI,1,,
        """

    static func batch(_ files: [(String, String)], library: Library = library()) -> StatementBatch {
        StatementBatch(files: files.map { (name: $0.0, data: Data($0.1.utf8)) }, library: library,
                       takesTrades: true, today: today)
    }

    @Test func aBrokersFileIsReadAsTradesNextToAStatement() throws {
        let batch = Self.batch([("example-bank.csv", Self.statement), ("example-brokerage.csv", Self.trades)])
        #expect(batch.files.map(\.hasTrades) == [false, true])
        #expect(batch.files.map(\.account) == ["checking", "broker"])
        // The broker's file is imported first, whatever the order given.
        let previews = batch.previews(against: Self.library(), today: Self.today)
        #expect(previews.map(\.file) == [1, 0])
        let result = batch.apply(previews.map(\.preview), to: Self.library(), remembering: true, today: Self.today)
        #expect(result.result.library.trades(for: "broker").map(\.type) == [.deposit, .buy])
        #expect(result.remembered.map(\.profile.layout) == [.statement, .trades])
    }

    /// The bank's line that paid the deposit is money moved, and the
    /// deposit counts once.
    @Test func aDepositIsTheLineThatPaidIt() throws {
        let batch = Self.batch([("example-bank.csv", Self.statement), ("example-brokerage.csv", Self.trades)])
        let previews = batch.previews(against: Self.library(), today: Self.today)
        let line = try #require(previews.last?.preview.statementLines.first { $0.amount == -1000 })
        #expect(line.statementClass == .transfer)
        guard case .trade(let key) = line.source else {
            Issue.record("the line isn't the deposit's: \(line.source)")
            return
        }
        #expect(key.account == "broker")
        let library = ImportPreview.apply(previews.map(\.preview), to: Self.library()).library
        #expect(library.trades(for: "broker").count { $0.type == .deposit } == 1)
        #expect(library.valuations(for: "checking").last?.moneyOut == 40)
    }

    /// The account chosen decides how the file is read.
    @Test func theAccountDecidesHowAFileIsRead() {
        let library = Self.library()
        var batch = Self.batch([("export.csv", Self.trades), ("download.csv", Self.statement)])
        #expect(batch.files.map(\.hasTrades) == [true, false])
        batch.setAccount("savings", forFile: 0, library: library, today: Self.today)
        batch.setAccount("broker", forFile: 1, library: library, today: Self.today)
        #expect(batch.files.map(\.hasTrades) == [false, true])
        #expect(batch.files.map(\.account) == ["savings", "broker"])
        batch.setAccount("broker", forFile: 0, library: library, today: Self.today)
        #expect(batch.files[0].hasTrades)
        #expect(Set(batch.accounts(in: library).map(\.id)) == ["checking", "savings", "broker"])
    }

    /// A brokerage kept as a balance would leave every trade out, so a
    /// broker's file isn't its, however plainly the file's name says so.
    @Test func aBrokerageKeptAsABalanceTakesNoTrades() {
        var library = Self.library()
        library.accounts["broker"]?.valuation = .balance
        let batch = Self.batch([("example-brokerage.csv", Self.trades)], library: library)
        #expect(batch.files.map(\.hasTrades) == [true])
        #expect(batch.files.map(\.account) == [nil])
        #expect(batch.accounts(in: library).map(\.id) == ["checking", "savings"])
    }

    /// Without `takesTrades` every file is a statement.
    @Test func aStatementsBatchReadsEveryFileAsAStatement() {
        let batch = StatementBatch(files: [(name: "export.csv", data: Data(Self.trades.utf8))],
                                   library: Self.library(), today: Self.today)
        #expect(batch.files.map(\.hasTrades) == [false])
        #expect(batch.accounts(in: Self.library()).map(\.id) == ["checking", "savings"])
    }

    /// The broker's own name for the account is the account chosen.
    @Test func theOneNameInTheAccountColumnIsTheChosenAccounts() throws {
        let named = """
            Date,Account,Type,Symbol,Quantity,Price,Amount
            01/16/2026,Individual 01,Deposit,,,,1000.00
            01/22/2026,Individual 01,Buy,VTI,2,300.00,-600.00
            """
        var batch = Self.batch([("export.csv", named)])
        #expect(batch.files.first?.account == nil)
        batch.setAccount("broker", forFile: 0, library: Self.library(), today: Self.today)
        let preview = try #require(batch.previews(against: Self.library(), today: Self.today).first?.preview)
        #expect(preview.newAccounts.isEmpty)
        #expect(preview.records.allSatisfy { $0.imported.key.account == "broker" })
    }

    /// A word that isn't known says its rows, and is remembered once answered.
    @Test func anUnknownWordSaysItsRowsAndIsRemembered() throws {
        let library = Self.library()
        var batch = Self.batch([("example-brokerage.csv", Self.trades)])
        let session = try #require(batch.files.first?.session)
        #expect(session.tradeTypeValues.filter { $0.type == nil }.map(\.value) == ["Journaled shares"])
        #expect(session.rows(ofTradeType: "Journaled shares")
            == [ImportSession.TradeTypeRow(date: "2026-01-25", quantity: 1, instrument: "VTI", amount: nil)])
        batch.editSession(ofFile: 0, library: library, today: Self.today) {
            $0.setTradeType(.transferIn, for: "Journaled shares")
        }
        let previews = batch.previews(against: library, today: Self.today).map(\.preview)
        let after = batch.apply(previews, to: library, remembering: true, today: Self.today).result.library
        #expect(after.trades(for: "broker").last?.type == .transferIn)
        let next = Self.batch([("history.csv", Self.trades)], library: after)
        #expect(next.files.first?.accountSource == .profile)
        #expect(next.files.first?.session.tradeTypeValues.allSatisfy { $0.type != nil } == true)
    }
}
