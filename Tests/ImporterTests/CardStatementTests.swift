import Foundation
@testable import Importer
import Model
import Testing
import TestSupport
import Tracker

/// A credit card's statement (IMPORT.md, "Credit cards"): its signs, what
/// each line is, its values, and the bank line that paid it. Made-up
/// accounts and files.
struct CardStatementTests {
    static let today: CalendarDate = "2026-04-12"

    static func library(owes balance: Decimal? = nil) -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto corrente", kind: .cash, currency: .eur, opened: "2020-01-01",
                    institution: "Fineco"),
            Account(id: "visa", name: "Visa Oro", kind: .creditCard, currency: .eur, opened: "2021-01-01",
                    institution: "Fineco"),
            Account(id: "mutuo", name: "Mutuo Bancaria", kind: .mortgage, currency: .eur, opened: "2021-01-01"),
        ])
        library.upsert(Valuation(account: "conto", date: "2025-12-31", balance: 5000))
        if let balance { library.upsert(Valuation(account: "visa", date: "2025-12-31", balance: balance)) }
        return library
    }

    /// As many cards write it: purchases above zero, a payment and a refund below.
    static let turned = """
        Date,Description,Amount
        2026-01-04,Esselunga Milano,60.00
        2026-01-09,Trattoria da Mario,45.50
        2026-01-15,PAYMENT RECEIVED - THANK YOU,-200.00
        2026-01-20,Libreria Verdi,30.00
        2026-01-22,Refund Libreria Verdi,-30.00
        2026-01-28,Treno Milano Roma,79.00
        """

    static func session(_ csv: String, account: AccountID = "visa") throws -> ImportSession {
        var session = try ImportSession(data: Data(csv.utf8))
        session.proposeMapping(layout: .statement)
        session.profile.constants.account = account
        return session
    }

    static func preview(_ csv: String, account: AccountID = "visa", in library: Library = library(),
                        _ edit: (inout ImportSession) -> Void = { _ in }) throws -> ImportPreview {
        var session = try session(csv, account: account)
        edit(&session)
        return session.preview(against: library, today: today)
    }

    static func batch(_ files: [(String, String)], library: Library = library()) -> StatementBatch {
        StatementBatch(files: files.map { (name: $0.0, data: Data($0.1.utf8)) }, library: library, today: today)
    }

    static func imported(_ batch: StatementBatch, into library: Library = library()) -> Library {
        let previews = batch.previews(against: library, today: today).map(\.preview)
        return batch.apply(previews, to: library, remembering: false, today: today).result.library
    }

    // MARK: - Signs

    @Test func purchasesWrittenAboveZeroAreTurned() throws {
        let preview = try Self.preview(Self.turned)
        #expect(preview.statementLines.map(\.amount) == [-60, d("-45.5"), 200, -30, 30, -79])
        #expect(preview.statementLines.map(\.statementClass)
            == [.spending, .spending, .transfer, .spending, .spending, .spending])
        #expect(preview.statementLines.map(\.category) == ["supermarket", "restaurants", nil, nil, nil, nil])
        #expect(preview.statementLines.allSatisfy { !$0.needsAnswer })
    }

    @Test func purchasesWrittenBelowZeroAreKept() throws {
        let csv = Self.turned.replacingOccurrences(of: ",-", with: ",+")
            .replacingOccurrences(of: #",(\d)"#, with: ",-$1", options: .regularExpression)
            .replacingOccurrences(of: ",+", with: ",")
        let preview = try Self.preview(csv)
        #expect(preview.statementLines.map(\.amount) == [-60, d("-45.5"), 200, -30, 30, -79])
    }

    @Test func aMonthOfPaymentsAloneIsRead() throws {
        for (written, amount) in [("-200.00", Decimal(200)), ("200.00", 200)] {
            let preview = try Self.preview("Date,Description,Amount\n2026-01-15,Autopay payment,\(written)\n")
            #expect(preview.statementLines.map(\.amount) == [amount], "\(written)")
        }
    }

    /// One purchase and one payment that doesn't say what it is: the bank's
    /// line of the payment decides, and without one the signs stay.
    @Test func theBanksLineDecidesATie() throws {
        let csv = "Date,Description,Amount\n2026-01-04,Esselunga Milano,60.00\n2026-01-15,SDD 1234,-200.00\n"
        #expect(try Self.preview(csv).statementLines.map(\.amount) == [60, -200])
        var library = Self.library()
        library.upsert(BankLine(account: "conto", date: "2026-01-14", id: "bill", amount: -200,
                                statementClass: .spending))
        let lines = try Self.preview(csv, in: library).statementLines
        #expect(lines.map(\.amount) == [-60, 200])
        #expect(lines.map(\.statementClass) == [.spending, .transfer])
        #expect(lines.allSatisfy { !$0.needsAnswer })
    }

    @Test func aColumnKeepsItsOwnSigns() throws {
        let preview = try Self.preview(Self.turned) { session in
            for index in session.profile.columns.indices where session.profile.columns[index].field == .amount {
                session.profile.columns[index].format = ImportFormat(liabilitySign: .asWritten)
            }
        }
        #expect(preview.statementLines.map(\.amount) == [60, d("45.5"), -200, 30, -30, 79])
    }

    @Test func columnsOfTheirOwnSayTheSign() throws {
        let preview = try Self.preview("""
            Date,Description,Debit,Credit
            2026-01-04,Esselunga Milano,60.00,
            2026-01-15,Payment,,200.00
            """)
        #expect(preview.statementLines.map(\.amount) == [-60, 200])
        #expect(preview.statementLines.last?.statementClass == .transfer)
    }

    @Test func signsAreKeptAsWrittenWhenAsked() throws {
        let preview = try Self.preview(Self.turned) { $0.profile.defaults.liabilitySign = .asWritten }
        #expect(preview.statementLines.first?.amount == 60)
    }

    // MARK: - Values

    @Test func aFileWithoutBalancesGivesTheCardItsLines() throws {
        let preview = try Self.preview(Self.turned)
        #expect(preview.records.isEmpty)
        #expect(preview.lines.count == 6)
        #expect(preview.issues.contains { $0.kind == .cardWithoutBalance("visa") })
        #expect(!preview.issues.contains { $0.kind == .needsOpeningBalance("visa") })
        let result = preview.apply(to: Self.library())
        #expect(result.hasChanges)
        #expect(result.library.lines(for: "visa").count == 6)
        #expect(result.library.valuations(for: "visa").isEmpty)
        // Again, it finds the same lines.
        let again = try Self.preview(Self.turned, in: result.library)
        #expect(!again.apply(to: result.library).hasChanges)
    }

    @Test func theBalanceFollowsFromTheValueBefore() throws {
        let preview = try Self.preview(Self.turned, in: Self.library(owes: -200))
        let library = preview.apply(to: Self.library(owes: -200)).library
        let value = try #require(library.valuations(for: "visa").last)
        #expect(value.date == "2026-01-31")
        #expect(value.balance == d("-184.5"))
        // What a card owes says nothing about money in and out.
        #expect(!value.hasMoneyInOut && value.oneOff == nil && value.tax == nil)
        #expect(library.problems().isEmpty)
    }

    /// The balance column says what's owed, above or below zero.
    @Test(arguments: [("260.00", "60.00", "-60.00", "200.00"), ("-260.00", "-60.00", "-60.00", "200.00"),
                      ("260.00", "60.00", "60.00", "-200.00")])
    func whatTheFileSaysIsOwedIsBelowZero(first: String, last: String, purchase: String, payment: String) throws {
        let preview = try Self.preview("""
            Date,Description,Amount,Balance
            2026-01-04,Esselunga Milano,\(purchase),\(first)
            2026-01-15,Payment received,\(payment),\(last)
            """)
        #expect(preview.runningBalanceBreaks == 0)
        #expect(preview.records.map(\.imported.balance) == [-60])
        #expect(preview.statementLines.map(\.amount) == [-60, 200])
    }

    // MARK: - What a line is

    /// The same amount every month is the bill, not pay, and money in that
    /// nothing explains is asked about.
    @Test func moneyIntoACardIsntIncome() throws {
        let preview = try Self.preview("""
            Date,Description,Amount
            2026-01-02,Bar Centrale,-3.00
            2026-01-15,ACME,100.00
            2026-02-02,Bar Centrale,-100.00
            2026-02-15,ACME,100.00
            2026-03-02,Bar Centrale,-3.00
            2026-03-15,ACME,100.00
            2026-03-20,Zinsen,1.00
            """)
        let into = preview.statementLines.filter { $0.amount > 0 }
        #expect(into.allSatisfy { $0.statementClass == .spending && $0.needsAnswer })
    }

    @Test func aBankLineInTheLibraryPaidTheCard() throws {
        var library = Self.library()
        library.upsert(BankLine(account: "conto", date: "2026-01-14", id: "bill", amount: -200, text: "SDD 1234",
                                statementClass: .spending))
        library.upsert(BankLine(account: "conto", date: "2026-01-22", id: "shop", amount: -30, text: "Farmacia",
                                statementClass: .spending))
        let csv = Self.turned.replacingOccurrences(of: "PAYMENT RECEIVED - THANK YOU", with: "ref 9981")
        let lines = try Self.preview(csv, in: library).statementLines
        #expect(lines[2].source == .paired("conto"))
        #expect(lines[2].statementClass == .transfer)
        #expect(lines[2].otherAccount == "conto")
        // Something bought for the same amount isn't the payment.
        library.upsert(BankLine(account: "conto", date: "2026-01-14", id: "bill", amount: -200, text: "Esselunga",
                                statementClass: .spending, category: "supermarket"))
        #expect(try Self.preview(csv, in: library).statementLines[2].needsAnswer)
        // A refund isn't a payment, though the bank paid the same amount that day.
        #expect(lines[4].statementClass == .spending)
        #expect(lines[4].otherAccount == nil)
    }

    @Test func moneyMovedFromACardChangesNoOtherAccount() throws {
        let library = Self.library(owes: -200)
        let preview = try Self.preview(Self.turned, in: library) { $0.setStatementAsset(.moved("conto"), forRow: 4) }
        #expect(preview.records.map(\.imported.key.account) == ["visa"])
        #expect(preview.statementLines[2].otherAccount == "conto")
        #expect(preview.lines[2].isConfirmed)
    }

    // MARK: - With the bank's statement

    /// The bank's January and February, with the card's bill in both.
    static let bank = """
        Data;Importo;Descrizione
        15/01/2026;-200,00;Addebito SDD 1234
        20/01/2026;60,00;Bonifico da Anna Bianchi
        27/01/2026;3.000,00;Stipendio ACME
        15/02/2026;-184,50;Addebito SDD 1234
        """
    static let card = turned + """

        2026-02-03,Farmacia Centrale,12.00
        2026-02-15,PAYMENT RECEIVED - THANK YOU,-184.50
        2026-02-27,Esselunga Milano,41.00
        """

    @Test func theBillIsPairedWithTheBanksLine() {
        let library = Self.library(owes: -200)
        let batch = Self.batch([("fineco-conto.csv", Self.bank), ("fineco-carta.csv", Self.card)], library: library)
        #expect(batch.files.map(\.account) == ["conto", "visa"])
        let previews = batch.previews(against: library, today: Self.today).map(\.preview)
        let bank = previews[0].statementLines, card = previews[1].statementLines
        // Paying the card is still what the bank account spent.
        #expect(bank[0].statementClass == .spending && bank[0].otherAccount == "visa")
        #expect(bank[3].statementClass == .spending && bank[3].otherAccount == "visa")
        #expect(card.filter { $0.source == .paired("conto") }.map(\.amount) == [200, d("184.5")])
        // The 60 spent on the card isn't the 60 that came in.
        #expect(card[0].statementClass == .spending && bank[1].statementClass != .transfer)
    }

    /// A bank line that names a card pairs with that card's payment, not with
    /// another card's of the same amount.
    @Test func aNamedCardIsTheOnePaired() {
        var library = Self.library()
        library.accounts["amex"] = Account(id: "amex", name: "Amex Blu", kind: .creditCard, currency: .eur,
                                           opened: "2021-01-01")
        let bank = """
            Data;Importo;Descrizione
            15/01/2026;-200,00;Addebito Visa Oro
            27/01/2026;3.000,00;Stipendio ACME
            """
        let batch = Self.batch([("fineco-conto.csv", bank), ("amex-blu.csv", Self.turned),
                                ("visa-oro.csv", Self.turned)], library: library)
        #expect(batch.files.map(\.account) == ["conto", "amex", "visa"])
        var lines: [AccountID: [StatementLine]] = [:]
        for (file, preview) in batch.previews(against: library, today: Self.today) {
            guard let account = batch.files[file].account else { continue }
            lines[account] = preview.statementLines
        }
        #expect(lines["conto"]?.first?.otherAccount == "visa")
        #expect(lines["amex"]?.allSatisfy { $0.source != .paired("conto") } == true)
        #expect(lines["visa"]?.filter { $0.source == .paired("conto") }.map(\.amount) == [200])
    }

    /// Nothing in the card's file says which sign is a purchase, and the bank
    /// paid both amounts that week: the line that names the card settles it.
    @Test func theBankLineNamingTheCardSettlesItsSigns() throws {
        let bank = """
            Date,Description,Amount
            2026-01-10,SDD 1234,-60.00
            2026-01-15,Addebito Visa Oro,-200.00
            """
        let card = """
            Date,Description,Amount
            2026-01-10,Esselunga Milano,60.00
            2026-01-15,Movimento 4411,-200.00
            """
        let imported = try Self.preview(bank, account: "conto").apply(to: Self.library()).library
        #expect(try Self.preview(card, in: imported).lines.map(\.amount) == [-60, 200])
        // Without it, either could have paid the card, and the file's signs stay.
        let unnamed = try Self.preview(bank.replacingOccurrences(of: "Addebito Visa Oro", with: "SDD 4411"),
                                       account: "conto").apply(to: Self.library()).library
        #expect(try Self.preview(card, in: unnamed).lines.map(\.amount) == [60, -200])
    }

    @Test func importingBothCountsEachPurchaseOnce() {
        let before = Self.library(owes: -200)
        let batch = Self.batch([("fineco-conto.csv", Self.bank), ("fineco-carta.csv", Self.card)], library: before)
        let library = Self.imported(batch, into: before)
        let valuator = Valuator(library: library)
        let january = valuator.spendingMonth("2026-01", in: library)
        let february = valuator.spendingMonth("2026-02", in: library)
        #expect(january.spent == d("124.5"))
        #expect(january.spending.amount(of: "groceries") == 60)
        #expect(february.spent == 53)
        #expect(january.moves.isEmpty && february.moves.isEmpty)
        #expect(january.unexplained == 0 && february.unexplained == 0)
        #expect(february.cardsByPayment.isEmpty)
        // The savings rate knows only the bank's money out.
        #expect(library.valuations(for: "conto").first { $0.date == "2026-01-31" }?.moneyOut == 140)
    }

    @Test func theDebtSpendingPaysIsNamed() throws {
        let preview = try Self.preview("""
            Date,Description,Amount
            2026-01-02,Rata Mutuo Bancaria,-800.00
            2026-01-15,Addebito Visa Oro,-200.00
            2026-01-27,Stipendio,3000.00
            """, account: "conto")
        #expect(preview.lines.map(\.otherAccount) == ["mutuo", "visa", nil])
        #expect(preview.lines.map(\.statementClass) == [.spending, .spending, .income])
    }

    /// A payment sorted by hand, or by a rule, still says which card it paid,
    /// and importing the file again doesn't forget it.
    @Test func aSortedPaymentStillNamesTheCard() throws {
        let csv = "Date,Description,Amount\n2026-01-15,Addebito Visa Oro,-200.00\n2026-01-20,SDD 1234,-90.00\n"
        let sorted = try Self.preview(csv, account: "conto") { $0.statementLineClasses[2] = .spending }
        #expect(sorted.lines.map(\.otherAccount) == ["visa", nil])
        let ruled = try Self.preview(csv, account: "conto") {
            $0.profile.rules = [StatementRule(match: "Addebito Visa", statementClass: .spending, category: "bills")]
        }
        #expect(ruled.lines.map(\.otherAccount) == ["visa", nil])

        var library = Self.library()
        library.save(sorted.lines.map { line in
            var line = line
            line.otherAccount = "visa"
            line.confirmed = true
            return line
        })
        let again = try Self.preview(csv, account: "conto", in: library)
        #expect(again.lines.map(\.otherAccount) == ["visa", "visa"])
    }

    /// Only a debt is paid: a line kept as a move to savings and then sorted
    /// as spending pays none.
    @Test func spendingThatWasAMoveToSavingsPaysNoDebt() throws {
        let csv = "Date,Description,Amount\n2026-01-20,SDD 1234,-90.00\n"
        var library = Self.library()
        library.accounts["risparmi"] = Account(id: "risparmi", name: "Risparmi", kind: .savings, currency: .eur,
                                               opened: "2020-01-01")
        library.save(try Self.preview(csv, account: "conto", in: library).lines.map { line in
            var line = line
            line.statementClass = .spending
            line.otherAccount = "risparmi"
            line.confirmed = true
            return line
        })
        #expect(try Self.preview(csv, account: "conto", in: library).lines.map(\.otherAccount) == [nil])
    }

    // MARK: - Whose statement

    @Test func aFileThatSaysCardIsTheCards() {
        let batch = Self.batch([("fineco.csv", Self.bank), ("carta-fineco-gennaio.csv", Self.turned)])
        #expect(batch.files.map(\.account) == ["conto", "visa"])
        #expect(StatementBatch.statementAccounts(in: Self.library()).map(\.id) == ["conto", "visa"])
    }
}
