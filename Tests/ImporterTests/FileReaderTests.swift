import Foundation
@testable import Importer
import Model
import Testing
import TestSupport

/// Files added to the library, any of them, in any order.
@Suite struct FileReaderTests {
    private func library(_ accounts: [Account] = [checking, savings, brokerage]) -> Library {
        var library = Library(accounts: accounts)
        library.settings.baseCurrency = .usd
        return library
    }

    private static let checking = Account(id: "checking", name: "Checking", kind: .cash, currency: .usd,
                                          opened: "2024-01-01")
    private static let savings = Account(id: "savings", name: "High-yield savings", kind: .savings, currency: .usd,
                                         opened: "2024-01-01")
    private static let brokerage = Account(id: "brokerage", name: "Brokerage", kind: .brokerage, currency: .usd,
                                           opened: "2024-01-01")

    private func file(_ rows: String...) -> Data {
        Data((["Date,Description,Amount,Balance"] + rows).joined(separator: "\n").utf8)
    }

    private func read(_ reading: FileReading) throws -> ReadFile {
        guard case .read(let file) = reading else {
            Issue.record("Not read: \(reading)")
            throw CancellationError()
        }
        return file
    }

    private var december: Data {
        file("12/10/2026,City Parking,-24.00,976.00", "12/15/2026,Salary ACME,2000.00,2976.00",
             "12/20/2026,Corner Grocery,-76.00,2900.00")
    }

    @Test func aFileSaysItsDaysItsLinesAndItsTwoBalances() throws {
        var reader = FileReader(library: library([Self.checking]), today: "2027-01-14")
        let file = try read(reader.read("checking.csv", december, account: "checking"))
        #expect(file.covers == ["checking": "2026-12-10"..."2026-12-20"])
        #expect(file.lines.map(\.amount) == [-24, 2000, -76])
        #expect(file.values.map(\.date) == ["2026-12-09", "2026-12-20"])
        #expect(file.values.map(\.balance) == [1000, 2900])
        #expect(file.values.allSatisfy { !$0.hasMoneyInOut })
        #expect(file.source == .chosen)
    }

    @Test func onlyInterestAndMoneyInReadsLikeSavings() throws {
        var reader = FileReader(library: library([Self.checking]), today: "2027-01-14")
        guard case .unknown(let asked) = reader.read("export-2.csv", file(
            "12/05/2026,FROM CHECKING,400.00,31276.35", "12/31/2026,INTEREST PAID,101.88,31378.23")) else {
            Issue.record("It doesn't say whose it is")
            return
        }
        #expect(asked.suggestion.kind == .savings)
        #expect(asked.suggestion.name == "Savings")
    }

    @Test func newestFirstSaysTheSame() throws {
        var reader = FileReader(library: library(), today: "2027-01-14")
        let turned = file("12/20/2026,Corner Grocery,-76.00,2900.00", "12/15/2026,Salary ACME,2000.00,2976.00",
                          "12/10/2026,City Parking,-24.00,976.00")
        let a = try read(reader.read("a.csv", december, account: "checking"))
        let b = try read(reader.read("b.csv", turned, account: "checking"))
        #expect(Set(a.lines.map(\.id)) == Set(b.lines.map(\.id)))
        #expect(a.values == b.values)
    }

    @Test func aBalanceColumnThatDoesntAddUpGivesOnlyTheLastBalance() throws {
        var reader = FileReader(library: library(), today: "2027-01-14")
        let broken = file("12/10/2026,City Parking,-24.00,976.00", "12/20/2026,Corner Grocery,-76.00,2900.00")
        let file = try read(reader.read("a.csv", broken, account: "checking"))
        #expect(file.values.map(\.balance) == [2900])
    }

    @Test func aFileNobodyKnowsAsksWhoseItIsAndShowsItsRows() throws {
        var reader = FileReader(library: library(), today: "2027-01-14")
        guard case .unknown(let file) = reader.read("export (3).csv", december) else {
            Issue.record("Expected a question")
            return
        }
        #expect(file.lines.map(\.text) == ["City Parking", "Salary ACME", "Corner Grocery"])
        #expect(Set(file.accounts) == ["checking", "savings"])
        #expect(file.days == "2026-12-10"..."2026-12-20")
        #expect(!file.hasTrades)
    }

