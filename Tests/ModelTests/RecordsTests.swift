import Foundation
import Testing
import TestSupport
@testable import Model

@Suite("Records")
struct RecordsTests {
    // MARK: Made-up files

    static let checking: AccountID = "checking"
    static let savings: AccountID = "savings"
    static let broker: AccountID = "broker"
    static let card: AccountID = "card"

    func records() -> Records {
        var records = Records()
        for (id, kind) in [(Self.checking, AccountKind.cash), (Self.savings, .savings), (Self.broker, .brokerage), (Self.card, .creditCard)] {
            records.accounts[id] = Account(id: id, name: id.rawValue, kind: kind, currency: .eur, opened: "2026-01-01")
        }
        return records
    }

    /// A line whose text makes its ID, as the importer's do.
    func line(_ account: AccountID, _ date: CalendarDate, _ amount: Decimal, _ text: String,
              _ statementClass: StatementClass? = nil, category: CategoryID? = nil, other: AccountID? = nil) -> BankLine {
        BankLine(account: account, date: date, id: .stable(account: account, date: date, amount: amount, text: text),
                 amount: amount, text: text, statementClass: statementClass ?? (amount > 0 ? .income : .spending),
                 otherAccount: other, category: category, source: .import)
    }

    /// A file of one account: the days it covers, the balance before its
    /// first line, and after its last one.
    func file(_ id: ImportID, _ account: AccountID, _ first: CalendarDate, _ last: CalendarDate, opening: Decimal? = nil,
              closing: Decimal? = nil, at: Int = 1, batch: ImportMark = "2026-04-01 batch", settled: Set<BankLineID> = [],
              _ lines: [BankLine]) -> ImportRecord {
        var values: [Valuation] = []
        if let opening { values.append(Valuation(account: account, date: first.adding(days: -1), balance: opening)) }
        if let closing { values.append(Valuation(account: account, date: last, balance: closing)) }
        return ImportRecord(id: id, batch: batch, addedAt: at, file: "\(id).csv",
                            covers: [CoveredDays(account: account, first: first, last: last)], lines: lines,
                            settled: settled, values: values)
    }

    func january(at: Int = 1, batch: ImportMark = "2026-04-01 batch") -> ImportRecord {
        file("january", Self.checking, "2026-01-05", "2026-01-31", opening: 1000, closing: 2300, at: at, batch: batch, [
            line(Self.checking, "2026-01-05", -200, "Groceries"), line(Self.checking, "2026-01-27", 1500, "Pay"),
        ])
    }

    func value(_ library: Library, _ account: AccountID, _ date: CalendarDate) -> Valuation? {
        library.valuations(for: account).first { $0.date == date }
    }

    // MARK: Files

    @Test("One file gives the balances before and after it, and the month's money in and out")
    func oneFile() {
        var records = records()
        records.add([january()])
        let library = records.library()
        #expect(library.valuations(for: Self.checking).map(\.date) == ["2026-01-04", "2026-01-31"])
        #expect(value(library, Self.checking, "2026-01-04")?.balance == 1000)
        #expect(value(library, Self.checking, "2026-01-04")?.betweenCheckIns == true)
        #expect(value(library, Self.checking, "2026-01-31")?.moneyIn == 1500)
        #expect(value(library, Self.checking, "2026-01-31")?.moneyOut == 200)
        #expect(value(library, Self.checking, "2026-01-31")?.betweenCheckIns == false)
        #expect(library.lines(for: Self.checking).allSatisfy { $0.importMark == "2026-04-01 batch" })
    }

    @Test("A file over several months gives a balance at the end of each")
    func monthEnds() {
        var records = records()
        records.add([file("quarter", Self.checking, "2026-01-10", "2026-03-13", closing: 1000, [
            line(Self.checking, "2026-01-10", -100, "A"), line(Self.checking, "2026-02-10", -50, "B"),
            line(Self.checking, "2026-03-13", -25, "C"),
        ])])
        let values = records.library().valuations(for: Self.checking)
        #expect(values.map(\.date) == ["2026-01-09", "2026-01-31", "2026-02-28", "2026-03-13"])
        #expect(values.map(\.balance) == [1175, 1075, 1025, 1000])
        #expect(values.map(\.moneyOut) == [nil, 100, 50, 25])
        #expect(values.last?.betweenCheckIns == true)
    }

    @Test("An account opens before its first file, whatever it said")
    func opensEarlier() {
        var records = records()
        records.accounts[Self.checking]?.opened = "2026-03-01"
        records.add([january()])
        #expect(records.accounts[Self.checking]?.opened == "2026-01-04")
    }

