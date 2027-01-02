# Accounts: what each kind records

An account's kind alone says what its values record and how what it saved is worked out. Values come from imported files. Any account recorded as a balance but a current account, a credit card or a tax pot can also have its balance typed by hand, if you choose so for it ([Typed values](#typed-values)), with what moved since the value before. Current accounts, credit cards, tax pots and accounts with trades stay import-only. The app never types a trade.

The rules are in `Sources/Model/Accounts/`: `AccountKind.defaultValuationMode`, `AccountKind.savedRule` (`SavedRule`), `AccountKind.recordsMoneyInOut`, `AccountKind.takesTypedValues`, `Account.valuationMode`, `Account.asksForSaved` and `Account.acceptsTypedValues`.

## Every kind

| Kind | Records | Saved (`saved`) |
| --- | --- | --- |
| `cash` | Balance, money in, money out | The whole change |
| `savings` | Balance, interest (optional), money in, money out | The change minus the interest |
| `wallet` | Cash you carry: balance, counted by hand, and money in and out, worked out from its lines and what's missing ([The wallet](#the-wallet)) | The whole change |
| `creditCard` | What's owed, negative | The whole change |
| `loan` | What's owed | The whole change |
| `mortgage` | What's owed | The whole change |
| `brokerage` | Trades (`"valuation": "trades"`); a broker statement's cash and positions are a check. Set in its file, a balance instead (`"valuation": "balance"`) | Worked out from the trades; for a balance, the whole change, or for a value typed by hand what was added, recorded with it |
| `crypto` | As brokerage | Worked out from the trades |
| `metals` | As brokerage | Worked out from the trades |
| `pensionFund` | Balance, and what was saved, from its file ("Paid in since …") | Recorded, from a spreadsheet's saved column ([IMPORT.md](IMPORT.md#saved)); left out, unknown, and the change counts as other |
| `tfr` | As a pension fund | As a pension fund |
| `property` | As a pension fund (usually nothing paid in) | As a pension fund |
| `belongings` | Things you own that lose value and might sell (a car, a bike, a boat, electronics): balance, and optionally an estimated loss of value a year (`depreciation`) | The whole change, so its loss of value is spent; with a `depreciation`, the change less the loss it gives, which is lost value, neither spent nor saved |
| `taxPot` | Money set aside for a tax bill paid later, such as once a year: balance, money in (a refund of tax) and money out (tax paid from it), in neither net worth nor plans unless `includeIn` says so; what moves into it from your other accounts is tax, so came in is after it and it isn't spent ([PROGRESS.md](PROGRESS.md#money-in-and-out)) | The whole change |
| `other` | As a pension fund | As a pension fund |

## Decisions

### What each kind records

Each kind's values record the fields in the table above, from its files. An account's first value records only its balance (or, for a trades account, its opening positions and cash): there's no value before it to measure money in and out from.

### Typed values

Some accounts have no file to import: a home's value is an estimate, a pension fund sends a yearly letter, a mortgage's balance is on a schedule, a savings account or a broker may not export one. For those you can type the balance yourself.

