import Foundation
import Importer
import Model
import Testing
@testable import CanIRetireYet

/// The Files step of the import (UI.md, "Import"): each file's account,
/// what it covers, its bank and what was checked in it, the account sheet,
/// the notes between the files, and what *How It's Read* says, on made-up
/// September statements of the example library's accounts.
struct ImportFilesTests {
    private let locale = Locale(identifier: "en_US")
    private let today: CalendarDate = "2026-10-14"

    /// The current account's September as its bank exports it, read with
    /// the example library's saved profile "Fineco, movimenti".
    private static let fineco = """
        Conto corrente;;;;
        Movimenti di settembre;;;;
        ;;;;
        Data operazione;Data valuta;Entrate;Uscite;Descrizione
        02/09/2026;02/09/2026;;1.200,00;Affitto settembre
        10/09/2026;10/09/2026;3.400,00;;Stipendio settembre
        25/09/2026;25/09/2026;;500,00;Giroconto conto deposito
        """

    /// The savings account's September, whose balance follows on from its
    /// August value, with the current account's transfer coming in.
    private static let deposito = """
        Data;Importo;Descrizione;Saldo
        26/09/2026;500,00;Bonifico in entrata;17.330,50
        """

    /// A statement nothing recognizes.
    private static let export = """
        Data;Importo;Descrizione
        02/09/2026;-1.200,00;Affitto settembre
        10/09/2026;3.400,00;Stipendio settembre
        14/09/2026;-62,10;Spesa 1234 supermercato
        21/09/2026;-48,30;Spesa 5678 mercato
        25/09/2026;-500,00;Giroconto conto deposito
        """

    private func threeStatements() -> ImportFlow {
        var flow = ImportFlow(library: PreviewLibrary.library)
        flow.open(files: [(name: "fineco-2026.csv", data: Data(Self.fineco.utf8)),
                          (name: "deposito-2026.csv", data: Data(Self.deposito.utf8)),
                          (name: "export (3).csv", data: Data(Self.export.utf8))])
        return flow
    }

    @Test func eachStatementSaysItsBankWhatItCoversAndItsAccount() throws {
        let flow = threeStatements()
        let rows = flow.fileRows(today: today, locale: locale)
        #expect(rows.map(\.name) == ["export (3).csv", "deposito-2026.csv", "fineco-2026.csv"])
        #expect(rows.map(\.bank) == [nil, "Banca Esempio", "Fineco"])
        #expect(rows.map(\.linesText) == ["5 lines", "1 line", "3 lines"])
        #expect(rows.map(\.check) == [.noColumn, .addsUp, .noColumn])
        #expect(rows.map(\.account) == [nil, "conto-deposito", "conto-fineco"])
        #expect(rows.map(\.covers) == ["Sep 1 – 30", "Sep 1 – 30", "Sep 1 – 30"])
        #expect(flow.batchFiles.map(\.accountSource) == [.balance("2026-08-31"), .profile, nil])

        // A file without an account comes first, and says what it covers.
        let export = rows[0]
        #expect(export.needsAccount)
        #expect(export.detail == "Bank not known · 5 lines")
        #expect(export.offersDays)
    }

    /// The account sheet: the file's first lines, and the accounts with
    /// those that have a file.
    @Test func theAccountSheetShowsTheFirstLinesAndTheAccounts() throws {
        var flow = threeStatements()
        let lines = flow.firstLines(ofFile: 2, today: today, locale: locale)
        #expect(lines.map(\.text) == ["Sep 2 · Affitto", "Sep 10 · Stipendio", "Sep 14 · Spesa"])
        #expect(lines.map(\.amount) == [-1200, 3400, Decimal(string: "-62.10")])
        let choices = flow.accountChoices(forFile: 2)
        #expect(choices.filter(\.hasAnotherFile).map(\.id).sorted() == ["conto-deposito", "conto-fineco"])
        #expect(choices.contains { $0.id == "directa" })
        #expect(!choices.contains { $0.isChosen })
        flow.setBatchAccount("conto-deposito", forFile: 2)
        #expect(flow.accountChoices(forFile: 2).filter(\.isChosen).map(\.id) == ["conto-deposito"])
    }

    @Test func aFilesAccountNamesItsBank() throws {
        var flow = threeStatements()
        flow.setBatchAccount("conto-deposito", forFile: 2)
        let row = try #require(flow.fileRow(2, today: today, locale: locale))
        #expect(row.account == "conto-deposito")
        // Its account's institution names the bank.
        #expect(row.bank == "Banca Esempio")
    }

    @Test func aBanksNameIsItsProfilesUpToTheComma() throws {
        var library = PreviewLibrary.library
        library.importProfiles["fineco-movimenti"]?.name = "Fineco"
        var flow = ImportFlow(library: library)
        flow.open(files: [(name: "fineco-2026.csv", data: Data(Self.fineco.utf8))])
        #expect(flow.fileRows(today: today, locale: locale).first?.bank == "Fineco")
        library.accounts["conto-deposito"]?.institution = nil
        flow = ImportFlow(library: library)
        flow.open(files: [(name: "deposito-2026.csv", data: Data(Self.deposito.utf8))])
        #expect(flow.fileRows(today: today, locale: locale).first?.bank == nil)
    }

