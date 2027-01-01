import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Paying in cash and counting what's left (UI.md, "Paid in cash" and
/// "Counting your cash").
struct CashTests {
    private let today: CalendarDate = "2026-11-15"
    private let english = Locale(identifier: "en_US")

    /// A wallet with 100 € since September and 15 € at the end of October;
    /// then 120 € from the machine.
    private func library() -> Library {
        var library = Library(accounts: [
            Account(id: "conto", name: "Conto", kind: .cash, currency: .eur, opened: "2020-01-01"),
            Account(id: "wallet", name: "Wallet", kind: .wallet, currency: .eur, opened: "2026-09-30", values: .typed),
        ])
        library.upsert(Valuation(account: "wallet", date: "2026-09-30", balance: 100, source: .manual))
        library.upsert(Valuation(account: "wallet", date: "2026-10-31", balance: 15, source: .manual))
        library.save([
            BankLine(account: "conto", date: "2026-11-03", id: "machine", amount: -120, statementClass: .transfer,
                     otherAccount: "wallet", confirmed: true),
        ])
        return library
    }

    /// The same, with October's cash sorted: half groceries, three tenths
    /// eating out, the rest shopping.
    private func sorted() -> Library {
        var library = library()
        library.save([("groceries", 40), ("eating-out", 24), ("shopping", 16)].map { category, amount in
            BankLine(account: "wallet", date: "2026-10-20", id: BankLineID(rawValue: category),
                     amount: Decimal(-amount), statementClass: .spending, category: CategoryID(rawValue: category),
                     confirmed: true, source: .manual)
        })
        return library
    }

    private func amounts(_ count: CashCount) -> [CategoryID: Decimal] {
        Dictionary(uniqueKeysWithValues: count.parts.map { ($0.category, $0.amount) })
    }

    // MARK: Paying

    @Test func theKeys() {
        var pad = CashPad()
        #expect(pad.amount == 0)
        #expect(pad.text(locale: english) == "0")
        for key in [CashPad.Key.digit(0), .digit(1), .digit(2), .separator, .separator, .digit(5)] { pad.press(key) }
        #expect(pad.text(locale: english) == "12.5")
        #expect(pad.text(locale: Locale(identifier: "de_DE")) == "12,5")
        #expect(pad.amount == Decimal(string: "12.5"))
        pad.press(.digit(0))
        pad.press(.digit(9))
        #expect(pad.text(locale: english) == "12.50")
        for _ in 1...3 { pad.press(.delete) }
        #expect(pad.text(locale: english) == "12")
        for _ in 1...3 { pad.press(.delete) }
        #expect(pad == CashPad())
    }

    @Test func payingAndTakingItBack() throws {
        let before = library()
        var library = before
        let payment = CashPayment(12, for: "groceries", from: "wallet", on: today, today: today, library: &library)
        let line = try #require(library.line(payment.line.key))
        #expect(line.amount == -12)
        #expect(line.spendingCategory == "groceries")
        #expect(library.expectedBalance(ofWallet: "wallet", on: today) == 123)
        #expect(payment.canUndo(in: library))
        payment.undo(in: &library)
        #expect(library.expectedBalance(ofWallet: "wallet", on: today) == 135)
        #expect(library.lines(for: "wallet").isEmpty)
        #expect(!payment.canUndo(in: library))
    }

    /// The count is of the end of the day, so what's paid after it on the
    /// same day comes off it.
    @Test func payingOnTheDayItWasCounted() {
        var library = library()
        library.upsert(Valuation(account: "wallet", date: today, balance: 50, source: .manual))
        let payment = CashPayment(12, for: "groceries", from: "wallet", on: today, today: today, library: &library)
        #expect(library.valuations(for: "wallet").last?.balance == 38)
        payment.undo(in: &library)
        #expect(library.valuations(for: "wallet").last?.balance == 50)
        // More than was counted leaves nothing.
        let more = CashPayment(60, for: "groceries", from: "wallet", on: today, today: today, library: &library)
        #expect(library.valuations(for: "wallet").last?.balance == 0)
        #expect(more.canUndo(in: library))
        more.undo(in: &library)
        #expect(library.valuations(for: "wallet").last?.balance == 50)
        // Counted again since, it isn't taken back.
        let late = CashPayment(5, for: "groceries", from: "wallet", on: today, today: today, library: &library)
        library.upsert(Valuation(account: "wallet", date: today, balance: 20, source: .manual))
        #expect(!late.canUndo(in: library))
    }

