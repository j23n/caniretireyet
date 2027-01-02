import Foundation
import Model
import Testing
import Tracker

/// Credit cards in a month of spending (PROGRESS.md, "Credit cards"): a card
/// counts by its own lines in the months they cover in full, and by its
/// payments in every other. Only the first month after a missing statement
/// counts by both.
struct CardMonthTests {
    private static func line(_ account: AccountID, _ date: CalendarDate, _ id: BankLineID, _ amount: Decimal,
                             _ statementClass: StatementClass = .spending, _ category: CategoryID? = nil,
                             to other: AccountID? = nil) -> BankLine {
        BankLine(account: account, date: date, id: id, amount: amount, statementClass: statementClass,
                 otherAccount: other, category: category)
    }

    private static func library(_ values: [Valuation] = [], _ lines: [BankLine]) -> Library {
        var library = Library(accounts: [
            Account(id: "bank", name: "Bank", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "card", name: "Card", kind: .creditCard, currency: .eur, opened: "2020-01-01"),
            Account(id: "other-card", name: "Other card", kind: .creditCard, currency: .eur, opened: "2020-01-01",
                    closed: "2025-01-01"),
        ])
        values.forEach { library.upsert($0) }
        lines.forEach { library.upsert($0) }
        return library
    }

    private static func month(_ month: YearMonth, _ library: Library) -> SpendingMonth {
        Valuator(library: library).spendingMonth(month, in: library)
    }

    /// The card's statements start in May, so June to August are covered.
    private static let summer: [BankLine] = [
        line("card", "2026-05-20", "may", -70, .spending, "clothes"),
        line("card", "2026-06-10", "paid-may", 70, .transfer),
        line("card", "2026-06-15", "june", -300, .spending, "restaurants"),
        line("card", "2026-07-10", "paid-june", 300, .transfer),
        line("card", "2026-07-15", "july", -40, .spending, "restaurants"),
        line("card", "2026-08-20", "august", -5, .spending, "coffee"),
        line("bank", "2026-05-10", "pay-april", -90),
        line("bank", "2026-06-09", "pay-may", -70),
        line("bank", "2026-07-09", "pay-june", -300),
    ]

    /// A purchase counts in its own month, and its payment the month after
    /// is nothing.
    @Test func aPurchaseCountsWhenItsMade() {
        let library = Self.library([], Self.summer)
        let june = Self.month("2026-06", library), july = Self.month("2026-07", library)
        #expect(june.spent == 300)
        #expect(june.spending.amount(of: "eating-out") == 300)
        #expect(june.notSorted == 0)
        #expect(june.cardsByPayment.isEmpty)
        #expect(july.spent == 40)
        #expect(june.moves.isEmpty && july.moves.isEmpty)
        #expect(Self.month("2026-08", library).spent == 5)
    }

    /// Before the card's lines cover a month in full, it counts by what was
    /// paid, and the lines of the part they cover don't count.
    @Test func aCardCountsByItsPaymentsUntilItsLinesCoverAMonth() {
        let may = Self.month("2026-05", Self.library([], Self.summer))
        #expect(may.spent == 90)
        #expect(may.notSorted == 90)
        #expect(may.cardsByPayment == ["card"])
    }

    /// The month after the last line pays for purchases its lines counted,
    /// so it counts nothing, and the ones after it count by payments again:
    /// each purchase counts once.
    @Test func theBillAfterTheLastLineIsNothing() {
        let library = Self.library([], Self.summer + [
            Self.line("bank", "2026-08-09", "pay-july", -40, .spending, to: "card"),
            Self.line("bank", "2026-09-09", "pay-august", -5, .spending, to: "card"),
            Self.line("bank", "2026-10-09", "pay-september", -80, .spending, to: "card"),
        ])
        let september = Self.month("2026-09", library), october = Self.month("2026-10", library)
        #expect(september.spent == 0 && september.moves.isEmpty)
        #expect(september.cardsWaiting == ["card"] && september.cardsByPayment.isEmpty)
        #expect(october.spent == 80)
        #expect(october.cardsWaiting.isEmpty && october.cardsByPayment == ["card"])
    }

    /// A statement never imported leaves months without a line, which count
    /// by payments, so what was bought isn't lost.
    @Test func aStatementMissingInBetweenCountsByPayments() {
        let library = Self.library([], Self.summer + [
            Self.line("bank", "2026-09-09", "pay-august", -5, .spending, to: "card"),
            Self.line("bank", "2026-10-09", "pay-september", -80, .spending, to: "card"),
            Self.line("card", "2026-11-03", "november", -20, .spending, "coffee"),
        ])
        #expect(Self.month("2026-09", library).cardsWaiting == ["card"])
        #expect(Self.month("2026-10", library).spent == 80)
        #expect(Self.month("2026-10", library).cardsByPayment == ["card"])
        #expect(Self.month("2026-11", library).spent == 20)
        #expect(Self.month("2026-11", library).cardsByPayment.isEmpty)
    }