- **Opt-in, per account.** The account's `values` is `imported` (the default, left out of the file) or `typed`, set in the account's editor (*Values: From imported files* or *Typed by you*) and changeable any time. Switching back keeps the values already typed. What is typed with *Update* ([UI.md](UI.md#files)) sets it to `typed`.
- **Every kind but current accounts, credit cards and tax pots** (`AccountKind.takesTypedValues`), recorded as a balance. Those three record the money in and out that Trends and the savings rate stand on, so their values come from files ([UI.md](UI.md#files)). An investment account (brokerage, crypto, metals) switches to a balance when its values are set to typed, as long as it has no trades, and stays one when switched back; an account with trades gets its holdings from them.
- **A typed value without what moved turns Trends off** (`Library.typedValuesTurnOffTrends(_:)`, `Account.typedValueLacksWhatMoved(_:)`): Trends counts what came in and what was saved, which a typed savings or investment value records only with what moved. While an open savings or investment account in net worth has typed values and one of them after its first lacks what moved, Trends shows only why it's off and those accounts ([UI.md](UI.md#in-and-out)). Typed pensions, property, belongings and debts don't turn it off, nor does an account left out of net worth, which those figures don't count. While it's off, the Overview's *This year* savings rate and the plan form's spent note are left out too.
- **A balance, and what moved.** A typed value is a balance on a date, today or earlier, with `source: manual`, and no prices. Every typed value after an account's first also records what moved since the value before, 0 when nothing did:
  - **Savings** (`Account.typedValuesRecordMoneyInOut`): what came in from outside your accounts, what went out to outside them, and the interest (`moneyIn`, `moneyOut`, `interest`), as a statement's value records them. Its saved is still the change less the interest.
  - **Investments** (brokerage, crypto, metals), **pension funds, TFR, property and other accounts** (`Account.typedValuesRecordSaved`): what was added (`saved`, *You added* or *Paid in*). The rest of the change is markets. A typed investment value without it saved an unknown amount, as an import without a saved column does ([Saved](#saved)).
  - **Belongings and debts** record a balance only: their saved is the whole change. A debt's is typed as what's owed and stored negative.
- **Accounts with a bank's files** have *Set Balance…* in place of typing a past value, current accounts and credit cards too ([UI.md](UI.md#setting-a-balance)). It asks for the balance only: the transactions say what moved, and a correction the rest.
- **Imports still work.** An imported value stays as its file wrote it; only typed ones can be edited. A typed value on the same date as another replaces it.
- **Starting estimates** (first launch's round amounts, tagged `estimate`) take typed values whatever their kind, until they're closed, so a rough amount can be corrected before the real accounts are imported (`Account.acceptsTypedValues`).

### Money in and out

- **Required** on every cash and savings account, at every value after its first. A wallet's are written for you.
- **Credit cards, loans and mortgages don't record them.** They're debts: paying one off is money out of the cash or savings account the payment leaves. A credit card can still have the lines of its own statement ([IMPORT.md](IMPORT.md#credit-cards)), which a budget month counts instead of the payment ([PROGRESS.md](PROGRESS.md#credit-cards)).
- **Spending lines** can be sorted into categories, which show where the money went ([PROGRESS.md](PROGRESS.md#where-your-money-went)). The plan has a budget for each group of them ([PLAN.md](PLAN.md#budgets)).

### On and off budget

Whether an account's money in and out counts toward the month's budget (`Account.isOnBudget`, `includeIn.budget` in its file). It's separate from net worth and plans, which it doesn't change.

- **On by default:** current accounts, credit cards and wallets, which everyday spending is paid from. Every other kind is off (`AccountKind.isOnBudgetByDefault`). The app offers the switch for the accounts money is spent from or saved in: not for property, belongings, loans, mortgages, pensions, tax pots, or an account that records trades.
- **On budget:** what comes in and what's spent counts toward the month.
- **Off budget:** the account counts only toward what you have and the date.
- **Moved from on to off budget** counts as kept. A move between two on-budget accounts is neither spent nor kept.
- **Paying a debt is spending:** money moved to a loan, a mortgage or a card counts as spent. A card on budget counts by its own lines instead, in the months they cover ([PROGRESS.md](PROGRESS.md#credit-cards)).
- **A closed month keeps its accounts:** switching one leaves the months already closed as they were.

[PROGRESS.md](PROGRESS.md#the-budget-month) says how a month is counted.

### The wallet

Cash you carry (`AccountKind.wallet`), for people who want to know where it goes. Without one, cash from a machine is spending on the day it's taken out.

- **From the machine into the wallet:** while a wallet is open, a bank line that says cash was taken out is money moved into it, from the day after it was opened, and cash paid in at the bank is money moved out of it ([IMPORT.md](IMPORT.md#classes)). The line stays the bank account's; the wallet has no copy of it (`Library.linesForBalance(of:)`). Cash taken out before the wallet was opened is spending, until you say on its transaction that it was moved into the wallet: the list of accounts there has every one that isn't closed by that day (`Library.accountsToMoveMoney(of:)`). That goes for every kind of account: money moved to one before it was opened here is moved all the same. It gets no deposit there, because what the account was worth on its first day has the money in it.
- **Paid in cash:** a line of the wallet with its category, like any other line of spending.
- **Counting it:** the balance is typed whenever you like, such as once a month. What it should have is the last count, plus what came from the machine, less what was paid (`Library.expectedBalance(ofWallet:on:)`). **What's missing was spent,** and counts as spending not sorted until lines say on what. More than there should be is a change nothing explains.
- **Written again after every change** (`Library.countWallets()`): each count's money in and out follow from the lines and the two balances around them. A bank file brought in after the count makes what was spent larger by what it says came from the machine.
- **One wallet per currency.** With two open in the currency of the bank account, nothing says which one the cash went into, so taking it out stays spending. A line of a bank account in another currency doesn't count in the wallet.
- It isn't a check-in: counting it on any day doesn't close a month, and *Month by month* doesn't list it as one.

### Saved

- **Stored only where it's information.** What a pension fund, a TFR, a property or an `other` account saved can't be told from its balance, so its values record it in `saved` (`Account.asksForSaved`). Every other account's is worked out from what's recorded whenever it's needed (Tracker's `Valuator.saved(_:previous:)`), and its values store none: a stored copy could only fall out of step.
- **Cash:** the whole change. **Savings:** the change minus the interest. **Debts and belongings:** the whole change. **Trades accounts:** from the trades ([TRADES.md](TRADES.md#flows)). **Investments recorded as a balance:** the whole change of an imported value; a value typed by hand records what was added (`Account.asksForSaved(of:)`).
- So a savings account's interest counts as market, as a fund's return does.
- What was saved splits the change into market, saved and other ([schema/README.md](schema/README.md#how-values-are-computed)).

### Moved between your accounts

What's left over. It's shown, and not stored:

> moved = balance − previous balance − money in − one-off + money out (− interest, for savings)

What was saved is the change (cash) or the change minus the interest (savings), so this is **saved − money in − the one-off + money out** for both kinds (`Valuator.moved(_:previous:)`).

- **Shown with each value** of a cash or savings account on its page ([UI.md](UI.md#accounts)).
- **Interest on a current account** isn't recorded; it ends up in "moved".

### Loans and mortgages

- **Payments are money out** of the account they leave, like rent, so money out a year matches a plan whose spending includes them ([PROGRESS.md](PROGRESS.md#money-in-and-out)).
- **The principal repaid** is saved in the savings rate: the savings rate adds up what every account saved ([PROGRESS.md](PROGRESS.md#money-in-and-out), *Savings rate*), and what a loan or mortgage saved is the drop in what's owed. Its interest is spent.
- **Credit card payments** are money out too. A card's purchases are spent when they're made: what it saved is the change in what's owed.

### Investment accounts record trades

- Brokerage, crypto and metals accounts record trades (`"valuation": "trades"`).
- **Trades come from the broker's exports.** Holdings, cash and what was saved follow from them ([TRADES.md](TRADES.md#check-ins)).
- **A broker statement's cash and positions**, imported, stay as a check ([TRADES.md](TRADES.md#reconciliation)).
- **The account's page** shows its trades in place of its values.