    @Test("Files in any order lead to the same library")
    func anyOrder() {
        let february = file("february", Self.checking, "2026-02-03", "2026-02-20", opening: 2300, closing: 2250, at: 2, [
            line(Self.checking, "2026-02-03", -50, "Shoes"),
        ])
        var one = records(), other = records()
        one.add([january()])
        one.add([february])
        other.add([february])
        other.add([january()])
        #expect(one == other)
        #expect(one.library() == other.library())
        #expect(one.reading().gaps.isEmpty)
        #expect(one.coverage(of: Self.checking).map(\.first) == ["2026-01-05", "2026-02-03"])
    }

    @Test("A transaction in two files counts once, and stays while one of them does")
    func overlap() {
        var records = records()
        let both = file("both", Self.checking, "2026-01-20", "2026-02-10", closing: 2290, at: 2, batch: "2026-04-02 later", [
            line(Self.checking, "2026-01-27", 1500, "Pay"), line(Self.checking, "2026-02-10", -10, "Coffee"),
        ])
        records.add([january(), both])
        #expect(records.library().lines(for: Self.checking).count == 3)
        #expect(records.reading().gaps.isEmpty)
        records.removeBatch("2026-04-01 batch")
        #expect(records.library().lines(for: Self.checking).map(\.text) == ["Pay", "Coffee"])
        records.removeBatch("2026-04-02 later")
        #expect(records.library().valuations(for: Self.checking).isEmpty)
    }

    @Test("A file made during its last day agrees with a later file that has the rest of it")
    func partialDay() {
        var records = records()
        let morning = line(Self.checking, "2026-02-10", -10, "Coffee")
        records.add([
            file("morning", Self.checking, "2026-02-03", "2026-02-10", closing: 90, at: 1, [
                line(Self.checking, "2026-02-03", -5, "Bus"), morning,
            ]),
            file("later", Self.checking, "2026-02-10", "2026-02-20", closing: 30, at: 2, [
                morning, line(Self.checking, "2026-02-10", -40, "Dinner"), line(Self.checking, "2026-02-20", -20, "Books"),
            ]),
        ])
        let reading = records.reading()
        #expect(reading.gaps.isEmpty)
        #expect(reading.library.valuations(for: Self.checking).first?.balance == 105)
        #expect(reading.library.valuations(for: Self.checking).last?.balance == 30)
    }

    // MARK: One payment or two

    /// Two files that write one payment differently, two days apart.
    func writtenTwice(closing: Decimal) -> [ImportRecord] {
        [
            file("csv", Self.checking, "2026-02-01", "2026-02-20", opening: 100, at: 1, [
                line(Self.checking, "2026-02-01", -10, "Bus"), line(Self.checking, "2026-02-10", -30, "CAFE ROMA"),
            ]),
            file("other", Self.checking, "2026-02-05", "2026-02-25", closing: closing, at: 2, [
                line(Self.checking, "2026-02-12", -30, "Cafe Roma, Milano"), line(Self.checking, "2026-02-25", -5, "Gum"),
            ]),
        ]
    }

    @Test("A payment that two files write differently counts once, without asking")
    func samePayment() throws {
        var records = records()
        records.add(writtenTwice(closing: 55))
        let reading = records.reading()
        #expect(reading.library.lines(for: Self.checking).map(\.text) == ["Bus", "CAFE ROMA", "Gum"])
        #expect(reading.repeatedPayments.isEmpty)
        #expect(reading.gaps.isEmpty)
        // What you say about it holds for both.
        let other = try #require(records.imports["other"]?.lines.first)
        var choice = LineChoice()
        choice.category = "restaurants"
        records.choices[other.key] = choice
        #expect(records.library().lines(for: Self.checking)[1].category == "restaurants")
        // And with the first file gone, the other one's counts.
        records.removeImport("csv")
        #expect(records.library().lines(for: Self.checking).map(\.text) == ["Cafe Roma, Milano", "Gum"])
    }

    @Test("When the balances say there were two, it asks, and both answers hold")
    func twoPayments() throws {
        var records = records()
        records.add(writtenTwice(closing: 25))
        let pair = try #require(records.reading().repeatedPayments.first)
        #expect(pair.countsOnce)
        #expect(records.reading().gaps.isEmpty)
        records.answer(pair, .twoPayments)
        #expect(records.library().lines(for: Self.checking).count == 4)
        #expect(records.reading().repeatedPayments.isEmpty)
        #expect(records.reading().gaps.isEmpty)
        records.answer(pair, .onePayment)
        #expect(records.library().lines(for: Self.checking).count == 3)
        #expect(records.reading().repeatedPayments.isEmpty)
    }

