import Foundation
import Model
import Testing
import Tracker

/// A payment that two imports wrote differently, so it's in twice (IMPORT.md,
/// "The same payment twice"). A made-up October: 3,000 pay, 900 rent, and a
/// dinner of 42.90 that the second file books a day later.
struct RepeatedPaymentTests {
    static let mac: ImportMark = "2026-10-31 aaaaaaaa MacBook"
    static let phone: ImportMark = "2026-11-01 bbbbbbbb iPhone"

    static func line(_ day: Int, _ id: BankLineID, _ amount: String, _ mark: ImportMark?) -> BankLine {
        BankLine(account: "conto", date: CalendarDate(year: 2026, month: 10, day: day)!, id: id, amount: Decimal(string: amount)!,
                 statementClass: Decimal(string: amount)! > 0 ? .income : .spending, source: .import, importMark: mark)
    }

    static func library(_ extra: [BankLine]) -> Library {
        var library = Library(accounts: [Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01")])
        library.upsert(Valuation(account: "conto", date: "2026-09-30", balance: 1000))
        library.upsert(Valuation(account: "conto", date: "2026-10-31", balance: Decimal(string: "3057.1")!))
        for line in [line(1, "rent", "-900", mac), line(14, "dinner", "-42.9", mac), line(27, "pay", "3000", mac)] + extra {
            library.upsert(line)
        }
        return library
    }

    @Test func aPaymentTwoImportsWroteDifferentlyIsFound() throws {
        var library = Self.library([Self.line(15, "dinner-2", "-42.9", Self.phone)])
        let payment = try #require(library.repeatedPayments().first)
        #expect(payment.kept.id == "dinner")
        #expect(payment.repeated.id == "dinner-2")
        #expect(payment.stretch.difference == Decimal(string: "42.9"))

        library.countOnce(payment)
        #expect(library.repeatedPayments().isEmpty)
        #expect(library.lineStretches(of: "conto").first?.addsUp == true)
        let october = try #require(library.valuations(for: "conto").last)
        #expect(october.moneyIn == 3000)
        #expect(october.moneyOut == Decimal(string: "942.9"))
    }

    @Test func twoPaymentsAreAskedAboutOnce() throws {
        var library = Self.library([Self.line(15, "dinner-2", "-42.9", Self.phone)])
        library.countBoth(try #require(library.repeatedPayments().first))
        #expect(library.repeatedPayments().isEmpty)
        #expect(library.lineStretches(of: "conto").first?.addsUp == false)

        // A third line may still be one of them.
        library.upsert(Self.line(16, "dinner-3", "-42.9", "2026-11-02 cccccccc iPad"))
        library.upsert(Valuation(account: "conto", date: "2026-10-31", balance: Decimal(string: "3014.2")!))
        #expect(library.repeatedPayments().first?.repeated.id == "dinner-3")
    }

    @Test func otherLinesArentTakenForIt() {
        let different = Self.line(15, "dinner-2", "-42.9", Self.phone)
        var sameImport = different, late = different, removed = different, other = different
        sameImport.importMark = Self.mac
        late.date = "2026-10-20"
        removed.removed = true
        other.amount = -40
        for line in [sameImport, late, removed, other] { #expect(Self.library([line]).repeatedPayments().isEmpty) }
        // Lines imported before the import was kept go by amount and date.
        var unmarked = different
        unmarked.importMark = nil
        #expect(Self.library([unmarked]).repeatedPayments().count == 1)
    }

    @Test func whatThePersonConfirmedStays() {
        var confirmed = Self.line(15, "dinner-2", "-42.9", Self.phone)
        confirmed.confirmed = true
        #expect(Self.library([confirmed]).repeatedPayments().first?.kept.id == "dinner-2")
    }

    @Test func aNoteStaysUnlessItsEmpty() {
        var noted = Self.line(15, "dinner-2", "-42.9", Self.phone)
        noted.note = "With Ada"
        #expect(Self.library([noted]).repeatedPayments().first?.kept.id == "dinner-2")
        noted.note = ""
        #expect(Self.library([noted]).repeatedPayments().first?.kept.id == "dinner")
    }
}
