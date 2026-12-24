import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// A calendar month of the accounts on budget (PROGRESS.md, "The budget
/// month"), in a made-up household with a current account, a savings
/// account and a mortgage.
struct BudgetMonthTests {
    private static func line(_ date: CalendarDate, _ id: BankLineID, _ amount: Decimal, _ statementClass: StatementClass,
                             _ category: CategoryID? = nil, to other: AccountID? = nil, of account: AccountID = "conto",
                             removed: Bool? = nil) -> BankLine {
        BankLine(account: account, date: date, id: id, amount: amount, statementClass: statementClass,
                 otherAccount: other, category: category, removed: removed)
    }

    private static func library(_ values: [Valuation], lines: [BankLine] = []) -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "comune", name: "Conto comune", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "risparmio", name: "Risparmio", kind: .savings, currency: .eur, opened: "2020-01-01"),
            Account(id: "tasse", name: "Tasse", kind: .taxPot, currency: .eur, opened: "2020-01-01"),
            Account(id: "mutuo", name: "Mutuo", kind: .mortgage, currency: .eur, opened: "2020-01-01"),
            Account(id: "carta", name: "Carta", kind: .creditCard, currency: .eur, opened: "2020-01-01"),
        ])
        values.forEach { library.upsert($0) }
        lines.forEach { library.upsert($0) }
        return library
    }

    private static func month(_ month: YearMonth, _ library: Library) -> BudgetMonth {
        Valuator(library: library).budgetMonth(month, in: library)
    }

    /// November: 3,000 pay, 100 at a supermarket with 20 back, 40 not
    /// sorted, 780 to the mortgage, 90 to the card, 500 to savings, 200 to
    /// the tax pot, 50 of tax and a gift of 1,000.
    private static let november: [BankLine] = [
        line("2026-10-31", "before", -999, .spending, "travel"),
        line("2026-11-02", "mortgage", -780, .transfer, to: "mutuo"),
        line("2026-11-03", "shop", -100, .spending, "supermarket"),
        line("2026-11-03", "twice", -100, .spending, "supermarket", removed: true),
        line("2026-11-05", "back", 20, .spending, "groceries"),
        line("2026-11-08", "what", -40, .spending),
        line("2026-11-10", "card", -90, .transfer, to: "carta"),
        line("2026-11-11", "save", -500, .transfer, to: "risparmio"),
        line("2026-11-12", "pot", -200, .transfer, to: "tasse"),
        line("2026-11-13", "tax", -50, .tax),
        line("2026-11-20", "gift", 1000, .oneOff),
        line("2026-11-21", "left-out", -5, .ignore),
        line("2026-11-27", "pay", 3000, .income),
        line("2026-12-01", "after", -7, .spending, "bakery"),
    ]

    @Test func linesCountOnTheirOwnDates() throws {
        let library = Self.library([], lines: Self.november)
        let month = Self.month("2026-11", library)
        #expect(month.accounts == ["carta", "comune", "conto"])
        #expect(month.cardsByPayment == ["carta"])
        #expect(month.cameIn == 3000)
        // 780 to the mortgage, 80 of groceries, 40 not sorted and 90 to the card.
        #expect(month.spent == 990)
        // Money set aside for tax is tax, as in the savings rate.
        #expect(month.tax == 250)
        #expect(month.wentOut == 1240)
        #expect(month.kept == 1760)
        #expect(month.oneOffs == 1000)
        #expect(month.moves == [.init(account: "risparmio", amount: 500)])
        #expect(month.unexplained == 0)
        #expect(month.notSorted == 130)
        #expect(month.spending.entries.map(\.category) == ["home", "groceries"])
        #expect(month.spending.amount(of: "home") == 780)
        #expect(month.spending.amount(of: "supermarket") == 100)
        #expect(month.spending.unsortedLines.map(\.line.id) == ["card", "what"])
        #expect(!month.isEmpty)
        #expect(Self.month("2026-09", library).isEmpty)
    }

    /// A check-in on 2 December still closes November, and what its lines
    /// add up to isn't counted twice.
    @Test func aBalanceTheLinesLeadToAddsNothing() {
        var library = Self.library([Valuation(account: "conto", date: "2026-10-31", balance: 1000)], lines: Self.november)
        let expected = Self.month("2026-11", library)
        library.upsert(Valuation(account: "conto", date: "2026-12-02", balance: 1000 + 2255 - 7))
        library.countLines(of: "conto")
        #expect(library.valuations(for: "conto").last?.moneyIn == 3000)
        #expect(Self.month("2026-11", library) == expected)
        #expect(Self.month("2026-12", library).spent == 7)
    }

    /// A balance the lines don't lead to: what left without a line is spent
    /// and not sorted, and what arrived without one came in.
    @Test(arguments: [Decimal(-300), 300])
    func whatTheLinesDontExplainIsShown(_ difference: Decimal) {
        let lines = [Self.line("2026-11-03", "shop", -100, .spending, "supermarket")]
        let library = Self.library([Valuation(account: "conto", date: "2026-10-31", balance: 1000),
                                    Valuation(account: "conto", date: "2026-11-30", balance: 900 + difference)], lines: lines)
        let month = Self.month("2026-11", library)
        #expect(month.unexplained == difference)
        #expect(month.kept == -100 + difference)
        #expect(month.notSorted == max(-difference, 0))
        #expect(month.cameIn == max(difference, 0))
    }

    @Test func typedTotalsWithoutLinesArentSorted() {
        let library = Self.library([
            Valuation(account: "conto", date: "2026-10-31", balance: 1000),
            Valuation(account: "conto", date: "2026-11-30", balance: 1400, moneyIn: 3000, moneyOut: 2100, tax: 100),
        ])
        let month = Self.month("2026-11", library)
        #expect(month.cameIn == 3000)
        #expect(month.spent == 2000)
        #expect(month.notSorted == 2000)
        #expect(month.tax == 100)
        #expect(month.kept == 900)
        // The balance rose by 400 only: the other 500 moved.
        #expect(month.moves == [.init(account: nil, amount: 500)])
        #expect(month.unexplained == 0)
    }

    /// The first statement starts halfway through a month whose totals were
    /// typed: the lines are sorted, and the rest of the totals isn't.
    @Test func typedTotalsBeyondTheLinesArentSorted() {
        let library = Self.library([
            Valuation(account: "conto", date: "2026-10-31", balance: 1000),
            Valuation(account: "conto", date: "2026-11-30", balance: 2000, moneyIn: 3000, moneyOut: 2000),
        ], lines: [Self.line("2026-11-20", "shop", -300, .spending, "supermarket")])
        let month = Self.month("2026-11", library)
        #expect(month.cameIn == 3000)
        #expect(month.spent == 2000)
        #expect(month.notSorted == 1700)
        #expect(month.unexplained == 0)
    }

    @Test func totalsThatCoverTwoMonthsAreSplit() {
        let library = Self.library([
            Valuation(account: "conto", date: "2026-09-30", balance: 0),
            Valuation(account: "conto", date: "2026-12-01", balance: 0, moneyIn: 100, moneyOut: Decimal(string: "100.01")!),
        ])
        let october = Self.month("2026-10", library), november = Self.month("2026-11", library)
        #expect(october.cameIn == 50 && november.cameIn == 50)
        #expect(october.spent + november.spent == Decimal(string: "100.01"))
        #expect(Self.month("2026-12", library).isEmpty)
    }

    /// Check-ins in the middle of a month: days without a 16th belong to
    /// the month most of them are in.
    @Test(arguments: [("2026-11-01", "2026-11-10", "2026-11"), ("2026-11-17", "2026-12-14", "2026-12"),
                      ("2026-11-17", "2026-12-05", "2026-11")] as [(CalendarDate, CalendarDate, YearMonth)])
    func aShortStretchBelongsToOneMonth(_ from: CalendarDate, _ through: CalendarDate, _ expected: YearMonth) {
        let library = Self.library([Valuation(account: "conto", date: from, balance: 0),
                                    Valuation(account: "conto", date: through, balance: 10, moneyIn: 10, moneyOut: 0)])
        for month: YearMonth in ["2026-10", "2026-11", "2026-12"] {
            #expect(Self.month(month, library).cameIn == (month == expected ? 10 : 0), "\(month)")
        }
    }

    @Test func aChangeWithNothingRecordedNamesTheAccount() {
        let library = Self.library([Valuation(account: "conto", date: "2026-10-31", balance: 1000),
                                    Valuation(account: "conto", date: "2026-11-30", balance: 400)])
        let month = Self.month("2026-11", library)
        #expect(month.unrecorded == ["conto"])
        #expect(month.isEmpty)
    }

    /// Moving money between accounts on budget is neither spent nor kept;
    /// from savings, off budget, it comes back out of what was kept.
    @Test func movesBetweenAccountsOnBudgetAreNothing() {
        var library = Self.library([], lines: [
            Self.line("2026-11-03", "to", -200, .transfer, to: "comune"),
            Self.line("2026-11-03", "from", 200, .transfer, to: "conto", of: "comune"),
            Self.line("2026-11-04", "back", 700, .transfer, to: "risparmio"),
            Self.line("2026-11-05", "interest", 9, .interest, of: "risparmio"),
        ])
        let month = Self.month("2026-11", library)
        #expect(month.moves == [.init(account: "risparmio", amount: -700)])
        #expect(month.cameIn == 0 && month.wentOut == 0)

        library.accounts["risparmio"]?.includeIn = IncludeIn(budget: true)
        let withSavings = Self.month("2026-11", library)
        #expect(withSavings.moves.isEmpty)
        #expect(withSavings.cameIn == 9)
    }

    /// An account whose totals were typed says only what moved in and out of
    /// it together: 200 came from the current account's line, and the rest
    /// went off budget.
    @Test(arguments: [Decimal(100), 200, 500])
    func anAccountWithTypedTotalsMovesMoneyOn(off amount: Decimal) {
        let library = Self.library([
            Valuation(account: "comune", date: "2026-10-31", balance: 1000),
            Valuation(account: "comune", date: "2026-11-30", balance: 1200 - amount, moneyIn: 0, moneyOut: 0),
        ], lines: [Self.line("2026-11-11", "on", -200, .transfer, to: "comune")])
        let month = Self.month("2026-11", library)
        #expect(month.moves == [.init(account: nil, amount: amount)])
        #expect(month.kept == 0)
    }

    /// A loan paid out is neither came in nor spent, and what a card sends
    /// back lowers what was spent.
    @Test func moneyFromADebtIsntSpending() {
        var library = Self.library([], lines: [
            Self.line("2026-11-03", "loan", 10_000, .transfer, to: "prestito"),
            Self.line("2026-11-10", "card", -90, .transfer, to: "carta"),
            Self.line("2026-11-12", "back", 15, .transfer, to: "carta"),
        ])
        library.accounts["prestito"] = Account(id: "prestito", name: "Prestito", kind: .loan, currency: .eur,
                                               opened: "2026-11-03")
        let month = Self.month("2026-11", library)
        #expect(month.cameIn == 0)
        #expect(month.spent == 75)
        #expect(month.kept == -75)
        #expect(month.moves == [.init(account: "prestito", amount: -10_000)])
    }

    /// A tax pot switched on budget: money moved into it is nothing, the
    /// bill paid from it is tax, and a refund into it lowers the tax.
    @Test func aTaxPotOnBudgetPaysTax() {
        var library = Self.library([
            Valuation(account: "tasse", date: "2026-10-31", balance: 1000),
            Valuation(account: "tasse", date: "2026-11-30", balance: 430, moneyIn: 30, moneyOut: 800),
        ], lines: [Self.line("2026-11-12", "pot", -200, .transfer, to: "tasse")])
        library.accounts["tasse"]?.includeIn = IncludeIn(budget: true)
        let month = Self.month("2026-11", library)
        #expect(month.tax == 770)
        #expect(month.cameIn == 0 && month.spent == 0)
        #expect(month.moves.isEmpty)
    }

    /// Each line at its own day's rate; without one, the account is named.
    @Test func otherCurrenciesAreConverted() {
        var library = Self.library([], lines: [Self.line("2026-11-03", "shop", -110, .spending, "supermarket")])
        library.accounts["conto"]?.currency = .usd
        #expect(Self.month("2026-11", library).unconverted == ["conto"])
        #expect(Self.month("2026-11", library).spent == 0)
        library.upsert(FXRecord(base: .eur, quote: .usd, date: "2026-11-01", rate: Decimal(string: "1.1")!))
        #expect(Self.month("2026-11", library).spent == 100)
    }

    /// A closed month keeps the accounts it was closed with, whatever is on
    /// budget now.
    @Test func aClosedMonthKeepsItsAccounts() {
        var library = Self.library([], lines: Self.november)
        library.settings.mainPlan = "base"
        let budget = MonthBudget(month: "2026-11", amounts: ["groceries": 520], accounts: ["conto"])
        library.record(Headline(date: "2026-12-02", budget: budget, engine: "1", planHash: "a"), for: "base")
        library.accounts["conto"]?.includeIn = IncludeIn(budget: false)
        #expect(Self.month("2026-11", library).accounts == ["conto"])
        #expect(Self.month("2026-12", library).accounts == ["carta", "comune"])
    }

    @Test func anAccountClosedBeforeTheMonthIsntListed() {
        var library = Self.library([], lines: Self.november)
        library.accounts["comune"]?.closed = "2026-10-15"
        #expect(Self.month("2026-11", library).accounts == ["carta", "conto"])
        #expect(Self.month("2026-10", library).accounts == ["carta", "comune", "conto"])
    }

    @Test func theLatestMonthWithSomethingToShow() {
        #expect(Self.library([]).latestBudgetMonth(today: "2026-12-10") == "2026-12")
        var library = Self.library([
            Valuation(account: "conto", date: "2026-09-30", balance: 100),
            Valuation(account: "conto", date: "2026-10-31", balance: 100),
        ])
        #expect(library.latestClosedMonth == "2026-10")
        // A value from early in November closes nothing.
        library.upsert(Valuation(account: "comune", date: "2026-11-05", balance: 100))
        #expect(library.latestClosedMonth == "2026-10")
        #expect(Self.library([Valuation(account: "conto", date: "2026-10-31", balance: 100)]).latestClosedMonth == nil)
        #expect(library.latestBudgetMonth(today: "2026-12-10") == "2026-10")
        Self.november.forEach { library.upsert($0) }
        // A line is dated 1 December; one after today doesn't count.
        #expect(library.latestBudgetMonth(today: "2026-12-10") == "2026-12")
        #expect(library.latestBudgetMonth(today: "2026-11-28") == "2026-11")
    }

    @Test func whatsSpentAgainstABudget() {
        #expect(BudgetUse(spent: 565, budget: 520).standing == .over(45))
        #expect(BudgetUse(spent: 515, budget: 500).standing == .onBudget)
        #expect(BudgetUse(spent: 40, budget: 58).standing == .left(18))
        #expect(BudgetUse(spent: 0, budget: 0).standing == .onBudget)
        #expect(BudgetUse(spent: 5, budget: 0).standing == .over(5))
        #expect(BudgetUse(spent: 50, budget: 100).bar == (0.5, 0))
        #expect(BudgetUse(spent: 125, budget: 100).bar == (0.8, 0.2))
        // About on budget, so nothing is beyond it.
        #expect(BudgetUse(spent: 161, budget: 158).bar == (1, 0))
        #expect(BudgetUse(spent: 105, budget: 100).bar == (1, 0))
        #expect(BudgetUse(spent: 106, budget: 100).standing == .over(6))
        #expect(BudgetUse(spent: 106, budget: 100).bar.over > 0)
        // More came back than was spent.
        #expect(BudgetUse(spent: -5, budget: 100).bar == (0, 0))
    }

    /// The example library's September, whose lines add up to its balance.
    @Test func theExampleLibrarysSeptember() throws {
        let month = Self.month("2026-09", try Fixtures.exampleLibrary())
        #expect(month.accounts == ["conto-fineco"])
        #expect(month.cameIn == 3400)
        // 2,554.65 of spending lines, and 650 to the mortgage.
        #expect(month.spent == Decimal(string: "3204.65"))
        #expect(month.notSorted == 0)
        #expect(month.spending.amount(of: "home") == 650)
        #expect(month.moves == [.init(account: "conto-deposito", amount: 500)])
    }
}
