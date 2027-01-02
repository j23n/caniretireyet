import Foundation
import Model
import Testing
import Tracker

/// What the files page says about each account.
@Suite struct FilesOverviewTests {
    private let today: CalendarDate = "2027-01-14"

    private func account(_ id: AccountID, _ kind: AccountKind, _ valuation: ValuationMode? = nil) -> Account {
        var account = Account(id: id, name: id.rawValue, kind: kind, currency: .usd, opened: "2026-01-01")
        account.valuation = valuation
        return account
    }

    private func line(_ account: AccountID, _ date: CalendarDate, _ amount: Decimal, _ text: String,
                      to other: AccountID? = nil) -> BankLine {
        BankLine(account: account, date: date, id: .init(rawValue: "\(text)-\(date)"), amount: amount, text: text,
                 statementClass: other == nil ? .spending : .transfer, otherAccount: other, source: .import)
    }

    private func file(_ id: ImportID, _ batch: String, _ account: AccountID, _ days: ClosedRange<CalendarDate>,
                      lines: [BankLine] = [], opening: Decimal? = nil, closing: Decimal? = nil) -> ImportRecord {
        var values: [Valuation] = []
        if let opening {
            values.append(Valuation(account: account, date: days.lowerBound.adding(days: -1), balance: opening, source: .import))
        }
        if let closing { values.append(Valuation(account: account, date: days.upperBound, balance: closing, source: .import)) }
        return ImportRecord(id: id, batch: ImportMark(on: today, id: batch, device: nil), file: "\(id).csv",
                            covers: [CoveredDays(account: account, first: days.lowerBound, last: days.upperBound)],
                            lines: lines, settled: Set(lines.map(\.id)), values: values)
    }

    private func overview(_ records: Records, latest: String? = nil) -> FilesOverview {
        let reading = records.reading()
        return FilesOverview(records, reading: reading, valuator: Valuator(library: reading.library),
                             latest: latest.map { ImportMark(on: today, id: $0, device: nil) }, today: today)
    }

    private func records(_ accounts: Account...) -> Records {
        var records = Records(settings: LibrarySettings(baseCurrency: .usd))
        for account in accounts { records.accounts[account.id] = account }
        return records
    }

    @Test func tradesAfterAValueAskWhatItIsWorthNow() throws {
        var records = records(account("broker", .brokerage, .balance))
        records.type(50_000, of: "broker", on: "2026-11-30")
        var trades = file("a", "1", "broker", "2026-12-14"..."2026-12-28")
        trades.trades = [Trade(account: "broker", date: "2026-12-14", id: "d", type: .deposit, amount: 1000)]
        records.add([trades])
        #expect(overview(records).rows.first?.status == .needsBalance("2026-12-28"))
        #expect(overview(records).rows.first?.value == 50_000)
        records.type(51_200, of: "broker", on: "2026-12-28")
        #expect(overview(records).rows.first?.status == .upTo("2026-12-28"))
        #expect(overview(records).rows.first?.value == 51_200)
    }

    @Test func eachAccountSaysTheOneThingThatMatters() throws {
        var records = records(account("checking", .cash), account("savings", .savings), account("joint", .cash),
                              account("pension", .pensionFund, .balance), account("bike", .belongings))
        records.add([
            file("a", "1", "checking", "2026-10-01"..."2026-11-30", lines: [line("checking", "2026-11-02", -50, "Grocer")],
                 opening: 1050, closing: 1000),
            file("b", "2", "checking", "2026-12-10"..."2027-01-13",
                 lines: [line("checking", "2027-01-08", -100, "Saving", to: "savings")], opening: 900, closing: 800),
            file("c", "1", "savings", "2026-10-01"..."2026-12-31", opening: 500, closing: 500),
            file("d", "2", "joint", "2026-12-01"..."2026-12-31", lines: [line("joint", "2026-12-02", -5, "Cafe")]),
        ])
        records.type(162_290, of: "pension", on: "2026-09-30")
        let page = overview(records, latest: "2")

        #expect(page.rows.map(\.id) == ["checking", "joint", "savings", "pension", "bike"])
        guard case .missing(let gap) = page.rows[0].status else {
            Issue.record("Expected missing days")
            return
        }
        #expect(gap.difference == -100)
        #expect(gap.from == "2026-11-30" && gap.through == "2026-12-09")
        #expect(page.rows[1].status == .needsBalance("2026-12-31"))
        #expect(page.rows[1].value == nil)
        #expect(page.rows[2].status == .onItsWay(amount: 100, from: "checking"))
        #expect(page.rows[2].value == 600)
        #expect(page.rows[3].status == .updated("2026-09-30"))
        #expect(page.rows[3].lane.dots.count == 1)
        #expect(page.rows[4].status == .empty)
        #expect(page.rows[0].lane.parts.map(\.kind) == [.covered, .covered, .added, .missing])
        #expect(!page.isFirst)
        #expect(page.lastAdded == today)

        records.answer(gap, .spent)
        #expect(overview(records).rows[0].status == .upTo("2027-01-13"))
    }

    @Test func theFirstFilesAndAFileWithoutAnAccount() {
        var records = records(account("checking", .cash))
        #expect(overview(records).lastAdded == nil)
        records.add([
            file("a", "1", "checking", "2026-12-01"..."2026-12-31", opening: 20, closing: 20),
            ImportRecord(id: "b", batch: ImportMark(on: today, id: "1", device: nil), file: "b.csv",
                         unfiled: UnfiledContents(first: "2026-12-01", last: "2026-12-31", count: 3)),
        ])
        let page = overview(records, latest: "1")
        #expect(page.isFirst)
        #expect(page.unfiled.map(\.id) == ["b"])
        #expect(page.rows.map(\.status) == [.upTo("2026-12-31")])
    }
}
