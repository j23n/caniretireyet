import Foundation
import Model
import Testing
import TestSupport
import Tracker

/// What a budget month says about each of its lines (PROGRESS.md, "The
/// budget month"), in a made-up household.
struct BudgetLineTests {
    private static func line(_ date: CalendarDate, _ id: BankLineID, _ amount: Decimal, _ statementClass: StatementClass,
                             _ category: CategoryID? = nil, to other: AccountID? = nil, of account: AccountID = "conto",
                             removed: Bool? = nil, confirmed: Bool? = true) -> BankLine {
        BankLine(account: account, date: date, id: id, amount: amount, statementClass: statementClass,
                 otherAccount: other, category: category, removed: removed, confirmed: confirmed)
    }

    private static func month(_ lines: [BankLine]) -> BudgetMonth {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "dollars", name: "Dollars", kind: .cash, currency: "USD", opened: "2020-01-01"),
            Account(id: "tasse", name: "Tasse", kind: .taxPot, currency: .eur, opened: "2020-01-01"),
            Account(id: "mutuo", name: "Mutuo", kind: .mortgage, currency: .eur, opened: "2020-01-01"),
            Account(id: "carta", name: "Carta", kind: .creditCard, currency: .eur, opened: "2020-01-01"),
        ])
        lines.forEach { library.upsert($0) }
        return Valuator(library: library).budgetMonth("2026-11", in: library)
    }

    private static let november = month([
        line("2026-10-31", "before", -999, .spending, "travel"),
        line("2026-11-02", "mortgage", -780, .transfer, to: "mutuo"),
        line("2026-11-03", "shop", -100, .spending, "supermarket"),
        line("2026-11-03", "twice", -100, .spending, "supermarket", removed: true),
        line("2026-11-04", "lunch", -9, .spending, "lunches", of: "carta"),
        line("2026-11-05", "back", 20, .spending, "groceries"),
        line("2026-11-08", "what", -40, .spending, confirmed: nil),
        line("2026-11-09", "abroad", -30, .spending, "travel", of: "dollars"),
        line("2026-11-11", "save", -500, .transfer),
        line("2026-11-12", "pot", -200, .transfer, to: "tasse"),
        line("2026-11-13", "tax", -50, .tax),
        line("2026-11-19", "wedding", -300, .oneOff),
        line("2026-11-20", "gift", 1000, .oneOff),
        line("2026-11-21", "left-out", -5, .ignore),
        line("2026-11-27", "pay", 3000, .income),
        line("2026-12-01", "after", -7, .spending, "bakery"),
    ])

    private static func kind(_ id: BankLineID) -> BudgetLine.Kind? { november.lines.first { $0.line.id == id }?.kind }

    /// A split line is one line, and a list for one of its categories has
    /// only what it spent there.
    @Test func aSplitLine() throws {
        var drugstore = Self.line("2026-11-12", "drugstore", -23, .spending)
        drugstore.split(into: [.init(amount: -15, category: "shopping"), .init(amount: -8, category: "drugstore")])
        let month = Self.month([drugstore, Self.line("2026-11-13", "doctor", -40, .spending, "doctors")])
        #expect(month.spent == 63)
        #expect(month.spending.amount(of: "shopping") == 15 && month.spending.amount(of: "health") == 48)
        let whole = try #require(month.lines(.all).last)
        #expect(whole.kind == .spent("shopping") && whole.spent == 23 && whole.parts.count == 2 && !whole.isPart)
        #expect(month.lines(.category("health")).map(\.spent) == [40, 8])
        let part = try #require(month.lines(.category("health")).last)
        #expect(part.kind == .spent("drugstore") && part.amount == -8 && part.isPart)
        #expect(month.lines(.notSorted).isEmpty)
    }

    /// Dollars, split and converted: the parts add up to what the line spent.
    @Test func aSplitLineInAnotherCurrency() throws {
        var library = Library(accounts: [
            Account(id: "dollars", name: "Dollars", kind: .cash, currency: "USD", opened: "2020-01-01"),
        ])
        library.upsert(FXRecord(base: .eur, quote: "USD", date: "2026-11-01", rate: d("1.1398")))
        var line = Self.line("2026-11-12", "shop", -100, .spending, of: "dollars")
        line.split(into: [.init(amount: d("-66.67"), category: "shopping"),
                          .init(amount: d("-33.33"), category: "health")])
        library.upsert(line)
        let month = Valuator(library: library).budgetMonth("2026-11", in: library)
        #expect(month.spending.entries.count == 2)
        #expect(month.spending.sorted == month.recordedSpent)
    }

    @Test func eachLineSaysWhatItCountsAs() {
        #expect(Self.november.lines.map(\.line.id) == ["pay", "left-out", "gift", "wedding", "tax", "pot", "save",
                                                       "abroad", "what", "back", "lunch", "twice", "shop", "mortgage"])
        #expect(Self.kind("mortgage") == .spent("rent") && Self.kind("shop") == .spent("supermarket"))
        #expect(Self.kind("what") == .spent(nil) && Self.kind("wedding") == .spent(nil))
        #expect(Self.kind("save") == .moved(nil) && Self.kind("pot") == .tax && Self.kind("tax") == .tax)
        #expect(Self.kind("gift") == .oneOff && Self.kind("pay") == .cameIn && Self.kind("twice") == .removed)
        // The card has no month covered yet, and dollars no exchange rate.
        #expect(Self.kind("lunch") == .notCounted && Self.kind("abroad") == .notCounted)
        #expect(Self.kind("left-out") == .notCounted)
    }

    @Test func whatTheLinesSpentIsWhatTheMonthSpent() throws {
        #expect(Self.november.lines.reduce(0) { $0 + $1.spent } == Self.november.recordedSpent)
        #expect(Self.november.lines.first { $0.line.id == "back" }?.spent == -20)
        let library = try Fixtures.exampleLibrary()
        let month = Valuator(library: library).budgetMonth("2026-09", in: library)
        #expect(!month.lines.isEmpty)
        #expect(month.lines.reduce(0) { $0 + $1.spent } <= month.recordedSpent)
    }

    @Test func filters() {
        func ids(_ filter: BudgetLineFilter) -> [BankLineID] { Self.november.lines(filter).map(\.line.id) }
        #expect(ids(.all).count == 13 && !ids(.all).contains("twice"))
        #expect(ids(.toCheck) == ["what"])
        #expect(ids(.notSorted) == ["wedding", "what"])
        #expect(ids(.cameIn) == ["pay", "gift"])
        #expect(ids(.tax) == ["tax", "pot"] && ids(.moved) == ["save"])
        #expect(ids(.category("groceries")) == ["back", "shop"] && ids(.category("supermarket")) == ["shop"])
        #expect(ids(.notCounted) == ["left-out", "abroad", "lunch"] && ids(.removed) == ["twice"])
        #expect(Self.november.filters == [.all, .toCheck, .notSorted, .cameIn, .tax, .moved, .notCounted, .removed])
        #expect(Self.month([]).filters == [.all])
    }

    /// Once the card's statement covers the month, its lines count, and what
    /// was paid to it is a move.
    @Test func aCardThatCountsByItsLines() {
        let month = Self.month([
            Self.line("2026-10-05", "first", -10, .spending, "travel", of: "carta"),
            Self.line("2026-11-03", "shop", -100, .spending, "supermarket", of: "carta"),
            Self.line("2026-11-04", "refund", 30, .spending, "supermarket", of: "carta"),
            Self.line("2026-11-10", "received", 10, .transfer, to: "conto", of: "carta"),
            Self.line("2026-11-10", "paid", -10, .transfer, to: "carta"),
        ])
        func kind(_ id: BankLineID) -> BudgetLine.Kind? { month.lines.first { $0.line.id == id }?.kind }
        #expect(month.cardsByPayment.isEmpty)
        #expect(kind("paid") == .moved("carta") && kind("received") == .moved("conto"))
        #expect(kind("shop") == .spent("supermarket") && kind("refund") == .spent("supermarket"))
        #expect(month.lines.reduce(0) { $0 + $1.spent } == 70 && month.recordedSpent == 70)
    }

    @Test func aCardThatDoesntStillShowsWhatWasRemoved() {
        let month = Self.month([
            Self.line("2026-11-03", "shop", -100, .spending, "supermarket", of: "carta"),
            Self.line("2026-11-03", "twice", -100, .spending, "supermarket", of: "carta", removed: true),
            Self.line("2026-11-10", "paid", -10, .transfer, to: "carta"),
        ])
        #expect(month.cardsByPayment == ["carta"])
        #expect(month.lines(.removed).map(\.line.id) == ["twice"])
        #expect(month.lines(.notCounted).map(\.line.id) == ["shop"])
        #expect(month.lines(.notSorted).map(\.line.id) == ["paid"])
    }

    /// The balance fell by 60 more than the lines say.
    @Test func whatNoLineSays() {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
        ])
        library.upsert(Valuation(account: "conto", date: "2026-10-31", balance: 1000))
        library.upsert(Valuation(account: "conto", date: "2026-11-30", balance: 840))
        library.upsert(Self.line("2026-11-03", "shop", -60, .spending, "supermarket"))
        library.upsert(Self.line("2026-11-04", "what", -40, .spending))
        let month = Valuator(library: library).budgetMonth("2026-11", in: library)
        #expect(month.notSorted == 100 && month.spentWithoutLine == 60)
    }
}
