import Foundation
import Model

/// Made-up files for the Import screen's previews.
enum ImportPreviewData {
    /// Which made-up file a preview reads.
    enum File {
        /// ``sheet``: a net-worth spreadsheet.
        case sheet
        /// ``trades``: a broker's transactions.
        case trades
        /// ``statement``: a bank statement.
        case statement
    }

    /// A wide sheet in the Italian style that no saved profile fits: two
    /// accounts of the preview library, a quantity column with no account
    /// yet, a new deposit, a loan written as positive amounts, a cell that
    /// can't be read, and a note column.
    static let sheet = """
        Data;Conto Fineco;Directa;BTC (qtà);Nuovo deposito;Prestito auto;Note
        31/10/2026;5.310,20;41.200,00;0,4215;2.000,00;8.000,00;
        30/11/2026;5.120,00;41.950,50;0,4215;2.050,00;7.600,00;bonus
        31/12/2026;n/d;42.300,00;0,43;2.100,00;7.200,00;
        """

    static let fileName = "net-worth-2026.csv"

    /// A broker's movements in the Italian style, for the trades layout: a
    /// deposit, buys, a dividend and its tax, a sale with a negative
    /// quantity, stamp duty, and a word the importer doesn't know.
    static let trades = """
        Data operazione;Tipo operazione;Ticker;Titolo;Quantità;Prezzo;Importo;Commissioni
        02/10/2026;Bonifico in entrata;;;;;3.000,00;
        05/10/2026;Acquisto;VWCE;Vanguard FTSE All-World;10;136,20;-1.367,00;5,00
        20/10/2026;Dividendo;VHYL;Vanguard FTSE All-World High Div;;;18,40;
        20/10/2026;Ritenuta su dividendo;VHYL;Vanguard FTSE All-World High Div;;;-4,78;
        12/11/2026;Vendita;VWCE;Vanguard FTSE All-World;-2;139,10;273,20;5,00
        31/12/2026;Imposta di bollo;;;;;-8,10;
        31/12/2026;Giroconto;;;;;250,00;
        """

    static let tradesFileName = "movimenti-2026.csv"

    /// A bank's movements in the Italian style, for the statement layout:
    /// pay, rent, a transfer to the broker, a card bill, a move to savings,
    /// interest and shopping, the newest first, with money in and out in
    /// columns of their own.
    static let statement = """
        Data operazione;Data valuta;Entrate;Uscite;Descrizione
        28/10/2026;28/10/2026;;180,40;Pagamento POS SUPERMERCATO ROSSI
        20/10/2026;20/10/2026;;500,00;Giroconto verso conto deposito
        16/10/2026;16/10/2026;;320,50;Addebito carta di credito
        15/10/2026;15/10/2026;;250,00;Bonifico a favore di Directa SIM
        10/10/2026;10/10/2026;3.400,00;;Accredito stipendio ACME SRL
        05/10/2026;05/10/2026;;35,00;Rimborso spese condominio
        01/10/2026;01/10/2026;;1.200,00;Affitto ottobre
        """

    static let statementFileName = "conto-movimenti-ottobre.csv"

    /// A month of the preview library's current account, as its bank writes
    /// it, for ``FilesScreen``: the saved profile reads it. A few shops are
    /// new.
    static let october = """
        FinecoBank;;;;
        Movimenti del conto;;;;
        Dal 01/10/2026 al 31/10/2026;;;;
        Data operazione;Data valuta;Entrate;Uscite;Descrizione
        01/10/2026;01/10/2026;;98,20;Enel Energia bolletta settembre
        02/10/2026;02/10/2026;;650,00;Rata mutuo casa ottobre
        03/10/2026;03/10/2026;;91,30;Esselunga Milano
        04/10/2026;04/10/2026;;500,00;Giroconto a Conto deposito
        06/10/2026;06/10/2026;;34,00;Luca 06/10
        08/10/2026;08/10/2026;;80,00;Studio Ferri
        10/10/2026;10/10/2026;;1.250,00;Asilo nido ottobre
        11/10/2026;11/10/2026;;52,40;Ristorante Da Gino
        14/10/2026;14/10/2026;;27,90;Bottega Linden
        17/10/2026;17/10/2026;;88,75;Esselunga Milano
        20/10/2026;20/10/2026;;18,50;Farmacia Comunale
        24/10/2026;24/10/2026;;64,00;Amazon EU
        27/10/2026;27/10/2026;3.400,00;;Stipendio ACME Srl ottobre
        29/10/2026;29/10/2026;;12,00;Luca 29/10
        """

    static let octoberFileName = "movimenti-ottobre.csv"

    /// An import of ``sheet`` (or ``trades``, into the preview library's
    /// first account that records trades, or ``statement``, into its first
    /// cash account) against `library`, on `step` (Done needs the import
    /// run; see `ImportPreviewHost`).
    @MainActor
    static func controller(library: Library, step: ImportStep, file: File = .sheet) -> ImportController {
        let controller = ImportController(library: library)
        switch file {
        case .sheet:
            controller.open(Data(sheet.utf8), fileName: fileName)
        case .trades:
            controller.open(Data(trades.utf8), fileName: tradesFileName)
            let account = library.sortedAccounts.first { $0.recordsTrades } ?? library.sortedAccounts.first
            controller.flow.setConstants { $0.account = account?.id }
        case .statement:
            controller.open(Data(statement.utf8), fileName: statementFileName)
            let account = library.sortedAccounts.first { $0.kind == .cash && !$0.recordsTrades }
            controller.flow.setConstants { $0.account = account?.id }
        }
        controller.flow.show(step)
        return controller
    }
}