    /// Before the latest count, what was gone has its categories already.
    @Test func theDaysItCanBeOf() {
        var library = library()
        #expect(CashPayment.days(from: "wallet", in: library, today: today) == "2026-11-01"..."2026-11-15")
        library.upsert(Valuation(account: "wallet", date: today, balance: 50, source: .manual))
        #expect(CashPayment.days(from: "wallet", in: library, today: today) == today...today)
        #expect(CashPayment.days(from: "conto", in: library, today: today) == today...today)
    }

    // MARK: Counting

    @Test func whatsMissingWasSpent() {
        var count = CashCount("wallet", on: today, library: library())
        #expect(count.expected == 135)
        #expect(count.counted == 135)
        #expect(count.missing == 0)
        count.count(20)
        #expect(count.missing == 115)
        #expect(count.spent == 115)
        // Nothing says what cash is usually for.
        #expect(count.parts.isEmpty)
        #expect(count.notSorted == 115)
        count.count(150)
        #expect(count.more == 15)
        #expect(count.missing == 0)
        count.count(nil)
        #expect(count.missing == 0)
    }

    @Test func spreadAsUsual() {
        var count = CashCount("wallet", on: today, library: sorted())
        count.count(35)
        #expect(amounts(count) == ["groceries": 50, "eating-out": 30, "shopping": 20])
        #expect(count.notSorted == 0)
        // Whole amounts, and the largest has the cents.
        count.count(Decimal(string: "101.5"))
        #expect(amounts(count) == ["groceries": Decimal(string: "16.5") ?? 0, "eating-out": 10, "shopping": 7])
        #expect(count.notSorted == 0)
        count.count(134)
        #expect(count.parts.reduce(0) { $0 + $1.amount } == 1)
        #expect(count.parts.allSatisfy { $0.amount >= 0 })
    }

    @Test func changingAPart() {
        var count = CashCount("wallet", on: today, library: sorted())
        count.count(35)
        // Less leaves some not sorted; more takes that first, then from the others.
        count.set(10, for: "shopping")
        #expect(count.notSorted == 10)
        count.set(60, for: "groceries")
        #expect(amounts(count) == ["groceries": 60, "eating-out": 30, "shopping": 10])
        count.set(80, for: "groceries")
        #expect(amounts(count) == ["groceries": 80, "eating-out": 15, "shopping": 5])
        count.set(500, for: "groceries")
        #expect(amounts(count) == ["groceries": 100, "eating-out": 0, "shopping": 0])
        // What was chosen stays when more is missing, and gives way when less is.
        count.count(25)
        #expect(count.notSorted == 10)
        count.add("health")
        #expect(amounts(count)["health"] == 10)
        count.count(80)
        #expect(count.missing == 55)
        #expect(count.notSorted == 0)
    }

    @Test func savingACount() {
        var library = sorted()
        var count = CashCount("wallet", on: today, library: library)
        count.count(35)
        count.set(0, for: "shopping")
        count.save(to: &library)
        #expect(library.valuations(for: "wallet").last?.balance == 35)
        #expect(library.valuations(for: "wallet").last?.moneyOut == 100)
        let lines = library.lines(for: "wallet").filter { $0.date == today }
        #expect(Set(lines.map(\.amount)) == [-50, -30])
        // Opened again it's the same count, with what's still not sorted.
        let again = CashCount("wallet", on: today, library: library)
        #expect(again.counted == 35)
        #expect(again.paid == 80)
        #expect(again.missing == 20)
        #expect(again.spent == 100)
    }

