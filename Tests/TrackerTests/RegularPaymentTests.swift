import Foundation
import Model
import Testing
import TestSupport
@testable import Tracker

/// What's paid at a steady interval (PROGRESS.md, "Regular payments"), in a
/// made-up household.
struct RegularPaymentTests {
    private static func line(_ date: CalendarDate, _ amount: Decimal, _ text: String, _ category: CategoryID? = nil,
                             to other: AccountID? = nil) -> BankLine {
        BankLine(account: "conto", date: date, id: BankLineID(rawValue: "\(text)-\(date)-\(amount)"), amount: -amount,
                 text: text, statementClass: other == nil ? .spending : .transfer, otherAccount: other,
                 category: category)
    }

    /// `text` on the `day` of each month from January 2026, for `amounts`.
    private static func monthly(_ text: String, _ category: CategoryID?, day: Int = 5,
                                _ amounts: [Decimal]) -> [BankLine] {
        amounts.enumerated().map { index, amount in
            line(YearMonth("2026-01").adding(months: index).firstDay.adding(days: day - 1), amount, text, category)
        }
    }

    private static func payments(_ lines: [BankLine]) -> RegularPayments {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "mutuo", name: "Mutuo", kind: .mortgage, currency: .eur, opened: "2020-01-01"),
            Account(id: "risparmio", name: "Risparmio", kind: .savings, currency: .eur, opened: "2020-01-01"),
        ])
        lines.forEach { library.upsert($0) }
        let last = lines.map(\.date).max()?.yearMonth ?? "2026-01"
        let months = (0..<RegularPayments.months).reversed().map { last.adding(months: -$0) }
        return RegularPayments(Valuator(library: library).spendingMonths(months, in: library), settings: library.settings)
    }

    @Test func aSubscription() throws {
        let found = Self.payments(Self.monthly("Telefonica 4411", "phone", [55, 55, 55]))
        let phone = try #require(found.monthly.first)
        #expect(found.monthly.count == 1)
        #expect(phone.name == "Telefonica")
        #expect(phone.amount == 55)
        #expect(phone.category == "phone")
        #expect(phone.lines.count == 3)
        #expect(!phone.varies)
        #expect(phone.change == nil)
        #expect(found.perMonth == 55)
        // Twice isn't regular yet.
        #expect(Self.payments(Self.monthly("Telefonica", "phone", [55, 55])).isEmpty)
    }

    @Test func aNewPrice() throws {
        let phone = try #require(Self.payments(Self.monthly("Telefonica", "phone", [55, 55, 55, 59])).monthly.first)
        #expect(phone.amount == 59)
        #expect(phone.change == .init(since: "2026-04-05", amount: 4))
        // Still said when it's been the price for some months, and not when it's old.
        let later = Self.monthly("Telefonica", "phone", [55, 55] + Array(repeating: 59, count: 8))
        #expect(Self.payments(later).monthly.first?.change?.since == "2026-03-05")
        let old = Self.monthly("Telefonica", "phone", [55, 55] + Array(repeating: 59, count: 14))
        #expect(Self.payments(old).monthly.first?.change == nil)
        // In another currency it's a little different every time, which is no new price.
        let foreign = try #require(Self.payments(Self.monthly("Streamly", "streaming", [
            Decimal(1231) / 100, Decimal(1245) / 100, Decimal(1229) / 100, Decimal(1250) / 100])).monthly.first)
        #expect(foreign.change == nil)
        #expect(!foreign.varies)
    }

    /// Power is another amount every month. So is a restaurant, which isn't
    /// a bill.
    @Test func billsThatVary() throws {
        let amounts: [Decimal] = [90, 140, 110, 160]
        let power = try #require(Self.payments(Self.monthly("Stadtwerke", "energy", amounts)).monthly.first)
        #expect(power.varies)
        #expect(power.amount == 125)
        #expect(Self.payments(Self.monthly("Da Gino", "restaurants", amounts)).isEmpty)
        #expect(Self.payments(Self.monthly("Someone", nil, amounts)).isEmpty)
        // A shop for the home isn't a bill either.
        #expect(Self.payments(Self.monthly("Mobili Rossi", "furniture", amounts)).isEmpty)
        #expect(Self.payments(Self.monthly("Bills & Co", "bills", [10, 90, 20, 300])).isEmpty)
    }

    /// A payee that's paid every month, and once a year for something else.
    @Test func everyMonthAndOnceAYear() {
        let monthly = (0..<23).map { index in
            Self.line(YearMonth("2025-01").adding(months: index).firstDay.adding(days: 13), Decimal(299) / 100,
                      "APPLE.COM/BILL", "streaming")
        }
        let yearly = ["2025-03-02", "2026-03-02"].map {
            Self.line(CalendarDate($0) ?? "2025-01-01", Decimal(2999) / 100, "APPLE.COM/BILL", "streaming")
        }
        let found = Self.payments(monthly + yearly)
        #expect(found.monthly.map(\.amount) == [Decimal(299) / 100])
        // The yearly one, 12 days before a monthly one, doesn't end it.
        #expect(found.monthly.first?.lines.count == 23)
        #expect(found.yearly.map(\.amount) == [Decimal(2999) / 100])
        #expect(found.yearly.first?.lines.count == 2)
    }

    /// The yearly payment is the payee's latest line, and the monthly one
    /// costs more since January.
    @Test func onceAYearAfterTheLatestMonth() throws {
        let monthly = (0..<15).map { index in
            Self.line(YearMonth("2025-01").adding(months: index).firstDay.adding(days: 13),
                      Decimal(index < 12 ? 299 : 399) / 100, "APPLE.COM/BILL", "streaming")
        }
        let yearly = ["2025-03-20", "2026-03-20"].map {
            Self.line(CalendarDate($0) ?? "2025-01-01", Decimal(2999) / 100, "APPLE.COM/BILL", "streaming")
        }
        let found = Self.payments(monthly + yearly)
        #expect(found.yearly.map(\.amount) == [Decimal(2999) / 100])
        let month = try #require(found.monthly.first)
        #expect(found.monthly.count == 1)
        #expect(month.lines.count == 15)
        #expect(month.change?.since == "2026-01-14")
    }

    /// 100 francs more, while a franc went from 1 € to 1.25 €.
    @Test func aNewPriceInAnotherCurrency() throws {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: "CHF", opened: "2020-01-01"),
        ])
        for (index, amount) in [1_000, 1_000, 1_000, 1_100].enumerated() {
            let day = YearMonth("2026-01").adding(months: index).firstDay
            library.upsert(Self.line(day, Decimal(amount), "Miete", "rent"))
            library.upsert(FXRecord(base: .eur, quote: "CHF", date: day, rate: index == 3 ? Decimal(8) / 10 : 1))
        }
        let months = RegularPayments.months
        let counted = Valuator(library: library)
            .spendingMonths((0..<months).reversed().map { YearMonth("2026-04").adding(months: -$0) }, in: library)
        let rent = try #require(RegularPayments(counted, settings: library.settings).monthly.first)
        #expect(rent.amount == 1_375)
        #expect(rent.change?.amount == 125)
    }

    @Test func thePayeeWithoutMonthsAndNumbers() {
        let months = ["gennaio", "Febbraio", "MARZO 03/2026"].enumerated().map { index, month in
            Self.line(YearMonth("2026-01").adding(months: index).firstDay, 1_250, "Asilo nido \(month)", "childcare")
        }
        #expect(Self.payments(months).monthly.map(\.name) == ["Asilo nido"])
        #expect(Payee(Self.line("2026-01-01", 1, "Caffè Più · 12/01 · carta 99"))?.name == "Caffè Più")
        func key(_ text: String) -> String? { Payee(Self.line("2026-01-01", 1, text))?.key }
        #expect(key("caffe piu") == key("Caffè PIÙ"))
        #expect(Payee(Self.line("2026-01-01", 1, "12/01 4411")) == nil)
        #expect(Payee(Self.line("2026-01-01", 1, "")) == nil)
    }

    /// Paying off a loan is spent; moving money to savings isn't.
    @Test func aLoanAndSavings() throws {
        let lines = ["2026-01-02", "2026-02-02", "2026-03-02"].flatMap { (date: CalendarDate) in
            [Self.line(date, 780, "Rata \(date.month) mutuo", to: "mutuo"),
             Self.line(date, 500, "Giroconto", to: "risparmio")]
        }
        let found = Self.payments(lines).monthly
        #expect(found.map(\.name) == ["Rata mutuo"])
        #expect(found.first?.category == "rent")
    }

    /// What didn't come again has ended, once the account has later lines.
    @Test func whatEnded() {
        let gym = Self.monthly("Gym", "sports", [30, 30, 30])
        #expect(Self.payments(gym).monthly.count == 1)
        #expect(Self.payments(gym + [Self.line("2026-04-10", 5, "Bar")]).monthly.count == 1)
        #expect(Self.payments(gym + [Self.line("2026-04-20", 5, "Bar")]).isEmpty)
        // After a break, only the payments since count.
        let back = gym + ["2026-06-05", "2026-07-05"].map { Self.line($0, 30, "Gym", "sports") }
        #expect(Self.payments(back).isEmpty)
        #expect(Self.payments(back + [Self.line("2026-08-05", 30, "Gym", "sports")]).monthly.first?.lines.count == 3)
    }

    /// Two subscriptions of one shop, each with its own amount.
    @Test func twoOfOneShop() {
        let lines = Self.monthly("Appstore", "streaming", day: 3, [3, 3, 3])
            + Self.monthly("Appstore", "streaming", day: 20, [10, 10, 10])
        let found = Self.payments(lines)
        #expect(found.monthly.map(\.amount) == [10, 3])
        #expect(found.perMonth == 13)
        // Every week isn't every month.
        let weekly = (0..<12).map { Self.line(CalendarDate("2026-01-03").adding(days: $0 * 7), 25, "Piano lesson") }
        #expect(Self.payments(weekly).isEmpty)
    }

    @Test func onceAYear() throws {
        let lines = [Self.line("2025-03-10", 300, "Assicurazione auto", "car-insurance"),
                     Self.line("2026-03-12", 340, "Assicurazione auto", "car-insurance"),
                     Self.line("2026-10-01", 5, "Bar")]
        let found = Self.payments(lines)
        let car = try #require(found.yearly.first)
        #expect(found.monthly.isEmpty)
        #expect(car.amount == 340)
        #expect(car.change == .init(since: "2026-03-12", amount: 40))
        #expect(found.perYear == 340)
        // A trip each summer costs something else each time.
        #expect(Self.payments([Self.line("2025-07-10", 300, "Hotel Mare", "travel"),
                               Self.line("2026-07-12", 512, "Hotel Mare", "travel")]).isEmpty)
    }

    /// A made-up US household: rent, bills and a card for the train, but no
    /// restaurants or supermarkets.
    @Test func theExampleHousehold() throws {
        let library = try Fixtures.usExampleLibrary()
        let last = library.latestSpendingMonth(today: "2026-11-30")
        let months = (0..<RegularPayments.months).reversed().map { last.adding(months: -$0) }
        let found = RegularPayments(Valuator(library: library).spendingMonths(months, in: library),
                                    settings: library.settings)
        #expect(found.monthly.map(\.name) == ["MAPLE COURT APTS RENT", "PG&E WEB ONLINE", "VERIZON WIRELESS",
                                              "COMCAST XFINITY", "CLIPPER CARD", "LEMONADE INSURANCE"])
        #expect(found.yearly.isEmpty)
    }
}