    @Test func linesThatAreHereAlreadySayWhoseItIs() throws {
        var reader = FileReader(library: library(), today: "2027-01-14")
        _ = reader.read("first.csv", december, account: "savings")
        let later = file("12/15/2026,Salary ACME,2000.00,2976.00", "12/20/2026,Corner Grocery,-76.00,2900.00",
                         "01/13/2027,Rent,-900.00,2000.00")
        let found = try read(reader.read("another name.csv", later))
        #expect(found.source == .overlap)
        #expect(Array(found.covers.keys) == ["savings"])
    }

    @Test func theBalanceItStartsFromSaysWhoseItIs() throws {
        var library = library()
        library.upsert(Valuation(account: "savings", date: "2026-11-30", balance: 1000))
        library.upsert(Valuation(account: "checking", date: "2026-11-30", balance: 512))
        var reader = FileReader(library: library, today: "2027-01-14")
        let found = try read(reader.read("export.csv", december))
        #expect(found.source == .balance)
        #expect(Array(found.covers.keys) == ["savings"])
    }

    @Test func theNextFileOfABankIsKnownByItsName() throws {
        var reader = FileReader(library: library(), today: "2027-01-14")
        _ = reader.read("ExampleBank5521_Activity_20261210_20261220.csv", december, account: "checking")
        let next = file("01/05/2027,Rent,-900.00,100.00", "01/13/2027,Cafe,-4.00,96.00")
        let known = try read(reader.read("ExampleBank5521_Activity_20270105_20270113 (1).csv", next))
        #expect(known.source == .fileName)
        // The same columns from another account of the bank: the format alone doesn't say whose it is.
        let other = file("01/02/2027,Interest,4.00,904.00", "01/13/2027,Moved,-4.00,900.00")
        guard case .unknown(let asked) = reader.read("ExampleBank9034_Activity_20270102_20270113.csv", other) else {
            Issue.record("Expected a question")
            return
        }
        #expect(asked.accounts.first == "checking")
    }

    @Test func filesAddedTogetherHelpEachOther() throws {
        var reader = FileReader(library: library(), today: "2027-01-14")
        // The first is known only once the second, which its name tells, is read.
        let readings = reader.read([("export.csv", december), ("checking-2026.csv", file(
            "12/01/2026,Opening,1000.00,1000.00", "12/10/2026,City Parking,-24.00,976.00",
            "12/15/2026,Salary ACME,2000.00,2976.00", "12/20/2026,Corner Grocery,-76.00,2900.00"))])
        let files = readings.compactMap { if case .read(let file) = $0 { file } else { nil } }
        #expect(files.map(\.source) == [.overlap, .named])
        #expect(files.allSatisfy { Array($0.covers.keys) == ["checking"] })
    }

    @Test func aNameDoesntWinOverOtherBalances() throws {
        var library = library()
        library.upsert(Valuation(account: "checking", date: "2026-12-15", balance: 50))
        var reader = FileReader(library: library, today: "2027-01-14")
        guard case .unknown = reader.read("checking.csv", december) else {
            Issue.record("Expected a question")
            return
        }
    }

    @Test func theFirstFilesStartTheirAccounts() throws {
        var reader = FileReader(library: library([]), today: "2027-01-14")
        let readings = reader.read([
            ("checking-activity.csv", december),
            ("savings.csv", file("12/01/2026,Interest,4.00,504.00", "12/31/2026,Interest,4.00,508.00")),
        ])
        let files = try readings.map(read)
        #expect(files.flatMap(\.newAccounts).map(\.name) == ["Checking", "Savings"])
        #expect(files.flatMap(\.newAccounts).map(\.kind) == [.cash, .savings])
        #expect(files.map(\.source) == [.started, .started])
    }

    @Test func dayAndMonthAreSettledByTheOrderOfTheRows() throws {
        var reader = FileReader(library: library(), today: "2027-01-14")
        let days = file("05/11/2026,Cafe,-4.00,96.00", "09/11/2026,Cafe,-4.00,92.00", "02/12/2026,Cafe,-4.00,88.00",
                        "08/12/2026,Cafe,-4.00,84.00")
        let file = try read(reader.read("a.csv", days, account: "checking"))
        #expect(file.covers["checking"] == "2026-11-05"..."2026-12-08")
    }

