import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// The months screens' logic (UI.md, "Your months" and "A month's lines"):
/// which lines a filter shows, what a line's editor saves, and typed
/// totals. A made-up September of a current account that opens at 1,000
/// and closes at 1,500: pay of 1,000 and two shop payments of 400 and 100.
struct MonthsDataTests {
    private static func line(_ date: CalendarDate, _ id: BankLineID, _ amount: Decimal, _ text: String,
                             _ statementClass: StatementClass) -> BankLine {
        BankLine(account: "conto", date: date, id: id, amount: amount, text: text, statementClass: statementClass,
                 source: .import)
    }

    private static func library() -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "risparmio", name: "Risparmio", kind: .savings, currency: .eur, opened: "2020-01-01"),
        ])
        library.upsert(Valuation(account: "conto", date: "2026-08-31", balance: 1000))
        library.upsert(Valuation(account: "conto", date: "2026-09-30", balance: 1500, moneyIn: 0, moneyOut: 0))
        library.save([
            line("2026-09-10", "pay", 1000, "Stipendio ACME", .income),
            line("2026-09-12", "shop1", -400, "Esselunga Milano 1234", .spending),
            line("2026-09-20", "shop2", -100, "Esselunga Milano 5678", .spending),
        ])
        return library
    }

    private static func september(_ library: Library) throws -> AccountMonth {
        try #require(library.accountMonth(of: "conto", through: "2026-09-30"))
    }

    @Test func theMonthAddsUpWithLinesToCheck() throws {
        let month = try Self.september(Self.library())
        #expect(month.status == .toCheck(3))
        let totals = MonthTotals(month)
        #expect(totals.cameIn == 1000)
        #expect(totals.spent == 500)
        #expect(totals.saved == 500)
    }

    @Test func filtersShowTheirLines() throws {
        var library = Self.library()
        var shop = try #require(library.lines(for: "conto").first { $0.id == "shop2" })
        shop.removed = true
        library.save([shop])
        let lines = try Self.september(library).lines
        #expect(lines.filter(MonthLineFilter.toCheck.shows).map(\.id) == ["pay", "shop1"])
        #expect(lines.filter(MonthLineFilter.notSorted.shows).map(\.id) == ["shop1"])
        #expect(lines.filter(MonthLineFilter.spending.shows).map(\.id) == ["shop1"])
        #expect(lines.filter(MonthLineFilter.removed.shows).map(\.id) == ["shop2"])
        #expect(lines.filter(MonthLineFilter.all.shows).count == 3)
    }

    /// Money moved to savings, given to the other line from the same shop
    /// too: both are confirmed, and only the first keeps the note.
    @Test func anEditGoesToTheSimilarLines() throws {
        var library = Self.library()
        let month = try Self.september(library)
        let shop = try #require(month.lines.first { $0.id == "shop1" })
        var edit = MonthLineEdit(shop)
        #expect(edit.phrase == "Esselunga Milano")
        edit.statementClass = .transfer
        edit.other = "risparmio"
        edit.note = "  saved  "
        edit.appliesToSimilar = true
        edit.apply(to: shop, in: month, library: &library)

        let lines = library.lines(for: "conto")
        let shops = lines.filter { $0.id != "pay" }
        let classes = shops.map(\.statementClass)
        let others = shops.map(\.otherAccount)
        let confirmed = shops.map(\.isConfirmed)
        let notes = shops.map(\.note)
        let pay = lines.first { $0.id == "pay" }
        let september = try Self.september(library)
        let risparmio: AccountID = "risparmio"
        #expect(classes == [StatementClass.transfer, StatementClass.transfer])
        #expect(others == [risparmio, risparmio])
        #expect(confirmed == [true, true])
        #expect(notes == ["saved", nil])
        #expect(pay?.isConfirmed == false)
        #expect(september.status == .toCheck(1))
    }

    @Test func aClassOtherThanMovedForgetsTheOtherAccount() throws {
        let library = Self.library()
        let month = try Self.september(library)
        var shop = try #require(month.lines.first { $0.id == "shop1" })
        shop.statementClass = .transfer
        shop.otherAccount = "risparmio"
        var edit = MonthLineEdit(shop)
        edit.statementClass = .oneOff
        let changed = edit.changedLines(shop, in: month, library: library)
        #expect(changed.count == 1)
        #expect(changed.first?.otherAccount == nil)
        #expect(changed.first?.statementClass == .oneOff)
    }

    /// Spending that pays a card keeps saying which one when only its note or
    /// category changes.
    @Test func spendingThatPaysACardKeepsTheCard() throws {
        var library = Self.library()
        library.accounts["visa"] = Account(id: "visa", name: "Visa", kind: .creditCard, currency: .eur,
                                           opened: "2020-01-01")
        let month = try Self.september(library)
        var bill = try #require(month.lines.first { $0.id == "shop1" })
        bill.otherAccount = "visa"
        var edit = MonthLineEdit(bill)
        edit.note = "August's bill"
        edit.category = "bills"
        #expect(edit.changedLines(bill, in: month, library: library).first?.otherAccount == "visa")
        edit.statementClass = .oneOff
        #expect(edit.changedLines(bill, in: month, library: library).first?.otherAccount == nil)
    }

    /// On iPhone the same-words toggles are only for money moved: leaving
    /// it turns them off, so hidden toggles change nothing.
    @Test func similarTogglesOnlyForMovedOnIPhone() {
        var edit = MonthLineEdit(Self.line("2026-09-03", "move", -400, "Bonifico Directa", .transfer))
        edit.appliesToSimilar = true
        edit.remembers = true
        #expect(edit.offersSimilar(isWide: false))
        edit.dropSimilarNotOffered(isWide: false)
        #expect(edit.appliesToSimilar && edit.remembers)

        edit.statementClass = .spending
        #expect(edit.offersSimilar(isWide: true))
        edit.dropSimilarNotOffered(isWide: true)
        #expect(edit.appliesToSimilar && edit.remembers)

        #expect(!edit.offersSimilar(isWide: false))
        edit.dropSimilarNotOffered(isWide: false)
        #expect(!edit.appliesToSimilar && !edit.remembers)
    }

    /// A category goes to the similar lines with the class, and only to
    /// spending: a line that becomes something else drops it.
    @Test func aCategoryGoesWithSpending() throws {
        var library = Self.library()
        let month = try Self.september(library)
        let shop = try #require(library.lines(for: "conto").first { $0.id == "shop1" })
        var edit = MonthLineEdit(shop)
        edit.category = "groceries"
        edit.appliesToSimilar = true
        edit.apply(to: shop, in: month, library: &library)
        let categories = library.lines(for: "conto").filter { $0.id != "pay" }.map(\.category)
        let groceries: CategoryID = "groceries"
        #expect(categories == [groceries, groceries])

        let sorted = try #require(library.lines(for: "conto").first { $0.id == "shop1" })
        var moved = MonthLineEdit(sorted)
        #expect(moved.category == "groceries")
        moved.statementClass = .transfer
        #expect(moved.changedLines(sorted, in: month, library: library).first?.category == nil)
    }

    /// The editor offers the visible categories, and a hidden one only for
    /// the line that has it.
    @Test func theEditorOffersTheLinesHiddenCategory() {
        var settings = LibrarySettings(baseCurrency: .eur)
        var travel = settings.category("travel")
        travel.hidden = true
        settings.updateCategory(travel)
        let offered = MonthLineEdit.categories(settings, keeping: nil).map(\.id)
        #expect(!offered.contains("travel"))
        #expect(MonthLineEdit.categories(settings, keeping: "travel").map(\.id).last == "travel")
        #expect(MonthLineEdit.categories(settings, keeping: "groceries").map(\.id) == offered)
        // A category inside a group is offered only for the line that has it.
        #expect(MonthLineEdit.categories(settings, keeping: "fuel").map(\.id) == offered + ["fuel"])
    }

    /// Four typed numbers: what moved between your accounts is the rest.
    @Test func typedTotalsMoveTheRest() {
        let totals = MonthTypedTotals(opening: PreviewLibrary.d("412.30"), spent: PreviewLibrary.d("287.40"),
                                      closing: PreviewLibrary.d("424.90"))
        #expect(totals.expectedClosing == PreviewLibrary.d("124.90"))
        #expect(totals.moved == 300)
        #expect(MonthTypedTotals(opening: 1000, cameIn: 100, spent: 50, tax: 20, closing: 900).moved == -130)
        #expect(MonthTypedTotals(opening: nil, closing: 10).moved == nil)
        #expect(MonthTypedTotals(opening: 10, closing: nil).moved == nil)
    }

    @Test func monthWords() {
        let locale = Locale(identifier: "en_US")
        #expect(MonthText.title("2026-10-31", locale: locale) == "October 2026")
        #expect(MonthText.typedTotalsWait("2026-11-30", locale: Locale(identifier: "en_GB"))
            == "Opens on 30 Nov, when the month is over. To type them sooner, start the check-in today.")
        #expect(MonthText.kind(.transfer, other: "Risparmio") == "Moved to Risparmio")
        #expect(MonthText.kind(.ignore, other: nil) == "Not counted")
        #expect(MonthText.classes(recordsInterest: false).contains(.interest) == false)
        #expect(MonthText.classes(recordsInterest: true).contains(.interest))
    }
}