    @Test("A payment you typed that a later file has is asked about, and counts once when you say so")
    func typedPayment() throws {
        var records = records()
        records.add([january()])
        var typed = line(Self.checking, "2026-02-02", -50, "Shoes", category: "clothes")
        typed.source = .manual
        records.typedLines[typed.key] = typed
        records.add([file("february", Self.checking, "2026-02-01", "2026-02-20", opening: 2300, closing: 2250, at: 2, [
            line(Self.checking, "2026-02-03", -50, "SHOE SHOP"),
        ])])
        let pair = try #require(records.reading().repeatedPayments.first)
        #expect(pair.kept.text == "SHOE SHOP" && pair.other.key == typed.key)
        records.answer(pair, .onePayment)
        let reading = records.reading()
        #expect(reading.repeatedPayments.isEmpty && reading.gaps.isEmpty)
        #expect(reading.library.lines(for: Self.checking).map(\.text) == ["Groceries", "Pay", "SHOE SHOP"])
        #expect(reading.library.lines(for: Self.checking).last?.category == "clothes")

        // What you say about it later adds to that.
        var after = reading.library
        var line = try #require(after.lines(for: Self.checking).last)
        line.note = "Boots"
        after.upsert(line)
        records.record(after, over: reading.library)
        #expect(records.library() == after)
    }

    @Test("Two equal payments in one file are two")
    func neverInsideOneFile() {
        var records = records()
        records.add([file("csv", Self.checking, "2026-02-01", "2026-02-20", opening: 100, closing: 80, [
            line(Self.checking, "2026-02-01", -10, "Bus A"), line(Self.checking, "2026-02-02", -10, "Bus B"),
        ])])
        #expect(records.library().lines(for: Self.checking).count == 2)
    }

    // MARK: Gaps

    func march(opening: Decimal = 1900) -> ImportRecord {
        file("march", Self.checking, "2026-03-02", "2026-03-31", opening: opening, closing: opening - 100, at: 3, [
            line(Self.checking, "2026-03-02", -100, "Rent"),
        ])
    }

    @Test("Days between files are only missing when the balances disagree")
    func gap() throws {
        var records = records()
        records.add([january(), march(opening: 2300)])
        #expect(records.reading().gaps.isEmpty)
        records.add([march()])
        let gap = try #require(records.reading().gaps.first)
        #expect(gap.difference == -400)
        #expect(gap.from == "2026-01-31" && gap.through == "2026-03-01")
        #expect(value(records.library(), Self.checking, "2026-03-01")?.moneyOut == nil)
        records.answer(gap, .spent)
        #expect(records.reading().gaps.first?.answer == .spent)
        #expect(value(records.library(), Self.checking, "2026-03-01")?.moneyOut == 400)
        #expect(value(records.library(), Self.checking, "2026-03-31")?.moneyOut == 100)
    }