    @Test(arguments: ["directa.csv", "fineco.csv", "degiro.csv", "ibkr.csv"])
    func aBrokersFileGivesTradesAndStartsAnAccount(_ name: String) throws {
        var reader = FileReader(library: library([]), today: "2026-12-31")
        let file = try read(reader.read(name, Samples.data("trades/\(name)")))
        #expect(!file.trades.isEmpty)
        #expect(file.newAccounts.count == 1)
        #expect(file.lines.isEmpty && file.values.isEmpty)
        #expect(Set(file.trades.map(\.account)) == Set(file.newAccounts.map(\.id)))
        #expect(file.covers.count == 1)
        #expect(!file.newInstruments.isEmpty)
        // The next one, and the same one, are known.
        let again = try read(reader.read("other.csv", Samples.data("trades/\(name)")))
        #expect(again.newAccounts.isEmpty)
        #expect(again.trades.map(\.id) == file.trades.map(\.id))
    }

    // MARK: A broker's file that starts mid-way

    private func broker(_ rows: String...) -> Data {
        Data((["Date,Type,Symbol,Quantity,Price,Fees,Amount"] + rows).joined(separator: "\n").utf8)
    }

    private func typed(_ value: Valuation?) -> Library {
        var account = Self.brokerage
        account.valuation = .balance
        var library = library([account])
        if let value { library.upsert(value) }
        return library
    }

    @Test func tradesAfterAValueDontReplaceIt() throws {
        let file = broker("2026-12-14,Deposit,,,,,1000.00", "2026-12-15,Buy,VTI,2,374.10,0,-748.20")
        var reader = FileReader(library: typed(Valuation(account: "brokerage", date: "2026-11-30", balance: 50000)), today: "2026-12-31")
        #expect(try read(reader.read("a.csv", file, account: "brokerage")).startsTrades.isEmpty)
        // All its history says what's in it.
        reader = FileReader(library: typed(Valuation(account: "brokerage", date: "2026-12-20", balance: 1000)), today: "2026-12-31")
        #expect(try read(reader.read("a.csv", file, account: "brokerage")).startsTrades == ["brokerage"])
    }

    @Test(arguments: [
        ["2026-12-15,Sell,VTI,2,374.10,0,748.20"],
        ["2026-12-01,Buy,VTI,2,374.10,0,-748.20", "2026-12-15,Buy,VTI,2,374.10,0,-748.20"],
        ["2026-12-01,Deposit,,,,,100.00", "2026-12-02,Buy,VTI,2,374.10,0,-748.20", "2026-12-15,Buy,VTI,2,374.10,0,-748.20"],
    ]) func aNewAccountWhoseTradesStartMidWayNeedsAValue(_ rows: [String]) throws {
        let data = Data((["Date,Type,Symbol,Quantity,Price,Fees,Amount"] + rows).joined(separator: "\n").utf8)
        var reader = FileReader(library: library([]), today: "2026-12-31")
        let file = try read(reader.read("Broker trades.csv", data))
        let account = try #require(file.newAccounts.first)
        #expect(file.needsValues == [account.id])
        #expect(reader.library.accounts[account.id]?.recordsTrades == false)
    }

    @Test func aDepositBookedAfterItsBuyIsFine() throws {
        var reader = FileReader(library: library([]), today: "2026-12-31")
        let file = try read(reader.read("Broker trades.csv", broker(
            "2026-12-14,Buy,VTI,2,374.10,0,-748.20", "2026-12-16,Deposit,,,,,1000.00", "2026-12-20,Buy,VTI,0.5,374.10,0,-187.05")))
        #expect(file.needsValues.isEmpty)
    }

    @Test func aFileThatIsntATableSaysSo() {
        var reader = FileReader(library: library(), today: "2027-01-14")
        guard case .unread(let pdf) = reader.read("a.pdf", Data("%PDF-1.4\n".utf8)),
              case .unread(let words) = reader.read("b.csv", Data("hello,world\nno,numbers\n".utf8)) else {
            Issue.record("Expected neither to be read")
            return
        }
        #expect(pdf.reason == .file(.binaryFile(.pdf)))
        #expect(words.reason == .columns)
    }

    @Test func aSpreadsheetOfValuesStillGoesIn() throws {
        var reader = FileReader(library: library([]), today: "2026-12-31")
        let file = try read(reader.read("net worth.csv", Samples.data("us-export.csv")))
        #expect(!file.values.isEmpty)
        #expect(!file.newAccounts.isEmpty)
    }

    @Test func whatABankAlwaysWritesInAFilesName() {
        #expect(FileName.signature("ExampleBank5521_Activity_20261115_20261220 (2).csv") == ["examplebank5521", "activity"])
        #expect(FileName.signature("checking-2025.csv") == ["checking"])
        #expect(!FileName.isTelling(FileName.signature("export (3).csv")))
        #expect(FileName.isTelling(FileName.signature("umsaetze-4711.csv")))
    }
}
