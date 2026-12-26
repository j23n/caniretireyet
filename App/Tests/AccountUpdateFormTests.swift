import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// What bringing an account up to date asks and says (UI.md, "Update").
struct AccountUpdateFormTests {
    private let today: CalendarDate = "2026-12-26"
    private let locale = Locale(identifier: "en_US")
    private var words: UpdateWords { UpdateWords(today: today, locale: locale) }

    private func account(_ kind: AccountKind, values: ValueEntry? = nil) -> Account {
        Account(id: "a", name: "A", kind: kind, currency: .usd, opened: "2024-01-01", values: values)
    }

    private func library(_ account: Account, balance: Decimal) -> Library {
        var library = Library(settings: LibrarySettings(baseCurrency: .usd), accounts: [account])
        library.upsert(Valuation(account: "a", date: "2026-11-30", balance: balance))
        return library
    }

    private func form(_ account: Account, before: Decimal, usuallyPaidIn: Decimal = 0) throws -> UpdateForm {
        let library = library(account, balance: before)
        var update = try #require(Valuator(library: library).accountUpdate(of: "a", on: today, in: library))
        update.usuallyPaidIn = usuallyPaidIn
        return UpdateForm(update, of: account, locale: locale)
    }

    @Test func aBalanceStartsAsItWas() throws {
        var form = try form(account(.savings), before: 30876)
        #expect(form.balance == "30,876")
        #expect(form.change == 0 && !form.asksInterest && form.isReady)
        form.balance = "31,000"
        form.interest = "24"
        #expect(form.change == 124 && form.asksInterest && form.rest == 100)
    }

    @Test func aDebtIsTypedAsWhatsOwed() throws {
        var form = try form(account(.loan), before: -5000)
        #expect(form.balance == "5,000")
        form.balance = "4800"
        #expect(form.typedBalance == -4800 && form.change == 200)
        #expect(words.moved(200, of: form.account) == "You paid off")
    }

    @Test func whatIsPaidInIsNeverMoreThanTheGain() throws {
        var form = try form(account(.pensionFund, values: .typed), before: 10000, usuallyPaidIn: 1200)
        #expect(form.balance.isEmpty && !form.isReady)
        form.balance = "11,500"
        #expect(form.paidInAmount == 1200 && form.rest == 300)
        form.balance = "10,400"
        #expect(form.paidInAmount == 400 && form.rest == 0)
        form.paidIn = "1000"
        #expect(form.paidInAmount == 1000 && form.rest == -600)
    }

    @Test func theTotalsLeaveWhatWasSpent() throws {
        var form = try form(account(.cash), before: 4000)
        #expect(form.balance.isEmpty && !form.totalsAreReady)
        form.balance = "3800"
        form.cameIn = "5000"
        form.movedOut = "1500"
        #expect(form.spent == 3700 && form.totalsAreReady)
        form.cameIn = "1000"
        #expect(!form.totalsAreReady)
    }

    @Test func aFinishedUpdateSaysWhatItGot() {
        let broker = account(.brokerage), savings = account(.savings)
        var trades = broker
        trades.valuation = .trades
        #expect(words.done(.noTransactions, of: trades, pricedOn: today).text == "No transactions, priced today")
        #expect(words.done(.noTransactions, of: trades, pricedOn: "2026-12-24").text
            == "No transactions, prices from Dec 24")
        #expect(words.done(.sameBalance, of: savings, pricedOn: nil).text == "Same balance, checked today")
        #expect(words.done(.asksAgain(last: "2026-09-30"), of: savings, pricedOn: nil).text
            == "Still from September, asks next month")
    }

    @Test func aMonthSaysWhereEachAccountStands() throws {
        let library = library(account(.savings), balance: 100)
        let found = try #require(Valuator(library: library).accountStandings(after: nil, through: today).first)
        func standing(_ state: AccountStanding.State, last: CalendarDate?) -> String {
            var standing = found
            standing.state = state
            standing.last = last
            return words.standing(standing)
        }
        #expect(standing(.new, last: "2026-12-24") == "Up to date, Dec 24")
        #expect(standing(.old, last: "2026-09-30") == "From September")
        #expect(standing(.old, last: nil) == "No value yet")
        #expect(standing(.asksLater("2027-01-26"), last: "2026-09-30").hasPrefix("Still from September, asks again"))
    }
}