    @Test("A file that fills the gap takes its answer's place")
    func filledGap() throws {
        var records = records()
        records.add([january(), march()])
        records.answer(try #require(records.reading().gaps.first), .spent)
        records.add([file("february", Self.checking, "2026-02-03", "2026-02-20", at: 4, [
            line(Self.checking, "2026-02-03", -400, "Flight"),
        ])])
        let reading = records.reading()
        #expect(reading.gaps.isEmpty)
        let spent = reading.library.valuations(for: Self.checking).reduce(Decimal(0)) { $0 + ($1.moneyOut ?? 0) }
        #expect(spent == Decimal(700))
    }

    @Test("Without balances, only a break longer than the account is ever quiet is a gap")
    func quietAccount() {
        var records = records()
        let first = file("a", Self.savings, "2026-01-01", "2026-01-31", [
            line(Self.savings, "2026-01-01", 10, "A"), line(Self.savings, "2026-01-31", 10, "B"),
        ])
        records.add([first, file("b", Self.savings, "2026-02-25", "2026-03-10", [line(Self.savings, "2026-02-25", 10, "C")])])
        #expect(records.reading().gaps.isEmpty)
        records.removeImport("b")
        records.add([file("c", Self.savings, "2026-04-20", "2026-04-20", [line(Self.savings, "2026-04-20", 10, "C")])])
        var gap = Gap(account: Self.savings, from: "2026-01-31", through: "2026-04-19")
        #expect(records.reading().gaps == [gap])
        records.answer(gap, .moved)
        gap.answer = .moved
        #expect(records.reading().gaps == [gap])
    }

    // MARK: Typed

    @Test("A balance typed for a file without one gives the days around it, and can be taken back")
    func typedBalance() {
        var records = records()
        records.add([file("plain", Self.checking, "2026-01-05", "2026-01-31", [line(Self.checking, "2026-01-05", -200, "Groceries")])])
        #expect(records.library().valuations(for: Self.checking).isEmpty)
        records.type(800, of: Self.checking, on: "2026-01-31", batch: "2026-02-01 typed")
        #expect(records.library().valuations(for: Self.checking).map(\.balance) == [1000, 800])
        #expect(value(records.library(), Self.checking, "2026-01-31")?.moneyOut == 200)
        records.removeBatch("2026-02-01 typed")
        #expect(records.library().valuations(for: Self.checking).isEmpty)
    }

    // MARK: Balances you set

    /// January's file without balances, and what was in the account before it.
    func plainJanuary() -> Records {
        var records = records()
        records.add([file("plain", Self.checking, "2026-01-05", "2026-01-31", [
            line(Self.checking, "2026-01-05", -200, "Groceries"), line(Self.checking, "2026-01-27", 1500, "Pay"),
        ])])
        records.setBalance(1000, of: Self.checking, on: "2026-01-04")
        return records
    }

    func correction(_ records: Records) -> BankLine? {
        records.library().lines(for: Self.checking).first(where: \.isCorrection)
    }

    @Test("A balance set where the transactions lead elsewhere adds what they're off by, and counts it in nothing")
    func setBalance() throws {
        var records = plainJanuary()
        #expect(correction(records) == nil)
        #expect(records.workedOutBalance(of: Self.checking, on: "2026-02-10").amount == 2300)
        records.setBalance(2260, of: Self.checking, on: "2026-02-10")
        let reading = records.reading()
        #expect(reading.gaps.isEmpty)
        #expect(correction(records)?.amount == -40 && correction(records)?.date == "2026-02-10")
        // January keeps its own end, and its money in and out.
        #expect(reading.library.valuations(for: Self.checking).map(\.balance) == [1000, 2300, 2260])
        #expect(value(reading.library, Self.checking, "2026-01-31")?.moneyOut == 200)
        #expect(value(reading.library, Self.checking, "2026-02-10")?.moneyIn == 0)
        #expect(value(reading.library, Self.checking, "2026-02-10")?.moneyOut == 0)
        // Without the one that's set, to set it again.
        #expect(records.workedOutBalance(of: Self.checking, on: "2026-02-10").amount == 2300)
        #expect(try JSONDecoder().decode(Records.self, from: JSONEncoder().encode(records)) == records)
    }

    @Test("A balance set on a file's last day settles a file that doesn't add up")
    func setBalanceOfFile() {
        var records = records()
        records.add([file("off", Self.checking, "2026-01-05", "2026-01-31", opening: 1000, closing: 2260, [
            line(Self.checking, "2026-01-05", -200, "Groceries"), line(Self.checking, "2026-01-27", 1500, "Pay"),
        ])])
        #expect(records.reading().gaps.map(\.difference) == [-40])
        records.setBalance(2260, of: Self.checking, on: "2026-01-31")
        #expect(records.reading().gaps.isEmpty)
        #expect(correction(records)?.amount == -40)
        // The next file goes on from there.
        records.add([file("february", Self.checking, "2026-02-01", "2026-02-28", opening: 2260, closing: 2250, at: 2, [
            line(Self.checking, "2026-02-03", -10, "Coffee"),
        ])])
        #expect(records.reading().gaps.isEmpty)
        #expect(correction(records)?.amount == -40)
        #expect(records.library().valuations(for: Self.checking).last?.balance == 2250)
    }

    @Test("A balance set where none is known before is what the others are counted from")
    func setFirstBalance() {
        var records = records()
        records.add([file("closing", Self.checking, "2026-01-05", "2026-01-31", closing: 2300, [
            line(Self.checking, "2026-01-05", -200, "Groceries"), line(Self.checking, "2026-01-27", 1500, "Pay"),
        ])])
        let worked = records.workedOutBalance(of: Self.checking, on: "2026-01-31")
        #expect(worked.amount == 2300 && !worked.hasEarlier)
        records.setBalance(2260, of: Self.checking, on: "2026-01-31")
        #expect(correction(records) == nil)
        #expect(records.reading().gaps.isEmpty)
        #expect(records.library().valuations(for: Self.checking).map(\.balance) == [960, 2260])
        #expect(records.workedOutBalance(of: Self.checking, on: "2026-02-10").hasEarlier)
    }

    @Test("Files added later take the place of a correction, as far as they explain it")
    func correctionShrinks() {
        var records = plainJanuary()
        records.setBalance(2200, of: Self.checking, on: "2026-02-10")
        #expect(correction(records)?.amount == -100)
        records.add([file("more", Self.checking, "2026-02-01", "2026-02-20", at: 2, [
            line(Self.checking, "2026-02-03", -70, "Shoes"), line(Self.checking, "2026-02-15", -5, "Gum"),
        ])])
        #expect(correction(records)?.amount == -30)
        #expect(records.library().valuations(for: Self.checking).last?.balance == 2195)

        // Files that add up on both sides of the day need no correction.
        records.add([january(at: 3), file("bank", Self.checking, "2026-02-01", "2026-02-20", closing: 2225, at: 4, [])])
        #expect(records.workedOutBalance(of: Self.checking, on: "2026-02-10").addsUp)
        #expect(correction(records) == nil)
        #expect(records.library().valuations(for: Self.checking).last?.balance == 2225)
        #expect(records.reading().gaps.isEmpty)
    }

    @Test("What was paid later on the day a balance was set isn't a correction")
    func laterThatDay() {
        var records = plainJanuary()
        records.setBalance(2290, of: Self.checking, on: "2026-02-10", batch: "2026-02-10 set")
        #expect(correction(records)?.amount == -10)
        records.add([file("more", Self.checking, "2026-02-01", "2026-02-20", at: 2, batch: "2026-02-21 later", [
            line(Self.checking, "2026-02-10", -10, "Coffee"), line(Self.checking, "2026-02-10", -60, "Dinner"),
        ])])
        #expect(correction(records) == nil)
        #expect(value(records.library(), Self.checking, "2026-02-20")?.balance == 2230)
    }

    @Test("What you say about a correction stays, and removing it takes the balance back")
    func sortedCorrection() throws {
        var records = plainJanuary()
        records.setBalance(2260, of: Self.checking, on: "2026-02-10")
        let before = records.library()
        var after = before
        var line = try #require(correction(records))
        line.statementClass = .spending
        line.category = "groceries"
        after.upsert(line)
        records.record(after, over: before)
        #expect(correction(records)?.category == "groceries")
        #expect(value(records.library(), Self.checking, "2026-02-10")?.moneyOut == 40)
        #expect(records.typedValues.values.count(where: \.isCorrection) == 2)

        let sorted = records.library()
        after = sorted
        line.removed = true
        after.upsert(line)
        var removed = records
        removed.record(after, over: sorted)
        #expect(correction(removed) == nil)
        #expect(removed.library().valuations(for: Self.checking).last?.date == "2026-01-31")

        after = sorted
        after.removeValuation(ValuationKey(account: Self.checking, date: "2026-02-10"))
        records.record(after, over: sorted)
        #expect(correction(records) == nil)
        #expect(records.typedValues.values.allSatisfy { !$0.isHidden })
        // Set again, it starts without what was said about it.
        records.setBalance(2260, of: Self.checking, on: "2026-02-10")
        #expect(correction(records)?.category == nil && correction(records)?.statementClass == .ignore)
    }

    @Test("A file's balance that was deleted stays deleted after a balance set in its place is removed")
    func setOverDeleted() {
        var records = records()
        records.add([january()])
        let before = records.library()
        var after = before
        after.removeValuation(ValuationKey(account: Self.checking, date: "2026-01-31"))
        records.record(after, over: before)
        let deleted = records
        let worked = records.workedOutBalance(of: Self.checking, on: "2026-01-31")
        records.setBalance(2260, of: Self.checking, on: "2026-01-31")
        #expect(value(records.library(), Self.checking, "2026-01-31")?.balance == 2260)
        #expect(records.workedOutBalance(of: Self.checking, on: "2026-01-31") == worked)
        records.removeBalance(of: Self.checking, on: "2026-01-31")
        #expect(records == deleted)
    }

    @Test("What was paid in makes the rest of a typed value interest, or what markets did")
    func paidIn() {
        var records = records()
        records.accounts["pension"] = Account(id: "pension", name: "Pension", kind: .pensionFund, currency: .eur, opened: "2026-01-01")
        for account in [Self.savings, "pension"] {
            records.type(1000, of: account, on: "2026-01-31")
            records.type(1130, of: account, on: "2026-02-28", paidIn: 100)
        }
        let library = records.library()
        #expect(value(library, Self.savings, "2026-02-28")?.interest == 30)
        #expect(value(library, "pension", "2026-02-28")?.saved == 100)
        records.type(1140, of: Self.savings, on: "2026-02-28", paidIn: 120)
        #expect(value(records.library(), Self.savings, "2026-02-28")?.interest == 20)
    }

    @Test("A file whose account isn't known counts in nothing")
    func unfiled() {
        var records = records()
        var unfiled = january()
        unfiled.unfiled = UnfiledContents(first: "2026-01-05", last: "2026-01-31", count: 2)
        records.add([unfiled])
        #expect(records.library().months.isEmpty)
        #expect(records.imports().count == 1)
    }

    // MARK: Transfers

    @Test("A transfer is found once the other account's file is there")
    func transfers() throws {
        var records = records()
        records.add([file("checking", Self.checking, "2026-01-05", "2026-01-31", opening: 1000, closing: 500, [
            line(Self.checking, "2026-01-30", -500, "To Anna"),
        ])])
        #expect(value(records.library(), Self.checking, "2026-01-31")?.moneyOut == 500)
        records.add([file("savings", Self.savings, "2026-01-20", "2026-02-10", opening: 0, closing: 500, at: 2, [
            line(Self.savings, "2026-02-01", 500, "From Anna"),
        ])])
        let library = records.library()
        #expect(library.lines(for: Self.checking).first?.statementClass == .transfer)
        #expect(library.lines(for: Self.checking).first?.otherAccount == Self.savings)
        #expect(library.lines(for: Self.savings).first?.otherAccount == Self.checking)
        #expect(value(library, Self.checking, "2026-01-31")?.moneyOut == 0)

        // Confirmed on one side or both, it stays one.
        var before = library
        for account in [Self.checking, Self.savings] {
            var after = before
            var confirmed = try #require(after.lines(for: account).first)
            confirmed.confirmed = true
            after.upsert(confirmed)
            records.record(after, over: before)
            #expect(records.library() == after)
            before = after
        }
    }

    @Test("A deposit that you deleted from a file hides and matches nothing")
    func deletedDeposit() {
        var records = records()
        let deposit = Trade(account: Self.broker, date: "2026-01-29", type: .deposit, amount: 200)
        records.add([
            ImportRecord(id: "trades", batch: "2026-04-01 batch",
                         covers: [CoveredDays(account: Self.broker, first: "2026-01-02", last: "2026-01-31")], trades: [deposit]),
            file("checking", Self.checking, "2026-01-05", "2026-01-31", closing: 500, [line(Self.checking, "2026-01-30", -200, "Broker")]),
        ])
        #expect(records.library().lines(for: Self.checking).first?.otherAccount == Self.broker)
        records.tradeChanges[deposit.key] = TradeChange(nil)
        #expect(records.library().lines(for: Self.checking).first?.otherAccount == nil)
        let typed = Trade(account: Self.broker, date: "2026-01-30", type: .deposit, amount: 200, source: .manual)
        records.typedTrades[typed.key] = typed
        #expect(records.library().trades(for: Self.broker) == [typed])
    }

    @Test("What you said, or the importer is sure of, is never a transfer found later")
    func settledLines() throws {
        let out = line(Self.checking, "2026-01-30", -500, "To Anna")
        let savings = file("savings", Self.savings, "2026-01-20", "2026-02-10", opening: 0, closing: 500, at: 2, [
            line(Self.savings, "2026-02-01", 500, "From Anna"),
        ])
        var records = records()
        records.add([file("checking", Self.checking, "2026-01-05", "2026-01-31", closing: 500, settled: [out.id], [out]), savings])
        #expect(records.library().line(out.key)?.statementClass == .spending)
        records.add([file("checking", Self.checking, "2026-01-05", "2026-01-31", closing: 500, [out])])
        #expect(records.library().line(out.key)?.statementClass == .transfer)
        var choice = LineChoice()
        choice.category = "gifts"
        records.choices[out.key] = choice
        #expect(records.library().line(out.key)?.statementClass == .spending)
    }

    @Test("Paying a card is money out of the bank, and a transfer on the card")
    func cardPayment() {
        var records = records()
        records.add([
            file("checking", Self.checking, "2026-01-05", "2026-01-31", closing: 500, [line(Self.checking, "2026-01-30", -80, "Card")]),
            file("card", Self.card, "2026-01-02", "2026-01-31", closing: 0, [
                line(Self.card, "2026-01-02", -80, "Shoes"), line(Self.card, "2026-01-31", 80, "Payment", .transfer),
            ]),
        ])
        let library = records.library()
        #expect(library.lines(for: Self.checking).first?.statementClass == .spending)
        #expect(library.lines(for: Self.checking).first?.otherAccount == Self.card)
        #expect(library.lines(for: Self.card).map(\.statementClass) == [.spending, .transfer])
    }

    @Test("Money sent to an account whose files end before it is on its way, until they have it")
    func onItsWay() {
        var records = records()
        records.add([
            file("checking", Self.checking, "2026-01-05", "2026-02-10", closing: 500, [
                line(Self.checking, "2026-02-05", -300, "Savings", .transfer, other: Self.savings),
                line(Self.checking, "2026-02-10", -200, "Broker", .transfer, other: Self.broker),
            ]),
            file("savings", Self.savings, "2026-01-02", "2026-01-31", closing: 700, [line(Self.savings, "2026-01-02", 1, "Interest", .interest)]),
        ])
        let reading = records.reading()
        #expect(reading.onItsWay(to: Self.savings).map(\.amount) == [300])
        #expect(value(reading.library, Self.savings, "2026-02-05")?.balance == 1000)
        #expect(reading.library.trades(for: Self.broker).map(\.amount) == [200])
        // A change elsewhere doesn't save what's only on its way.
        var edited = reading.library
        edited.settings.baseCurrency = .usd
        var after = records
        after.record(edited, over: reading.library)
        #expect(after.typedValues.isEmpty && after.typedTrades.isEmpty)

        records.add([
            file("savings 2", Self.savings, "2026-02-01", "2026-02-28", closing: 1000, at: 2, [
                line(Self.savings, "2026-02-06", 300, "From checking"),
            ]),
            ImportRecord(id: "trades", batch: "2026-04-01 batch", addedAt: 2,
                         covers: [CoveredDays(account: Self.broker, first: "2026-02-11", last: "2026-02-28")],
                         trades: [Trade(account: Self.broker, date: "2026-02-11", type: .deposit, amount: 200)]),
        ])
        let arrived = records.reading()
        #expect(arrived.onItsWay.isEmpty)
        #expect(arrived.library.trades(for: Self.broker).count == 1)
        #expect(value(arrived.library, Self.savings, "2026-02-28")?.balance == 1000)
    }

    // MARK: Changes made to the library

    @Test("What the screens change comes back from the records")
    func edits() throws {
        var records = records()
        records.add([january()])
        let before = records.library()
        var after = before
        var groceries = try #require(after.lines(for: Self.checking).first)
        groceries.category = "groceries"
        groceries.confirmed = true
        after.upsert(groceries)
        let typed = Trade(account: Self.broker, date: "2026-01-15", type: .deposit, amount: 50, source: .manual)
        after.upsert(typed)
        after.upsert(PriceRecord(instrument: "vwce", date: "2026-01-31", price: 120, currency: .eur, source: .yahoo))
        after.accounts[Self.checking]?.name = "Main"
        records.record(after, over: before)
        #expect(records.choices.count == 1)
        #expect(records.library() == after)

        // Taken back, one by one.
        let changed = records.library()
        var back = changed
        back.removeTradeRecord(typed.key)
        groceries.removed = true
        back.upsert(groceries)
        records.record(back, over: changed)
        #expect(records.typedTrades.isEmpty)
        #expect(records.library().line(groceries.key)?.isRemoved == true)
        #expect(records.library().lines(for: Self.checking).count == 2)
    }

    @Test("A statement that a screen imported itself becomes an import that can be undone")
    func importedByAScreen() {
        var records = records()
        records.add([january()])
        let before = records.library()
        var after = before
        let mark: ImportMark = "2026-03-01 k3f9q2ab MacBook"
        var february = line(Self.checking, "2026-02-03", -50, "Shoes")
        february.importMark = mark
        after.upsert(february)
        after.upsert(Valuation(account: Self.checking, date: "2026-02-28", balance: 2250, moneyIn: 0, moneyOut: 50, source: .import))
        records.record(after, over: before)
        #expect(records.imports.count == 2)
        #expect(records.typedValues.isEmpty)
        #expect(value(records.library(), Self.checking, "2026-02-28")?.moneyOut == 50)
        records.removeBatch(mark)
        #expect(records.library() == before)
    }

    @Test("A value that was deleted stays away")
    func deletedValue() {
        var records = records()
        records.add([january()])
        let before = records.library()
        var after = before
        after.removeValuation(ValuationKey(account: Self.checking, date: "2026-01-04"))
        records.record(after, over: before)
        #expect(records.library().valuations(for: Self.checking).map(\.date) == ["2026-01-31"])

        // Also one that was worked out.
        records.add([file("quarter", Self.checking, "2026-02-01", "2026-04-13", closing: 2000, at: 2, [
            line(Self.checking, "2026-02-10", -200, "B"), line(Self.checking, "2026-04-13", -100, "C"),
        ])])
        let whole = records.library()
        after = whole
        after.removeValuation(ValuationKey(account: Self.checking, date: "2026-02-28"))
        records.record(after, over: whole)
        #expect(records.library().valuations(for: Self.checking).map(\.date) == ["2026-01-31", "2026-03-31", "2026-04-13"])
        #expect(value(records.library(), Self.checking, "2026-03-31")?.moneyOut == 200)
    }

    // MARK: An earlier version's library

    @Test("A converted library has everything it had", arguments: [false, true])
    func converted(isUS: Bool) throws {
        let old = try isUS ? Fixtures.usExampleLibrary() : Fixtures.exampleLibrary()
        let records = Records(converting: old)
        let new = records.library()
        #expect(new.settings == old.settings && new.accounts == old.accounts && new.instruments == old.instruments)
        #expect(new.plans == old.plans && new.projections == old.projections && new.importProfiles == old.importProfiles)
        #expect(new.allLines == old.allLines)
        #expect(new.allTrades == old.allTrades)
        for month in old.months.keys {
            #expect(new.months[month]?.prices == old.months[month]?.prices)
            #expect(new.months[month]?.fx == old.months[month]?.fx)
            #expect(new.months[month]?.indices == old.months[month]?.indices)
        }
        for account in old.accounts.keys {
            let before = old.valuations(for: account), after = new.valuations(for: account)
            for value in before {
                let same = after.first { $0.date == value.date }
                #expect(same?.withoutMoney == value.withoutMoney)
            }
            for field in [\Valuation.moneyIn, \.moneyOut, \.oneOff, \.tax, \.interest] {
                #expect(before.reduce(Decimal(0)) { $0 + ($1[keyPath: field] ?? 0) }
                    == after.reduce(Decimal(0)) { $0 + ($1[keyPath: field] ?? 0) }, "\(account)")
            }
        }
        #expect(records.reading().gaps.isEmpty && records.reading().repeatedPayments.isEmpty)
    }

