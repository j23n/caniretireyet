import Foundation

/// Made-up files from a bank and a broker for the US example library
/// (`PreviewLibrary.us`), for the screen tests and the tests that tap through
/// the app, which compile this file too.
enum PreviewFiles {
    /// What a person could pick at once: December of the current account,
    /// two weeks of the broker, savings under a name that says nothing, and
    /// a file without a table.
    static let all = [checking, brokerage, savings, notes]

    /// Those that ``PreviewLibrary/us`` knows the accounts of.
    static let known = [checking, savings]

    static let checking = file("checking-activity.csv", """
    Posting Date,Description,Amount,Balance
    12/01/2026,MAPLE COURT APTS RENT,"-2,300.00","11,552.15"
    12/03/2026,TRADER JOE'S,-64.18,"11,487.97"
    12/04/2026,TRANSFER TO SAVINGS,-400.00,"11,087.97"
    12/07/2026,COMCAST XFINITY,-80.00,"11,007.97"
    12/09/2026,NORTHWIND BOOKS,-38.50,"10,969.47"
    12/11/2026,LUNA PET CLINIC,-145.00,"10,824.47"
    12/15/2026,ACME CORP PAYROLL,"3,050.00","13,874.47"
    12/18/2026,SAFEWAY,-91.07,"13,783.40"
    12/23/2026,NORTHWIND BOOKS,-52.25,"13,731.15"
    12/31/2026,ACME CORP PAYROLL,"3,050.00","16,781.15"
    """)

    static let brokerage = file("brokerage-trades.csv", """
    Date,Type,Symbol,Quantity,Price,Fees,Amount
    2026-12-14,Deposit,,,,,1000.00
    2026-12-15,Buy,VTI,2,374.10,0,-748.20
    2026-12-28,Dividend,VTI,,,,118.40
    """)

    static let savings = file("export-2.csv", """
    Date,Details,Amount,Balance
    12/05/2026,FROM CHECKING,400.00,31276.35
    12/31/2026,INTEREST PAID,101.88,31378.23
    """)

    static let notes = file("notes.csv", "Call the bank about the new card")

    struct File {
        var name: String
        var text: String
    }

    private static func file(_ name: String, _ text: String) -> File { File(name: name, text: text) }

    /// Writes `files` to a folder of their own, as if they'd been downloaded.
    static func write(_ files: [File] = all) throws -> [URL] {
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent("made-up-files-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try files.map { file in
            let url = folder.appendingPathComponent(file.name)
            try Data(file.text.utf8).write(to: url)
            return url
        }
    }
}
