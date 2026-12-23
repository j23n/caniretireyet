import Foundation
import Model
import Testing
import TestSupport
@testable import Tracker

@Suite struct CSVExportTests {
    let library: Library
    let date = CalendarDate("2026-09-30")

    init() throws {
        library = try Fixtures.exampleLibrary()
    }

    /// The rows of `file` as fields, header first (no field of the example
    /// library holds a comma, a quote or a line break).
    private func rows(_ file: CSVExport.File) -> [[String]] {
        file.text.components(separatedBy: "\r\n").dropLast().map { $0.components(separatedBy: ",") }
    }

    private func file(_ name: String) throws -> CSVExport.File {
        try #require(CSVExport.files(of: library, through: date).first { $0.name == name })
    }

    @Test func everyTableIsThere() {
        let files = CSVExport.files(of: library, through: date)
        #expect(files.map(\.name) == [
            "net-worth.csv", "account-values.csv", "accounts.csv", "instruments.csv", "valuations.csv",
            "positions.csv", "trades.csv", "lines.csv", "prices.csv", "fx.csv", "inflation.csv",
        ])
        for file in files {
            #expect(file.text.hasSuffix("\r\n"), "\(file.name)")
            #expect(!file.text.replacingOccurrences(of: "\r\n", with: "").contains("\n"), "\(file.name)")
            let widths = Set(rows(file).map(\.count))
            #expect(widths.count == 1, "\(file.name): rows of \(widths.sorted()) fields")
        }
    }

    @Test func netWorthMatchesTheValuator() throws {
        let table = rows(try file("net-worth.csv"))
        #expect(table[0] == ["date", "currency", "net_worth", "plan_assets", "complete"])
        let last = try #require(table.last)
        let valuator = Valuator(library: library)
        #expect(last[0] == "2026-09-30")
        #expect(last[1] == "EUR")
        #expect(last[2] == valuator.netWorth(on: date).total.rounded(scale: 2).fileString)
        #expect(last[3] == valuator.total(on: date, in: .planAssets).total.rounded(scale: 2).fileString)
        // Month ends from the first value on.
        #expect(table.dropFirst().allSatisfy { CalendarDate($0[0]).map { $0.isEndOfMonth } ?? false })
    }

    @Test func accountValuesAreInBothCurrencies() throws {
        let table = rows(try file("account-values.csv"))
        #expect(table[0] == ["date", "account", "name", "currency", "value", "base_currency",
                             "value_in_base_currency", "complete"])
        let valuator = Valuator(library: library)
        let fineco = try #require(table.first { $0[0] == "2026-09-30" && $0[1] == "conto-fineco" })
        let value = try #require(valuator.value(of: "conto-fineco", on: date)?.value)
        #expect(fineco[4] == value.rounded(scale: 2).fileString)
        #expect(fineco[6] == value.rounded(scale: 2).fileString)  // a euro account in a euro library
        // A closed account has no rows after it closed.
        let closed = try #require(library.accounts.values.first { $0.closed != nil })
        #expect(table.dropFirst().filter { $0[1] == closed.id.rawValue }
            .allSatisfy { CalendarDate($0[0]).map { $0 <= closed.closed! } ?? false })
    }

    @Test func recordsAreExportedAsRecorded() throws {
        let months = library.months.values
        #expect(rows(try file("accounts.csv")).count == library.accounts.count + 1)
        #expect(rows(try file("instruments.csv")).count == library.instruments.count + 1)
        #expect(rows(try file("valuations.csv")).count == months.flatMap(\.valuations).count + 1)
        #expect(rows(try file("positions.csv")).count == months.flatMap { $0.valuations.flatMap(\.positions) }.count + 1)
        #expect(rows(try file("trades.csv")).count == months.flatMap(\.trades).count + 1)
        #expect(rows(try file("prices.csv")).count == months.flatMap(\.prices).count + 1)
        #expect(rows(try file("fx.csv")).count == months.flatMap(\.fx).count + 1)
        #expect(rows(try file("inflation.csv")).count == months.flatMap(\.indices).count + 1)
        let lines = rows(try file("lines.csv"))
        #expect(lines.count == months.flatMap(\.lines).count + 1)
        #expect(lines.filter { $0[10] == "yes" }.count == 1)
        #expect(lines.filter { $0[7] == "groceries" }.count == 3)
        #expect(lines.first { $0[7] == "childcare" }?[8] == "children")

        let trade = try #require(months.flatMap(\.trades).first { $0.id == "q4nkf6gi" })
        let row = try #require(rows(try file("trades.csv")).first { $0[2] == "q4nkf6gi" })
        #expect(row[0] == trade.date.description)
        #expect(row[4] == "vwce")
        #expect(row[5] == trade.quantity?.fileString)
        #expect(row[6] == trade.price?.fileString)

        let accounts = rows(try file("accounts.csv"))
        let pension = try #require(accounts.first { $0[0] == "fondo-pensione" })
        #expect(pension[9] == "67")
        #expect(accounts[0][10] == "withdrawal_tax_rate")
        #expect(pension[10] == "0.15")
        #expect(accounts.first { $0[0] == "directa" }?[10] == "")
        #expect(accounts[0][13] == "on_budget")
        #expect(pension[13] == "no")
        #expect(accounts.first { $0[0] == "conto-fineco" }?[13] == "yes")
        #expect(pension[14] == "bonds=0.4; equity=0.6")
    }

    /// A car's depreciation, which its values between typed ones are
    /// estimated from, so the export's account values follow from its records.
    @Test func aCarsDepreciationIsExported() throws {
        var library = self.library
        library.accounts["car"] = Account(id: "car", name: "Car", kind: .belongings, currency: .eur,
                                          opened: "2025-01-01", depreciation: d("0.15"))
        let accounts = rows(CSVExport.accounts(library))
        let column = try #require(accounts[0].firstIndex(of: "depreciation"))
        #expect(accounts.first { $0[0] == "car" }?[column] == "0.15")
        #expect(accounts.first { $0[0] == "conto-fineco" }?[column] == "")
    }

    @Test func moneyInAndOutAreExported() throws {
        let valuations = rows(try file("valuations.csv"))
        let moneyIn = try #require(valuations[0].firstIndex(of: "money_in"))
        let moneyOut = try #require(valuations[0].firstIndex(of: "money_out"))
        let fineco = try #require(valuations.first { $0[0] == "2026-09-30" && $0[1] == "conto-fineco" })
        #expect(fineco[moneyIn] == "3400")
        #expect(fineco[moneyOut] == "2554.65")
        let interest = try #require(valuations[0].firstIndex(of: "interest"))
        let deposit = try #require(valuations.first { $0[0] == "2026-09-30" && $0[1] == "conto-deposito" })
        #expect(deposit[moneyIn] == "0")
        #expect(deposit[interest] == "35.05")
        #expect(fineco[interest].isEmpty)
        let earlier = try #require(valuations.first { $0[0] == "2026-06-30" && $0[1] == "conto-deposito" })
        #expect(earlier[moneyIn].isEmpty)

        let accounts = rows(try file("accounts.csv"))
        #expect(!accounts[0].contains("money_in_out"))
    }

    @Test func aOneOffIsExportedAfterMoneyOut() throws {
        var library = self.library
        let index = try #require(library.months["2026-09"]?.valuations.firstIndex { $0.account == "conto-fineco" })
        library.months["2026-09"]?.valuations[index].oneOff = 250
        let valuations = rows(CSVExport.valuations(Array(library.months.values)))
        let oneOff = try #require(valuations[0].firstIndex(of: "one_off"))
        #expect(valuations[0][oneOff - 1] == "money_out")
        let fineco = try #require(valuations.first { $0[0] == "2026-09-30" && $0[1] == "conto-fineco" })
        #expect(fineco[oneOff] == "250")
        let deposit = try #require(valuations.first { $0[0] == "2026-09-30" && $0[1] == "conto-deposito" })
        #expect(deposit[oneOff].isEmpty)
    }

    @Test func taxIsExportedAfterTheOneOff() throws {
        var library = self.library
        let index = try #require(library.months["2026-09"]?.valuations.firstIndex { $0.account == "conto-fineco" })
        library.months["2026-09"]?.valuations[index].tax = 1200
        let valuations = rows(CSVExport.valuations(Array(library.months.values)))
        let tax = try #require(valuations[0].firstIndex(of: "tax"))
        #expect(valuations[0][tax - 1] == "one_off")
        let fineco = try #require(valuations.first { $0[0] == "2026-09-30" && $0[1] == "conto-fineco" })
        #expect(fineco[tax] == "1200")
    }

    @Test func fieldsAreQuotedWhenNeeded() {
        #expect(CSVExport.field("plain") == "plain")
        #expect(CSVExport.field("a, b") == "\"a, b\"")
        #expect(CSVExport.field("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(CSVExport.field("two\nlines") == "\"two\nlines\"")
        let table = CSVExport.table("t.csv", ["name"], [["Rossi, Mario"]])
        #expect(table.text == "name\r\n\"Rossi, Mario\"\r\n")
    }
}