    @Test("The records come back from their file")
    func coding() throws {
        var records = Records(converting: try Fixtures.exampleLibrary())
        for (id, account) in self.records().accounts { records.accounts[id] = account }
        records.add(writtenTwice(closing: 25) + [january(), march()])
        for pair in records.reading().repeatedPayments { records.answer(pair, .twoPayments) }
        for gap in records.reading().gaps { records.answer(gap, .spent) }
        records.type(10, of: Self.savings, on: "2026-01-31", paidIn: 5)
        records.tradeChanges[TradeKey(account: Self.broker, date: "2026-01-01", id: "x")] = TradeChange(nil)
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let data = try encoder.encode(records)
        let back = try JSONDecoder().decode(Records.self, from: data)
        #expect(back == records)
        #expect(try encoder.encode(back) == data)
    }

    // MARK: Changes

    @Test("Undoing a change leaves what changed again since, and making it again keeps the rest")
    func changes() {
        var before = Records()
        before.accounts["a"] = Account(id: "a", name: "A", kind: .cash, currency: .eur, opened: "2026-01-01")
        before.accounts["b"] = Account(id: "b", name: "B", kind: .cash, currency: .eur, opened: "2026-01-01")
        var after = before
        after.accounts["a"]?.name = "First"
        after.accounts["b"] = nil
        after.settings.taxResidence = "IT"
        let changes = RecordChanges(from: before, to: after)
        #expect(!changes.isEmpty && RecordChanges(from: after, to: after).isEmpty)

        var later = after
        later.accounts["a"]?.name = "Mine"
        later.undo(changes)
        #expect(later.accounts["a"]?.name == "Mine" && later.accounts["b"] == before.accounts["b"])
        #expect(later.settings == before.settings)

        var other = before
        other.accounts["c"] = Account(id: "c", name: "C", kind: .cash, currency: .eur, opened: "2026-01-01")
        other.apply(changes)
        #expect(other.accounts.keys.sorted() == ["a", "c"] && other.accounts["a"]?.name == "First")
    }
}
