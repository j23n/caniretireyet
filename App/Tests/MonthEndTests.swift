import Foundation
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// The end of a month (UI.md, "The end of a month"): what's left to do, and
/// what changed.
struct MonthEndTests {
    private let end: CalendarDate = "2026-11-30"
    private let german = Locale(identifier: "de_DE")

    private func account(_ id: AccountID, _ kind: AccountKind, typed: Bool = false, closed: CalendarDate? = nil)
        -> Account {
        Account(id: id, name: id.rawValue.capitalized, kind: kind, currency: .eur, opened: "2020-01-01",
                closed: closed, values: typed ? .typed : nil)
    }

    private func library(_ accounts: [Account], _ values: [(AccountID, CalendarDate, Decimal)]) -> Library {
        var library = Library(accounts: accounts)
        for (account, date, balance) in values {
            library.upsert(Valuation(account: account, date: date, balance: balance, source: .manual))
        }
        return library
    }

    private func line(_ id: String, _ date: CalendarDate, _ amount: Decimal, _ category: CategoryID? = nil) -> BankLine {
        BankLine(account: "conto", date: date, id: BankLineID(rawValue: id), amount: amount,
                 statementClass: amount < 0 ? .spending : .income, category: category)
    }

    private func monthEnd(_ library: Library, prices: CheckInPriceStatus? = nil, updated: [AccountID] = [])
        -> MonthEnd {
        let valuator = Valuator(library: library)
        let groups = valuator.checkInGroups(on: end, in: library)
        let months = valuator.budgetMonths(["2026-10", "2026-11"], in: library)
        return MonthEnd(groups, library: library,
                        unsorted: MonthEnd.unsorted(in: months, after: groups.from, through: end), prices: prices,
                        updated: updated, locale: german)
    }

    /// The detail and the button of the row for `account`.
    private func row(_ account: AccountID, _ library: Library) -> (detail: String, action: MonthEnd.Action?)? {
        monthEnd(library).rows.first { $0.id == .account(account) }.map { ($0.detail.text, $0.action) }
    }

    // MARK: What's left

    @Test func anEverydayAccount() {
        var library = library([account("conto", .cash)], [("conto", "2026-10-31", 1_000)])
        #expect(row("conto", library)?.action == .bringFiles)
        #expect(row("conto", library)?.detail == "1.000\u{a0}€ on 31. Okt.")
        library.save([line("a", "2026-11-03", -50), line("b", "2026-11-05", -30, "groceries"),
                      line("c", "2026-10-31", -5)])
        #expect(row("conto", library)?.action == .look)
        #expect(row("conto", library)?.detail == "2 transactions, and no balance to check them against")
        library.setBankBalance(920, of: "conto", on: end)
        #expect(row("conto", library)?.action == .sort("2026-11"))
        #expect(row("conto", library)?.detail == "2 transactions, 1 to sort")
        // Sorted by the app counts too: it needs no look.
        library.save([line("a", "2026-11-03", -50, "shopping")])
        #expect(row("conto", library)?.action == nil)
        #expect(row("conto", library)?.detail == "2 transactions")
        library.setBankBalance(900, of: "conto", on: end)
        #expect(row("conto", library)?.action == .look)
        #expect(row("conto", library)?.detail == "2 transactions, off by 20\u{a0}€")
    }