    /// With one statement missing, the next month's payment is the bill for
    /// it: what was bought counts once, a month late.
    @Test func oneStatementMissingCountsAMonthLate() {
        let library = Self.library([], Self.summer + [
            Self.line("bank", "2026-09-09", "pay-august", -5, .spending, to: "card"),
            Self.line("card", "2026-10-03", "october", -20, .spending, "coffee"),
            Self.line("card", "2026-10-09", "paid-september", 80, .transfer),
            Self.line("bank", "2026-10-09", "pay-september", -80, .spending, to: "card"),
            Self.line("bank", "2026-11-09", "pay-october", -20, .spending, to: "card"),
        ])
        let months: [YearMonth] = ["2026-08", "2026-09", "2026-10", "2026-11"]
        #expect(months.map { Self.month($0, library).spent } == [5, 0, 100, 0])
        #expect(months.allSatisfy { Self.month($0, library).moves.isEmpty })
        #expect(Self.month("2026-10", library).notSorted == 80)
    }

    /// Something bought from the bank for as much as the card was paid from
    /// elsewhere isn't the card's payment.
    @Test func aPurchaseOfTheSameAmountIsntThePayment() {
        let library = Self.library([], Self.summer.filter { $0.account == "card" } + [
            Self.line("bank", "2026-07-09", "market", -300, .spending, "groceries"),
        ])
        let july = Self.month("2026-07", library)
        #expect(july.spent == 340)
        #expect(july.moves == [.init(account: nil, amount: -300)])
    }

    /// Lines that lead from a balance before the month cover it from its
    /// first day.
    @Test func balancesSayWhichMonthsTheLinesCover() {
        let library = Self.library([
            Valuation(account: "card", date: "2026-04-30", balance: 0),
            Valuation(account: "card", date: "2026-05-31", balance: -70),
            Valuation(account: "card", date: "2026-08-31", balance: -45),
        ], Self.summer.filter { $0.id != "pay-april" })
        #expect(Self.month("2026-05", library).spent == 70)
        #expect(Self.month("2026-08", library).unexplained == 0)
    }

    @Test func aRefundLowersItsCategory() {
        let library = Self.library([], Self.summer + [
            Self.line("card", "2026-07-20", "back", 25, .spending, "restaurants"),
        ])
        #expect(Self.month("2026-07", library).spending.amount(of: "restaurants") == 15)
        #expect(Self.month("2026-07", library).spent == 15)
    }

    /// A part of the bill paid is still only a payment.
    @Test func aPartOfTheBillPaidIsNothing() {
        let library = Self.library([], [
            Self.line("card", "2026-05-01", "first", -1),
            Self.line("card", "2026-06-15", "june", -300),
            Self.line("card", "2026-07-10", "some", 100, .transfer),
            Self.line("card", "2026-07-25", "more", 50, .transfer),
            Self.line("bank", "2026-07-10", "pay-some", -100),
            Self.line("bank", "2026-07-24", "pay-more", -50),
        ])
        #expect(Self.month("2026-06", library).spent == 300)
        #expect(Self.month("2026-07", library).spent == 0)
        #expect(Self.month("2026-07", library).moves.isEmpty)
    }

    /// Two cards, one with lines: only its payment stops counting, also
    /// when both bills are the same amount and the bank's lines name them.
    @Test func eachCardCountsByItself() {
        var library = Self.library([], Self.summer + [
            Self.line("bank", "2026-07-10", "pay-other", -300, .transfer, to: "other-card"),
        ])
        library.accounts["other-card"]?.closed = nil
        let july = Self.month("2026-07", library)
        #expect(july.spent == 340)
        #expect(july.notSorted == 300)
        #expect(july.cardsByPayment == ["other-card"])
    }

    /// A card that doesn't count in Spending is a debt like any other: paying it is spent, and
    /// its lines don't count.
    @Test func aCardThatDoesntCountCountsByItsPayments() {
        var library = Self.library([], Self.summer + [
            Self.line("bank", "2026-08-09", "pay-july", -40, .transfer, to: "card"),
        ])
        library.accounts["card"]?.includeIn = IncludeIn(spending: false)
        #expect(Self.month("2026-08", library).spent == 40)
        #expect(Self.month("2026-08", library).accounts == ["bank"])
    }

    /// The bank account's totals were typed, with the card's bill in what
    /// was spent: the bill comes out of them, and the purchases count.
    @Test func typedTotalsLoseThePayment() {
        let library = Self.library([
            Valuation(account: "bank", date: "2026-06-30", balance: 1000),
            Valuation(account: "bank", date: "2026-07-31", balance: 1500, moneyIn: 2000, moneyOut: 1500),
        ], Self.summer.filter { $0.account == "card" })
        let july = Self.month("2026-07", library)
        #expect(july.spent == 1240)
        #expect(july.notSorted == 1200)
        #expect(july.kept == 760)
        #expect(july.moves.isEmpty)
    }

