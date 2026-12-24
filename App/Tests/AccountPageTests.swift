import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// One account in the new design (UI.md, "An account's page"), typing its
/// balance and adding one. Made-up accounts.
struct AccountPageTests {
    private let locale = Locale(identifier: "en_US")
    private var words: AccountsHomeWords { AccountsHomeWords(currency: "USD", locale: locale) }

    private func account(_ kind: AccountKind, values: ValueEntry? = nil, includeIn: IncludeIn? = nil) -> Account {
        Account(id: "a", name: "A", kind: kind, currency: "USD", opened: "2024-01-01", includeIn: includeIn,
                values: values)
    }

    // MARK: Its page

    @Test func howItChanged() {
        func change(_ kind: AccountKind, _ by: Decimal) -> String {
            words.change(of: account(kind), by: by, since: "2026-10", today: "2026-11-30").text
        }
        #expect(change(.cash, 300) == "$300 more than in October")
        #expect(change(.creditCard, -32) == "$32 more to pay than in October")
        #expect(change(.mortgage, 400) == "$400 less to pay than in October")
        #expect(change(.mortgage, 0) == "The same as in October")
        let typed = words.change(of: account(.pensionFund), by: -10, since: "2026-11-03", on: "2026-11-30")
        #expect(typed.text == "$10 less than on November 3")
        #expect(words.change(of: account(.pensionFund), by: 10, since: "2026-10-31", on: "2026-11-30").text
            == "$10 more than in October")
    }

    @Test func whatItCountsToward() {
        #expect(AccountsHomeWords.counts(account(.cash)) == "What goes in and out counts toward your month.")
        #expect(AccountsHomeWords.counts(account(.savings))
            == "It counts toward what you have and your date. Money you move here counts as kept.")
        #expect(AccountsHomeWords.counts(account(.taxPot)).hasSuffix("Money you move here counts as tax."))
        #expect(AccountsHomeWords.counts(account(.property, includeIn: IncludeIn(plan: false)))
            == "It counts toward what you have, not your date.")
        #expect(AccountsHomeWords.offersBudget(account(.savings)))
        #expect(!AccountsHomeWords.offersBudget(account(.pensionFund)))
    }

    @Test func whatToDo() {
        #expect(AccountStep(account(.cash)) == .file)
        #expect(AccountStep(account(.property, values: .typed)) == .typeBalance)
        #expect(AccountStep(account(.property)) == .file)
        #expect(AccountStep(account(.wallet, values: .typed)) == .count)
        var broker = account(.brokerage)
        broker.valuation = .trades
        #expect(AccountStep(broker) == .trade)
        broker.closed = "2026-01-31"
        #expect(AccountStep(broker) == nil)
    }

    @Test func itsMonthsAsBars() {
        let bars = MonthBars([MonthValue(month: "2026-10", value: -150), MonthValue(month: "2026-11", value: -75)]).bars
        #expect(bars.map(\.height) == [1, 0.5] && bars.map(\.isLast) == [false, true])
        #expect(MonthBars([]).bars.isEmpty)
        #expect(MonthBars([MonthValue(month: "2026-11", value: 0)]).bars.isEmpty)
    }

    // MARK: Typing its balance

    @Test func whereASliderGoes() {
        let around = AmountDial(around: 40_790)
        #expect(around.range == 35_600...45_900 && around.step == 10)
        #expect(around.amount(at: 41_096) == 41_100)
        #expect(around.position(of: 90_000) == 45_900 && around.position(of: nil) == 35_600)
        #expect(AmountDial(around: 0).range == 0...500)
        #expect(AmountDial(around: 320_000).step == 100)
        #expect(AmountDial(upTo: 900).range == 0...1_000)
    }

    @Test func whatTheMarketsDid() {
        let previous = Valuation(account: "a", date: "2026-10-31", balance: 40_790)
        var form = TypedValueForm(new: account(.pensionFund, values: .typed), on: "2026-11-30", previous: previous,
                                  firstValue: "2026-10-31", locale: locale)
        form.balance = "41350"
        #expect(form.rest(since: previous, locale: locale) == nil)
        form.added = "300"
        #expect(form.rest(since: previous, locale: locale) == 260)
        #expect(form.rest(since: nil, locale: locale) == nil)
        #expect(AccountsHomeWords.rest(.added, of: .pensionFund) == "So the markets did")
        #expect(AccountsHomeWords.rest(.added, of: .property) == "So its price did")
    }

    @Test func whatMovedToSavings() {
        let previous = Valuation(account: "a", date: "2026-10-31", balance: 10_000)
        var form = TypedValueForm(new: account(.savings, values: .typed), on: "2026-11-30", previous: previous,
                                  firstValue: "2026-10-31", locale: locale)
        (form.balance, form.cameIn, form.wentOut, form.interest) = ("10570", "100", "50", "20")
        #expect(form.rest(since: previous, locale: locale) == 500)
        #expect(AccountsHomeWords.rest(.moneyInOut, of: .savings) == "Moved between your accounts")
    }

    // MARK: Adding one

    private func draft(_ choice: NewAccountChoice) -> AddAccountDraft {
        AddAccountDraft(choice, residence: "US", currency: "USD", today: "2026-11-30")
    }

    @Test func aHomeWithItsValue() throws {
        var home = draft(.home)
        #expect(home.asksBalance && !home.asksBank && home.problems(locale: locale).count == 1)
        home.balance = "320,000"
        #expect(home.problems(locale: locale).isEmpty)
        let account = home.account(id: "home", locale: locale)
        #expect(account.name == "Home" && account.kind == .property && account.acceptsTypedValues)
        #expect(account.includedInNetWorth && !account.includedInPlan)
        let value = try #require(home.value(of: account, locale: locale))
        #expect(value.balance == 320_000 && value.date == "2026-11-30" && value.source == .manual)
    }

    @Test func aLoanOnTheHome() {
        var loan = draft(.loan)
        (loan.form.name, loan.balance) = ("  Mutuo ", "140000")
        loan.isMortgage = true
        let account = loan.account(id: "loan", locale: locale)
        #expect(account.kind == .mortgage && account.name == "Mutuo")
        #expect(loan.value(of: account, locale: locale)?.balance == -140_000)
    }

    @Test func whatComesFromFiles() {
        for choice in [NewAccountChoice.everyday, .card, .funds, .gold, .crypto] {
            let draft = draft(choice)
            let account = draft.account(id: "a", locale: locale)
            #expect(!draft.asksBalance && draft.problems(locale: locale).isEmpty)
            #expect(draft.value(of: account, locale: locale) == nil)
        }
        #expect(draft(.funds).account(id: "a", locale: locale).recordsTrades)
        #expect(draft(.everyday).account(id: "a", locale: locale).isOnBudget)
    }

    /// Cash is counted, so its first value is asked for, and no bank.
    @Test func cashInAWallet() {
        var cash = draft(.wallet)
        #expect(cash.asksBalance && !cash.asksBank)
        cash.balance = "15"
        let account = cash.account(id: "wallet", locale: locale)
        #expect(account.name == "Wallet" && account.acceptsTypedValues && account.isOnBudget)
        #expect(cash.value(of: account, locale: locale)?.balance == 15)
    }

    /// Every tile has a name and a color.
    @Test func theTiles() {
        #expect(NewAccountChoice.allCases.count == 10)
        #expect(Set(NewAccountChoice.allCases.map(\.title)).count == 10)
        #expect(Set(NewAccountChoice.allCases.map(\.kind)).count == 10)
    }
}
