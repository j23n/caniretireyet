import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// The words of what's paid every month (UI.md, "Paid every month").
struct RegularPaymentWordsTests {
    private func payments(_ lines: [BankLine]) -> RegularPayments {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
        ])
        library.save(lines)
        let last = YearMonth("2026-11")
        let months = (0..<RegularPayments.months).reversed().map { last.adding(months: -$0) }
        return RegularPayments(Valuator(library: library).budgetMonths(months, in: library),
                               settings: library.settings)
    }

    private func line(_ date: CalendarDate, _ amount: Decimal, _ text: String, _ category: CategoryID?) -> BankLine {
        BankLine(account: "conto", date: date, id: BankLineID(rawValue: "\(text)-\(date)"), amount: -amount,
                 text: text, statementClass: .spending, category: category)
    }

    private func monthly(_ text: String, _ category: CategoryID?, _ amounts: [Decimal]) -> [BankLine] {
        amounts.enumerated().map { index, amount in
            line(YearMonth("2026-11").adding(months: index + 1 - amounts.count).firstDay.adding(days: 4), amount, text,
                 category)
        }
    }

    private var words: RegularPaymentWords {
        RegularPaymentWords(settings: LibrarySettings(), currency: .eur, locale: Locale(identifier: "en_US"),
                            today: "2026-11-20")
    }

    @Test func everyMonth() {
        let found = payments(monthly("Telefonica", "phone", [55, 55, 59, 59])
            + monthly("Stadtwerke", "energy", [90, 150, 120])
            + monthly("Rent", "rent", [780, 780, 780]) + monthly("Someone", nil, [20, 20, 20]))
        #expect(RegularPaymentWords.title(found) == "Paid every month")
        #expect(words.summary(found).text == "€979 before you’ve bought anything.")
        #expect(words.row(found).text == "€979 for 4 things")
        #expect(found.monthly.map { words.detail($0).text } == [
            "Rent or mortgage", "Power and heating · on average",
            "Phone and internet · €4 more since October", "Not sorted",
        ])
        #expect(found.monthly.map { words.emoji($0) } == ["🔑", "💡", "📱", "❔"])
        #expect(found.monthly.map { words.group($0)?.id } == ["home", "bills", "bills", nil])
    }

    @Test func onceAYear() {
        let found = payments([line("2025-03-10", 330, "Insurer", "car-insurance"),
                              line("2026-03-12", 312, "Insurer", "car-insurance")])
        #expect(RegularPaymentWords.title(found) == "Paid once a year")
        #expect(words.summary(found).text == "€312 a year.")
        #expect(words.row(found).text == "€312 for 1 thing")
        #expect(found.yearly.first.map { words.detail($0).text }
            == "Car insurance · in March · €18 less than the year before")
    }

    /// A price that changed last year says which year.
    @Test func sinceLastYear() {
        let found = payments(monthly("Telefonica", "phone", [55, 55] + Array(repeating: 50, count: 12)))
        #expect(found.monthly.first.map { words.detail($0).text }
            == "Phone and internet · €5 less since Dec 2025")
    }
}