    @Test func savingsYouType() throws {
        let savings = account("savings", .savings, typed: true)
        var library = library([savings], [("savings", "2026-10-31", 18_590)])
        #expect(row("savings", library)?.action == .same)
        let same = try #require(CheckInTypedValue.same(savings, on: end, valuator: Valuator(library: library),
                                                       today: "2026-12-02", locale: german))
        #expect(same.date == end && same.balance == 18_590)
        #expect(same.moneyIn == 0 && same.moneyOut == 0 && same.interest == 0)
        library.upsert(same)
        #expect(row("savings", library)?.action == nil)
        #expect(row("savings", library)?.detail == "18.590\u{a0}€")
        let empty = Library(accounts: [savings])
        #expect(CheckInTypedValue.same(savings, on: end, valuator: Valuator(library: empty), locale: german) == nil)
    }

    /// A pension fund moves with the markets, so its value is typed; a home
    /// usually stays what it was.
    @Test func valuesYouType() {
        let library = library([account("pension", .pensionFund, typed: true), account("home", .property, typed: true),
                               account("loan", .loan, typed: true), account("conto", .cash, typed: true)],
                              [("pension", "2026-10-31", 40_790), ("home", "2026-10-31", 300_000),
                               ("loan", "2026-10-31", -5_000), ("conto", "2026-10-31", 1)])
        #expect(row("pension", library)?.action == .type)
        #expect(row("home", library)?.action == .same)
        #expect(row("loan", library)?.action == .type)
        #expect(row("loan", library)?.detail == "5.000\u{a0}€ to pay on 31. Okt.")
        #expect(monthEnd(library).left == 4)
        #expect(MonthEndWords.left(monthEnd(library)) == "4 things left")
    }

    /// Cash is counted on the day it's counted, after the month's end too.
    @Test func aWallet() {
        var library = library([account("wallet", .wallet, typed: true), account("conto", .cash, typed: true)],
                              [("wallet", "2026-10-31", 15), ("conto", "2026-10-31", 1)])
        #expect(row("wallet", library)?.action == .count)
        library.upsert(Valuation(account: "wallet", date: "2026-12-02", balance: 40, source: .manual))
        #expect(row("wallet", library)?.action == nil)
    }

    /// Its last value is its own check-in, so nothing is left to say.
    @Test func anAccountThatClosed() {
        let library = library([account("old", .savings, typed: true, closed: "2026-11-12"),
                               account("conto", .cash, typed: true)],
                              [("conto", "2026-10-31", 1), ("old", "2026-10-31", 500), ("old", "2026-11-12", 0)])
        #expect(monthEnd(library).rows.map(\.id) == [.account("conto")])
    }

    @Test func anAccountWithTrades() {
        let broker = Account(id: "broker", name: "Broker", kind: .brokerage, currency: .eur, opened: "2020-01-01",
                             valuation: .trades)
        var library = library([broker, account("conto", .cash, typed: true)], [("conto", "2026-10-31", 1)])
        library.upsert(Trade(account: "broker", date: "2026-11-03", id: "in", type: .deposit, amount: 120))
        #expect(row("broker", library)?.action == .confirmCash(120))
        #expect(row("broker", library)?.detail == "1 trade, 120\u{a0}€ in cash")
        library.setBrokerCash(120, of: "broker", on: end)
        #expect(row("broker", library)?.action == nil)
        library.setBrokerCash(100, of: "broker", on: end)
        #expect(row("broker", library)?.action == .look)
        #expect(row("broker", library)?.detail == "1 trade, cash off by 20\u{a0}€")
    }

    @Test func thePrices() {
        let library = library([account("home", .property, typed: true)], [("home", end, 1)])
        func prices(_ kind: CheckInPriceStatus.Kind) -> MonthEnd {
            monthEnd(library, prices: CheckInPriceStatus(kind: kind, title: "2 prices couldn't be fetched"))
        }
        #expect(prices(.updated).left == 0)
        #expect(MonthEndWords.left(prices(.updated)) == "All in")
        #expect(prices(.fetching).left == 0 && prices(.fetching).isWorking)
        #expect(MonthEndWords.left(prices(.fetching)) == "Getting the latest prices")
        #expect(MonthEndWords.left(prices(.needsAttention)) == "1 thing left")
    }

    @Test func theMonthItCloses() {
        #expect(MonthEnd.month(after: nil, through: "2026-11-30") == "2026-11")
        #expect(MonthEnd.month(after: nil, through: "2026-12-03") == "2026-11")
        #expect(MonthEnd.month(after: "2026-10-31", through: "2026-12-03") == "2026-11")
        #expect(MonthEnd.month(after: "2026-09-30", through: "2026-11-30") == "2026-11")
        #expect(MonthEndWords.title("2026-11", on: "2026-12-03", locale: Locale(identifier: "en_US"))
            == "November is over")
        #expect(MonthEndWords.title("2026-11", on: "2026-11-27", locale: Locale(identifier: "en_US"))
            == "November so far")
        #expect(MonthEndWords.keeping([]) == nil)
        #expect(MonthEndWords.keeping(["Gold"])
            == "Gold keeps the value it had until a file brings a new one.")
    }

    @Test func beforeItsTime() {
        let english = Locale(identifier: "en_US")
        func status(_ today: CalendarDate) -> CheckInStatus {
            CheckInSchedule.status(today: today, lastCheckIn: "2026-10-31")
        }
        #expect(MonthEndStartWords.title(status("2026-11-10"), locale: english) == "October is finished")
        #expect(MonthEndStartWords.message(status("2026-11-10"), locale: english)
            == "The next one is on November 30, 2026. If something changed since, you can check in now.")
        #expect(MonthEndStartWords.title(status("2026-11-30"), locale: english) == "It’s time to finish the month")
    }

    // MARK: What changed

    @Test func howTheDayMoved() {
        func entry(_ month: YearMonth, _ weeks: Int?) -> StopDayHistory.Entry {
            StopDayHistory.Entry(month: month, date: month.lastDay, day: .monday("2044-03-21"), weeks: weeks)
        }
        func move(_ weeks: Int?) -> String? {
            MonthEndWords.move(StopDayHistory(entries: [entry("2026-10", nil), entry("2026-11", weeks)]), on: end,
                               today: "2026-12-01", locale: Locale(identifier: "en_US"))
        }
        #expect(move(-8) == "8 Mondays sooner than in October")
        #expect(move(1) == "1 Monday later than in October")
        #expect(move(0) == "The same day as in October")
        #expect(move(nil) == nil)
        #expect(MonthEndWords.move(StopDayHistory(entries: [entry("2026-11", nil)]), on: end) == nil)
    }

    @Test func whatYouHave() {
        let words = MonthEndWords(locale: german)
        func have(_ change: Decimal?) -> String {
            words.have(341_150, change: change, since: "2026-10", .eur, today: "2026-12-01").text
        }
        #expect(have(3_652) == "You have 341.150\u{a0}€, 3.652\u{a0}€ more than in Oktober.")
        #expect(have(-10) == "You have 341.150\u{a0}€, 10\u{a0}€ less than in Oktober.")
        #expect(have(0) == "You have 341.150\u{a0}€, the same as in Oktober.")
        #expect(have(nil) == "You have 341.150\u{a0}€.")
    }

    @Test func theBlocks() {
        let growth = HaveGrowth(from: "2026-10-31", saved: 1_602, intoPension: 200, loansPaid: 450, markets: -1_600,
                                other: 0)
        let parts = MonthEndPart.parts(of: growth)
        #expect(parts.map(\.kind) == [.saved, .markets, .loans, .pension])
        #expect(parts.map(\.amount) == [1_402, -1_600, 450, 200])
        #expect(parts[1].name == "Markets took")
        let drawn = MonthEndPart.parts(of: HaveGrowth(from: "2026-10-31", saved: -500, intoPension: -300, loansPaid: 0,
                                                      markets: 0, other: 0))
        #expect(drawn.map(\.amount) == [-500] && drawn[0].name == "Drawn from savings")
    }

    @Test func theBudgetsThatStandOut() {
        func use(_ category: CategoryID, _ spent: Decimal, _ budget: Decimal) -> BudgetMonth.GroupUse {
            BudgetMonth.GroupUse(category: category, use: BudgetUse(spent: spent, budget: budget))
        }
        let budgets = MonthEndBudgets([use("groceries", 565, 520), use("travel", 145, 300), use("home", 101, 100),
                                       use("shopping", 210, 200), use("other", 90, 0)])
        #expect(budgets.over?.category == "groceries" && budgets.under?.category == "travel")
        let quiet = MonthEndBudgets([use("home", 101, 100)])
        #expect(quiet.over == nil && quiet.under == nil)
        #expect(MonthEndBudgets.detail(BudgetUse(spent: 565, budget: 520), currency: .eur, locale: german).text
            == "565\u{a0}€ of 520\u{a0}€")
    }

    @Test func aSortedMonth() {
        var library = library([account("conto", .cash), account("wallet", .wallet, typed: true)],
                              [("conto", "2026-10-31", 1_000), ("wallet", "2026-10-31", 200)])
        library.save([line("pay", "2026-11-02", 4_000), line("food", "2026-11-03", -500, "groceries"),
                      BankLine(account: "wallet", date: "2026-11-04", id: "market", amount: -40,
                               statementClass: .spending, category: "groceries", source: .manual)])
        let month = Valuator(library: library).budgetMonth("2026-11", in: library)
        let words = MonthEndWords(locale: german)
        #expect(words.kept(month).text == "You kept 3.460\u{a0}€")
        #expect(words.inAndOut(month, wallets: ["wallet"]).text
            == "4.000\u{a0}€ came in and 540\u{a0}€ went out, 40\u{a0}€ of it in cash.")
        #expect(words.inAndOut(month, wallets: []).text == "4.000\u{a0}€ came in and 540\u{a0}€ went out.")
        #expect(MonthEndWords.sorted("2026-11", today: "2026-12-01", locale: Locale(identifier: "en_US"))
            == "November is sorted")
        #expect(MonthEndWords.sorted("2026-11", today: "2026-11-20", locale: Locale(identifier: "en_US"))
            == "November is sorted so far")
    }
}
