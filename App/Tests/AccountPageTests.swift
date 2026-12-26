import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// An account's page (UI.md, "Account detail"): its words, its chart and
/// the values it lists, and the changes and closed accounts of the accounts
/// list, from the made-up libraries.
@MainActor
struct AccountPageTests {
    private let english = Locale(identifier: "en_US")
    private let today: CalendarDate = "2026-11-30"

    private func detail(_ account: AccountID, in library: Library = PreviewLibrary.us,
                        on today: CalendarDate = "2026-11-30") throws -> AccountDetailData {
        AccountDetailData(account: try #require(library.accounts[account]), library: library,
                          valuator: Valuator(library: library), today: today, stalenessThreshold: 45)
    }

    private func words(_ today: CalendarDate = "2026-11-30") -> AccountPageWords {
        AccountPageWords(today: today, locale: english)
    }

    private func chart(_ account: AccountID, in library: Library = PreviewLibrary.us,
                       on today: CalendarDate = "2026-11-30", range: HistoryRange = .oneYear) throws -> AccountChartData {
        AccountChartData(try detail(account, in: library, on: today), valuator: Valuator(library: library), range: range)
    }

    // MARK: How far its value goes

    @Test func theStatusSaysHowFarTheValueGoes() throws {
        #expect(words().status(try detail("checking")) == "Complete through November")
        #expect(words().status(try detail("savings")) == "Balance from today")
        let pension = try detail("401k")
        #expect(pension.stale != nil)
        #expect(words().status(pension) == "Last value in September")
        #expect(words("2026-12-05").status(try detail("brokerage", on: "2026-12-05")) == "Prices from Nov 30")
        #expect(words().changed(try detail("savings")) == "in November")
    }

    // MARK: Debts

    @Test func aDebtSaysWhatsLeftToPayAndWhen() throws {
        let library = PreviewLibrary.library
        let mortgage = try detail("mutuo-casa", in: library, on: PreviewLibrary.latestCheckIn)
        #expect(mortgage.shownAmount == 141_050)
        #expect(AccountPageWords.amountTitle(mortgage.account) == "Left to pay")
        #expect(mortgage.growth?.putIn == 5_850)
        #expect(mortgage.sameEachMonth == 650)
        #expect(mortgage.paidOff?.year == 2044)
        let latest = try #require(mortgage.valuations.first)
        #expect(words("2026-09-30").detail(latest, of: mortgage)?.text == "€650 paid off")
        #expect(words("2026-09-30").day(latest) == "September")
        // Drawn as what's owed, above zero, with nothing under it.
        let chart = try chart("mutuo-casa", in: library, on: PreviewLibrary.latestCheckIn)
        #expect(chart.points.last?.value == 141_050)
        #expect(chart.comparison == nil)
    }

    // MARK: What was put in

    @Test func savingsSayWhatWasMovedInAndTheInterest() throws {
        let savings = try detail("savings")
        #expect(savings.sameEachMonth == 400)
        let growth = try #require(savings.growth)
        #expect(words().period(growth, eachMonth: 400, currency: .usd).text == "this year, $400 a month")
        let latest = try #require(savings.valuations.first)
        #expect(words().detail(latest, of: savings)?.text == "$400 moved in, $100 interest")
        #expect(savings.latestValues().count == 3)
        let first = try #require(savings.valuations.last?.id)
        #expect(savings.latestValues { $0 == first }.map(\.id).last == first)
    }

    @Test func aCurrentAccountListsItsMonthsInPlaceOfItsValues() throws {
        let checking = try detail("checking")
        #expect(checking.showsInAndOut && !checking.listsValues)
        #expect(checking.moneyMonths.count == 12)
        #expect(checking.moneyMonths.last?.month == YearMonth(year: 2026, month: 11))
        #expect(checking.moneyMonths.last?.moved == -1_400)
        #expect(!AccountYearTiles.shows(checking))
        // Closed, it has neither to follow.
        var library = PreviewLibrary.us
        library.accounts["checking"]?.closed = "2026-11-30"
        let closed = try detail("checking", in: library)
        #expect(!closed.showsInAndOut && closed.listsValues)
    }

    /// The same every quarter isn't an amount a month.
    @Test func onlyAValueEachMonthSaysAnAmountAMonth() throws {
        let pension = try detail("401k")
        let growth = try #require(pension.growth)
        let quarterly = pension.valuations.filter { $0.valuation.date > growth.from }
        #expect(quarterly.count > 1 && Set(quarterly.map(\.saved)).count == 1)
        #expect(pension.sameEachMonth == nil)
    }

    // MARK: The chart

    @Test func theLineUnderTheValueIsWhatWasPutIn() throws {
        #expect(try chart("brokerage").comparison == .paid)
        #expect(try chart("savings").comparison == .withoutInterest)
        #expect(try chart("401k").comparison == .withoutMarkets)
        #expect(try chart("checking").comparison == nil)
        let savings = try chart("savings")
        #expect(savings.basis.count == savings.points.count)
        #expect(savings.basis.first?.value == savings.points.first?.value)
        #expect(try #require(savings.basis.last).value < (try #require(savings.points.last)).value)
    }

    /// Thirteen months of history: a year shows most of it, three years all.
    @Test func onlySpansThatShowMoreAreOffered() throws {
        #expect(try chart("savings").ranges == [.oneYear, .threeYears])
        #expect(try chart("savings", range: .all).points.count == 14)
        #expect(try chart("savings").points.count == 13)
        // Its first value is less than a year old.
        #expect(try chart("casa", in: PreviewLibrary.library, on: PreviewLibrary.latestCheckIn).ranges == [.oneYear])
    }

    // MARK: What it counts in

    @Test func aboutItSaysWhereItCounts() throws {
        let us = PreviewLibrary.us, example = PreviewLibrary.library
        #expect(words().about(try #require(us.accounts["brokerage"])) == "In your plan, at any age")
        #expect(words().about(try #require(example.accounts["mutuo-casa"])) == "In net worth, not in your plan")
        #expect(words().about(try #require(example.accounts["old-bank"])) == "Open from May 2016 to November 2025")
        #expect(AccountPageWords.afterwards(try #require(example.accounts["old-bank"]),
                                            successor: example.accounts["conto-fineco"])
            == "Its money went to Conto Fineco.")
    }

    // MARK: The accounts list

    @Test func aRowSaysHowTheAccountChanged() throws {
        let us = PreviewLibrary.us
        let list = AccountList(library: us, valuator: Valuator(library: us), today: today, stalenessThreshold: 45,
                               includesSparklines: false)
        let items = Dictionary(uniqueKeysWithValues: list.sections.flatMap(\.items).map { ($0.id, $0) })
        #expect(items["checking"]?.change == Decimal(string: "938.45"))
        #expect(items["savings"]?.change == Decimal(string: "500.24"))
        // It needs a new value, which its row says in place of a change.
        #expect(items["401k"]?.stale != nil)
        #expect(items["401k"]?.change == nil)
    }

    @Test func aClosedRowSaysWhenAndWhereItsMoneyWent() throws {
        let library = PreviewLibrary.library
        let words = AccountsWords(currency: .eur, locale: english)
        let old = try #require(library.accounts["old-bank"])
        #expect(words.closed(old, in: library) == "Closed Nov 15, 2025 · went to Conto Fineco")
        var loan = try #require(library.accounts["mutuo-casa"])
        loan.closed = "2026-03-01"
        #expect(words.closed(loan, in: library) == "Closed Mar 1, 2026 · paid off")
    }
}