    @Test func daysOfTheFilesOwnShowInWhatItCovers() throws {
        var flow = threeStatements()
        flow.showBatchFile(2)
        #expect(flow.shownFilePeriod(today: today)?.from == "2026-09-01")
        #expect(flow.shownFilePeriod(today: today)?.through == "2026-09-30")
        #expect(flow.shownFileLastDay(today: today) == "2026-09-25")
        flow.setStatementFrom("2026-09-02")
        #expect(flow.fileRow(2, today: today, locale: locale)?.covers == "Sep 2 – 30")
    }

    @Test func noGapsIsSaidOnceEveryFileHasItsAccount() {
        var flow = threeStatements()
        #expect(flow.betweenFilesNotes(locale: locale).isEmpty)
        #expect(flow.continueHint == "One file still needs its account.")
        flow.remove(file: 2)
        #expect(flow.betweenFilesNotes(locale: locale).map(\.kind) == [.noGaps])
        #expect(flow.batchPairedTransfers == 1)
    }

    @Test func oneFileHasNothingBetweenFiles() {
        var flow = ImportFlow(library: PreviewLibrary.library)
        flow.open(Data(Self.export.utf8), fileName: "export (3).csv")
        #expect(flow.isBatch)
        #expect(flow.fileRows(today: today, locale: locale).count == 1)
        #expect(flow.betweenFilesNotes(locale: locale).isEmpty)
    }

    @Test func filesAddedJoinTheOnesListed() {
        var flow = ImportFlow(library: PreviewLibrary.library)
        flow.open(files: [(name: "fineco-2026.csv", data: Data(Self.fineco.utf8))])
        flow.add(files: [(name: "export (3).csv", data: Data(Self.export.utf8))])
        #expect(flow.fileRows(today: today, locale: locale).map(\.name) == ["export (3).csv", "fineco-2026.csv"])
        flow.remove(file: 1)
        #expect(flow.fileRows(today: today, locale: locale).map(\.name) == ["fineco-2026.csv"])
    }

    @Test func howItsReadShowsTheFilesRowsAndBank() {
        var flow = threeStatements()
        flow.showBatchFile(2)
        #expect(flow.readingStatus(today: today).isProblem == false)
        #expect(flow.sampleRows(limit: 2).map(\.cells) == [["02/09/2026", "-1.200,00", "Affitto settembre"],
                                                           ["10/09/2026", "3.400,00", "Stipendio settembre"]])

        #expect(flow.shownFileBank == nil)
        flow.showBatchFile(0)
        #expect(flow.shownFileBank == "Fineco")
        #expect(flow.readingStatus(today: today).isProblem == false)
    }

    @Test func howItsReadSaysWhatItRecognized() {
        var flow = threeStatements()
        flow.showBatchFile(2)
        #expect(flow.recognizedTitle == "3 columns recognized")
        #expect(flow.recognizedSummary
            == "Date, amount (+ in, − out), description. Dates read as 31/12/2025, numbers as 1.234,56.")
        #expect(!flow.readingNeedsChanges(today: today))
        for row in flow.columnRows {
            flow.setUse(.ignore, forColumn: row.column)
        }
        #expect(flow.readingNeedsChanges(today: today))
    }

    @Test func aDateGuessToConfirmOpensHowItsRead() {
        var flow = ImportFlow(library: PreviewLibrary.library)
        let csv = "Data;Importo;Descrizione\n01/02/2026;-10,00;Spesa\n01/03/2026;-20,00;Spesa\n"
        flow.open(bankFiles: [(name: "export.csv", data: Data(csv.utf8))])
        #expect(flow.dateAmbiguity != nil)
        #expect(flow.readingNeedsChanges(today: today))
        flow.useDatePattern("dd/MM/yyyy")
        #expect(flow.dateAmbiguity == nil)
        #expect(!flow.readingNeedsChanges(today: today))
    }

    @Test func howItsReadShowsEachFormatByAnExample() {
        var flow = threeStatements()
        flow.showBatchFile(2)
        #expect(ImportChoices.dateExample(of: "dd.MM.yyyy") == "31.12.2025")
        #expect(ImportChoices.dateExample(of: "dd/MM/yyyy") == "31/12/2025")
        #expect(ImportChoices.numberExample(ImportNumberFormat(decimal: ",", thousands: ".")) == "1.234,56")

        #expect(flow.datePatternInUse == "dd/MM/yyyy")
        #expect(!flow.datePatternChoices.contains("dd/MM/yyyy"))
        #expect(flow.delimiterInUse == ";")
        #expect(!flow.delimiterChoices.contains(";"))
        #expect(flow.numberStyle == nil)
        #expect(!flow.numberStyleChoices.contains(flow.detectedNumberStyle))

        #expect(flow.dateDetectedTitle == "31/12/2025")
        #expect(flow.numberDetectedTitle == "1.234,56")

        let style = ImportNumberFormat(decimal: ",", thousands: "")
        flow.useNumberStyle(style)
        #expect(flow.numberStyle == style)
        #expect(flow.numberStyleChoices.contains(style))
        flow.useNumberStyle(nil)
        #expect(flow.numberStyle == nil)
    }
}