    /// The month's check-in is still due after a count, and the next one
    /// keeps its month.
    @Test func aCountIsNotACheckIn() {
        var library = library()
        library.upsert(Valuation(account: "conto", date: "2026-11-30", balance: 500, source: .manual))
        var count = CashCount("wallet", on: "2026-12-27", library: library)
        count.count(35)
        count.save(to: &library)
        #expect(library.valuations(for: "wallet").last?.betweenCheckIns == true)
        #expect(library.latestCheckInDate == "2026-11-30")
        let status = CheckInSchedule.status(today: "2026-12-27", lastCheckIn: library.latestCheckInDate)
        #expect(status.nextCheckIn == "2026-12-31")
        // The check-in on that day takes the count, and counting again leaves it one.
        library.makeCheckIn(on: "2026-12-27")
        count.count(30)
        count.save(to: &library)
        #expect(library.latestCheckInDate == "2026-12-27")
    }

    @Test func theLibraryChangesMeanwhile() {
        var library = sorted()
        var count = CashCount("wallet", on: today, library: library)
        count.count(35)
        count.set(40, for: "groceries")
        library.save([BankLine(account: "conto", date: "2026-11-10", id: "more", amount: -50,
                               statementClass: .transfer, otherAccount: "wallet", confirmed: true)])
        let renewed = count.renewed(in: library)
        #expect(renewed.missing == 150)
        #expect(amounts(renewed)["groceries"] == 40)
        #expect(renewed.counted == 35)
    }

    // MARK: The words

    @Test func theWords() {
        let words = CashWords(currency: .eur, locale: english, today: today)
        var library = library()
        var count = CashCount("wallet", on: today, library: library)
        #expect(words.since(count)?.text == "€15 on October 31, €120 from the machine.")
        #expect(words.spent(count)?.text == "Nothing spent in cash")
        #expect(words.note(count) == nil)
        count.count(20)
        #expect(words.spent(count)?.text == "So you spent €115 in cash")
        #expect(words.note(count)?.text == "Say what it was for, or leave it not sorted.")
        count.count(140)
        #expect(words.spent(count)?.text == "€5 more than there should be")
        #expect(words.note(count)?.text.hasPrefix("Cash you took out may not be here yet") == true)

        let payment = CashPayment(12, for: "groceries", from: "wallet", on: today, today: today, library: &library)
        #expect(words.paid(payment, for: library.settings.category("groceries")).text == "€12 went to 🛒 Groceries")
        count = CashCount("wallet", on: today, library: library)
        count.count(100)
        #expect(words.since(count)?.text
            == "€15 on October 31, €120 from the machine; you’ve already said what €12 was for.")
        #expect(words.note(count)?.text.hasPrefix("What was the other €23 for?") == true)
        #expect(words.inWallet(135).text == "€135 in your wallet")
        #expect(words.inWallet(-5).text == "€5 more paid than was in your wallet")
        #expect(words.now(135).text == "€135 now, with what came and went since")
        #expect(words.now(-5).text == "€5 more paid than was in your wallet")
        #expect(TransactionWords.title(of: payment.line, in: library.accounts) == "Paid in cash")
        var bank = payment.line
        bank.account = "conto"
        #expect(TransactionWords.title(of: bank, in: library.accounts) == "No text")
    }

    /// The first count has nothing before it.
    @Test func theFirstCount() {
        var library = library()
        _ = library.removeValuation(ValuationKey(account: "wallet", date: "2026-10-31"))
        let count = CashCount("wallet", on: "2026-09-30", library: library)
        #expect(count.expected == nil)
        #expect(count.counted == 100)
        #expect(count.missing == 0)
        #expect(CashWords(currency: .eur, locale: english, today: today).since(count) == nil)
    }

    @Test func theSliderGoesToRoundAmounts() {
        let small = AmountDial(total: Decimal(string: "-7.35")!), usual = AmountDial(total: -23)
        #expect(small.amount(at: 3.52) == Decimal(string: "3.5"))
        #expect(usual.amount(at: 14.8) == 15 && usual.range == 0...23)
        #expect(AmountDial(total: -2_500).amount(at: 1_234) == 1_230)
        #expect(usual.position(of: 40) == 23 && usual.position(of: nil) == 0)
    }
}