    /// The bill for a month whose statement is missing stays in the typed
    /// totals, and it came from the bank, not from elsewhere.
    @Test func typedTotalsKeepTheBillForAMissingStatement() {
        let library = Self.library([
            Valuation(account: "bank", date: "2026-09-30", balance: 1000),
            Valuation(account: "bank", date: "2026-10-31", balance: 1420, moneyIn: 500, moneyOut: 80),
        ], Self.summer.filter { $0.account == "card" } + [
            Self.line("card", "2026-10-03", "october", -20, .spending, "coffee"),
            Self.line("card", "2026-10-09", "paid-september", 80, .transfer),
        ])
        let october = Self.month("2026-10", library)
        #expect(october.spent == 100)
        #expect(october.kept == 400)
        #expect(october.moves.isEmpty)
    }

    /// A payment no spending account made is money from elsewhere.
    @Test func aPaymentFromElsewhereIsAMove() {
        let library = Self.library([], Self.summer.filter { $0.account == "card" })
        #expect(Self.month("2026-07", library).moves == [.init(account: nil, amount: -300)])
    }

    /// Money the card sends back to the bank is nothing either.
    @Test func moneyBackFromTheCardIsNothing() {
        let library = Self.library([], Self.summer + [
            Self.line("card", "2026-07-20", "out", -12, .transfer, to: "bank"),
            Self.line("bank", "2026-07-21", "in", 12, .transfer, to: "card"),
        ])
        #expect(Self.month("2026-07", library).spent == 40)
        #expect(Self.month("2026-07", library).moves.isEmpty)
    }

    /// What the card's balance grew by without a line is spent, not sorted.
    @Test func aCardsBalanceChecksItsLines() {
        let library = Self.library([
            Valuation(account: "card", date: "2026-06-30", balance: -300),
            Valuation(account: "card", date: "2026-07-31", balance: -60),
        ], Self.summer)
        let july = Self.month("2026-07", library)
        #expect(july.unexplained == -20)
        #expect(july.spent == 60)
        #expect(july.notSorted == 20)
    }

    /// The same household for a year, paying by card or from the bank:
    /// every month costs the same, in every category, and keeps the same.
    @Test func payingByCardOrFromTheBankCostsTheSame() {
        let categories: [CategoryID?] = ["supermarket", "restaurants", nil, "fuel", "clothes"]
        var purchases: [(date: CalendarDate, amount: Decimal, category: CategoryID?)] = []
        for index in 0..<240 {
            let date = CalendarDate("2026-01-01").adding(days: index * 365 / 240)
            let cents = Decimal((index * 7919) % 12_000 + 100)
            // Every 17th is money back.
            purchases.append((date, index % 17 == 16 ? cents / 300 : -cents / 100, categories[index % 5]))
        }
        let pay = (1...12).map { month in
            Self.line("bank", YearMonth(year: 2026, month: month)!.firstDay.adding(days: 26), "pay", 4000, .income)
        }
        func bought(with account: AccountID) -> [BankLine] {
            purchases.enumerated().map { index, purchase in
                Self.line(account, purchase.date, BankLineID(rawValue: "p\(index)"), purchase.amount.rounded(scale: 2),
                          .spending, purchase.category)
            }
        }
        let fromBank = Self.library([], pay + bought(with: "bank"))

        let onCard = bought(with: "card")
        var bills: [BankLine] = []
        for month in 1...11 {
            let month = YearMonth(year: 2026, month: month)!
            let owed = -onCard.filter { $0.date.yearMonth == month }.reduce(Decimal(0)) { $0 + $1.amount }
            let due = month.next.firstDay.adding(days: 9)
            bills.append(Self.line("bank", due, "bill", -owed))
            bills.append(Self.line("card", due.adding(days: 1), "paid", owed, .transfer))
        }
        let byCard = Self.library([Valuation(account: "card", date: "2025-12-31", balance: 0),
                                   Valuation(account: "card", date: "2026-01-31",
                                             balance: onCard.filter { $0.date <= "2026-01-31" }
                                                 .reduce(Decimal(0)) { $0 + $1.amount })],
                                  pay + onCard + bills)
        for month in 1...12 {
            let month = YearMonth(year: 2026, month: month)!
            let bank = Self.month(month, fromBank), card = Self.month(month, byCard)
            #expect(card.spent == bank.spent, "\(month)")
            #expect(card.kept == bank.kept, "\(month)")
            #expect(card.notSorted == bank.notSorted, "\(month)")
            #expect(card.spending.categories == bank.spending.categories, "\(month)")
            #expect(card.moves.isEmpty, "\(month)")
        }
    }
}
