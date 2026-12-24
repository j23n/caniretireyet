import Foundation
@testable import Importer
import Model
import Testing

/// Cash from a machine on a bank statement (IMPORT.md, "Classes"), with a
/// wallet and without one. A made-up current account.
struct StatementCashTests {
    private static let csv = """
        Data;Importo;Descrizione
        02/11/2026;-50,00;Prelievo bancomat sportello 12
        05/11/2026;-120,00;Prelievo Contanti Deposito Sicuro
        06/11/2026;-2,20;ATM Milano biglietti
        09/11/2026;-18,00;Cash e Risparmio supermercato
        20/11/2026;40,00;Versamento contanti
        """

    private static func library(walletSince opened: CalendarDate?) -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto corrente", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "deposito", name: "Deposito Sicuro", kind: .savings, currency: .eur, opened: "2020-01-01"),
        ])
        library.upsert(Valuation(account: "conto", date: "2026-10-31", balance: 1_000))
        if let opened {
            library.accounts["wallet"] = Account(id: "wallet", name: "Cash e Risparmio", kind: .wallet, currency: .eur,
                                                 opened: opened, values: .typed)
            library.upsert(Valuation(account: "wallet", date: opened, balance: 15, source: .manual))
            library.upsert(Valuation(account: "wallet", date: "2026-11-30", balance: 20, source: .manual))
        }
        return library
    }

    private static func preview(_ library: Library) throws -> ImportPreview {
        var session = try ImportSession(data: Data(csv.utf8))
        session.proposeMapping(layout: .statement)
        session.profile.constants.account = "conto"
        return session.preview(against: library, today: "2026-12-02")
    }

    @Test func cashGoesIntoTheWallet() throws {
        let library = Self.library(walletSince: "2026-10-31")
        let preview = try Self.preview(library)
        #expect(preview.statementLines.map(\.statementClass)
            == [.transfer, .transfer, .spending, .spending, .transfer])
        #expect(preview.statementLines.map(\.otherAccount) == ["wallet", "wallet", nil, nil, "wallet"])
        #expect(preview.statementLines.first?.source == .cash("wallet"))
        // 15 + 50 + 120 - 40 were there, and 20 are left.
        let result = preview.apply(to: library)
        let counted = try #require(result.library.valuations(for: "wallet").last)
        #expect(counted.moneyOut == 125)
        #expect(result.changedMonths == ["2026-11"])
    }

    /// Before the wallet, and without one, it's spending as ever.
    @Test func cashBeforeTheWallet() throws {
        let since = try Self.preview(Self.library(walletSince: "2026-11-02")).statementLines
        #expect(since.map(\.statementClass) == [.spending, .transfer, .spending, .spending, .transfer])
        let without = try Self.preview(Self.library(walletSince: nil)).statementLines
        #expect(without.first?.statementClass == .spending)
        #expect(!without.contains { $0.otherAccount == "wallet" })
    }

    /// Answered by hand too, the line is all the wallet needs: it gets no
    /// value that nobody counted.
    @Test func cashAnsweredAsMoved() throws {
        let library = Self.library(walletSince: "2026-10-31")
        var session = try ImportSession(data: Data(Self.csv.utf8))
        session.proposeMapping(layout: .statement)
        session.profile.constants.account = "conto"
        let row = try #require(Self.preview(library).statementLines.first { $0.amount == -18 }?.row)
        session.setStatementAsset(.moved("wallet"), forRow: row)
        let result = session.preview(against: library, today: "2026-12-02").apply(to: library).library
        #expect(result.valuations(for: "wallet").map(\.balance) == [15, 20])
        // 18 more than from the machine alone.
        #expect(result.valuations(for: "wallet").last?.moneyOut == 143)
    }

    @Test func aWalletHasNoStatements() throws {
        let library = Self.library(walletSince: "2026-10-31")
        #expect(StatementBatch.statementAccounts(in: library).map(\.id) == ["conto", "deposito"])
        var session = try ImportSession(data: Data(Self.csv.utf8))
        session.proposeMapping(layout: .statement)
        session.profile.constants.account = "wallet"
        let preview = session.preview(against: library, today: "2026-12-02")
        #expect(preview.issues.contains { $0.kind == .noMoneyInOut("wallet") })
    }
}
