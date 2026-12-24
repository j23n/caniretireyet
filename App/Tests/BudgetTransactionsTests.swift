import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Budget's transactions (UI.md, "A month's transactions" and "One
/// transaction"): the filters, the search, the days, the words and what a
/// transaction's page saves. A made-up November.
struct BudgetTransactionsTests {
    private static func line(_ date: CalendarDate, _ id: BankLineID, _ amount: Decimal, _ text: String,
                             _ statementClass: StatementClass, _ category: CategoryID? = nil,
                             to other: AccountID? = nil, confirmed: Bool? = nil) -> BankLine {
        BankLine(account: "conto", date: date, id: id, amount: amount, text: text, statementClass: statementClass,
                 otherAccount: other, category: category, confirmed: confirmed)
    }

    private static let library: Library = {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "risparmio", name: "Risparmio", kind: .savings, currency: .eur, opened: "2020-01-01"),
            Account(id: "mutuo", name: "Mutuo", kind: .mortgage, currency: .eur, opened: "2020-01-01"),
        ])
        library.save([
            line("2026-10-30", "october", -20, "Mercato 1", .spending, "groceries"),
            line("2026-11-02", "mortgage", -780, "Rata mutuo", .transfer, to: "mutuo", confirmed: true),
            line("2026-11-03", "market", -45, "Mercato 2", .spending, "groceries", confirmed: true),
            line("2026-11-03", "again", -15, "Mercato 3", .spending),
            line("2026-11-05", "saved", -300, "Giroconto", .transfer, to: "risparmio"),
            line("2026-11-09", "flight", -145, "Nordair 7KQ2", .spending, "travel", confirmed: true),
            line("2026-11-27", "pay", 3000, "Stipendio", .income, confirmed: true),
        ])
        return library
    }()

    private static let month = Valuator(library: library).budgetMonth("2026-11", in: library)
    private static let words = TransactionWords(settings: library.settings, accounts: library.accounts,
                                                locale: Locale(identifier: "en_US"))

    private func kind(_ id: BankLineID) -> BudgetLine? { Self.month.lines.first { $0.line.id == id } }

    @Test func whatEachIs() throws {
        let details = Self.month.lines.map(Self.words.detail)
        let group = Self.words.group(.spent("rent"))?.id
        #expect(details == ["Income", Self.library.settings.category("travel").name, "Moved to Risparmio",
                            Self.library.settings.category("groceries").name, "Not sorted",
                            Self.library.settings.category("rent").name])
        #expect(group == "home")
        #expect(Self.words.emoji(.spent(nil)) == "❔")
        #expect(Self.words.group(.cameIn) == nil && Self.words.group(.spent(nil)) == nil)
        #expect(TransactionWords.choice(.spending, isIn: true) == "Money back")
        #expect(TransactionWords.choice(.spending, isIn: false) == "Spending")
        let pay = try #require(kind("pay"))
        #expect(Self.words.whyNotCounted(pay, in: Self.month) == nil)
    }

    @Test func theFilters() {
        let filters = Self.words.filters(Self.month)
        let groups = filters.compactMap { filter -> CategoryID? in
            if case .category(let id) = filter { id } else { nil }
        }
        #expect(Set(groups) == ["home", "groceries", "travel"])
        #expect(Array(filters.prefix(4)) == [.all, .toCheck, .notSorted, .cameIn])
        #expect(filters.last == .moved)
        #expect(Self.words.shown(.removed, in: Self.month) == .all)
        #expect(Self.words.shown(.category("rent"), in: Self.month) == .category("rent"))
        #expect(Self.words.shown(.category("supermarket"), in: Self.month) == .category("groceries"))
        #expect(Self.words.shown(.category("health"), in: Self.month) == .all)
        #expect(Self.words.title(.toCheck) == "New" && Self.words.title(.all) == "All")
    }

    @Test func theSearch() {
        func ids(_ search: String) -> [BankLineID] {
            Self.words.found(search, in: Self.month.lines(.all)).map(\.line.id)
        }
        #expect(ids(" mercáto ") == ["market", "again"])
        #expect(ids("travel") == ["flight"])
        #expect(ids("risparmio") == ["saved"])
        #expect(ids("").count == 6)
        #expect(ids("nowhere").isEmpty)
    }

    @Test func theDays() {
        let days = TransactionWords.days(Self.month.lines(.all))
        let dates = days.map(\.date)
        let spent = days.map(\.spent)
        #expect(dates == ["2026-11-27", "2026-11-09", "2026-11-05", "2026-11-03", "2026-11-02"])
        #expect(spent == [0, 145, 0, 60, 780])
        #expect(Self.words.day("2026-11-30") == "November 30")
    }

    @Test func whatTheListAddsUpTo() {
        func summary(_ filter: BudgetLineFilter) -> String {
            Self.words.summary(Self.month.lines(filter), currency: "USD").text
        }
        #expect(summary(.all) == "6 transactions, $985 spent")
        #expect(summary(.cameIn) == "1 transaction")
        #expect(Self.words.withoutLine(0, currency: "USD") == nil)
        #expect(Self.words.withoutLine(60, currency: "USD")?.text.hasPrefix("$60 more went out") == true)
    }

    /// One of a shop, given to the month's other one that isn't checked,
    /// and not to October's.
    @Test func alwaysDoingThisStaysInTheMonth() throws {
        var library = Self.library
        let market = try #require(kind("market")?.line)
        var edit = MonthLineEdit(market)
        #expect(!edit.isForAll && edit.phrase == "Mercato")
        edit.category = "bakery"
        edit.isForAll = true
        edit.apply(to: market, after: "2026-10-31", through: "2026-11-30", library: &library)
        let lines = library.lines(for: "conto")
        func category(_ id: BankLineID) -> CategoryID? { lines.first { $0.id == id }?.category }
        #expect(category("market") == "bakery" && category("again") == "bakery")
        #expect(category("october") == "groceries")
        #expect(TransactionWords.always(similar: 0, remembers: false) == nil)
        #expect(TransactionWords.always(similar: 2, remembers: false)?.hasPrefix("Changes 2 more") == true)
        #expect(TransactionWords.always(similar: 0, remembers: true) != nil)
    }

    /// Leaving one out of the budget, and a note on a payment that names a
    /// category.
    @Test func whatStaysWhenItChanges() throws {
        var library = Self.library
        let flight = try #require(kind("flight")?.line)
        var out = MonthLineEdit(flight)
        out.statementClass = .ignore
        out.apply(to: flight, after: "2026-10-31", through: "2026-11-30", library: &library)
        let left = Valuator(library: library).budgetMonth("2026-11", in: library)
        #expect(left.recordedSpent == 840)
        var mortgage = try #require(kind("mortgage")?.line)
        mortgage.category = "travel"
        var note = MonthLineEdit(mortgage)
        note.note = "the last one"
        let changed = note.changedLines(mortgage, after: nil, through: "2026-11-30", library: library)
        #expect(changed.first?.category == "travel" && changed.first?.note == "the last one")
    }
}
