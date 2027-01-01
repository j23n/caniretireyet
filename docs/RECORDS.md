# Records

What the app saves, and how the library follows from it. The types are in `Sources/Model/Records`.

Until the app saves records, its library is the JSON folder that [schema/README.md](schema/README.md) defines. `Records(converting:)` makes records from such a library.

## The idea

`Records` holds only facts: what your files say, what you say about them, and what the app notes. Nothing in it is worked out from something else in it. `Records.reading()` works out the rest: the `Library` that the screens, Tracker and Planner read, the gaps, the payments that may be in twice, and the money on its way.

So files can come in any order, at any time. The same records always lead to the same library.

## What is in it

| Record | Key | What it holds |
| --- | --- | --- |
| Import (`ImportRecord`) | a hash of the file's contents | What one file says: the days it covers for each account, its transactions with the importer's suggestions, trades, balances, prices and rates. Files added together share a `batch`. |
| Choice (`LineChoice`) | the transaction | What you decided about a file's transaction: its class, category, parts, note, or that it's removed. Once you say or confirm what it is, its class, other account and category are all kept. |
| Trade change (`TradeChange`) | the trade | A file's trade as you corrected it, or that you deleted it. |
| Typed transaction or trade | its own key | What no file has, such as what you paid in cash. |
| Typed value (`TypedValue`) | account and day | What an account was worth, when you typed it. Converted values keep the money in and out they had, and the day those count from. |
| Paid in (`PaidIn`) | a random ID | Money paid into an account whose values are typed. |
| Gap answer (`GapAnswer`) | account and the two days around the gap | What money that no file explains was. Without balances, only that you know about the gap. |
| Payment answer (`PaymentAnswer`) | the two transactions | One payment or two. |
| Prices, rates, index values | instrument, pair or index, and day | What the app fetched, or you typed. They count before a file's. |
| Settings, accounts, instruments, plans, file formats, baselines, answers | their ID | The same types as in the library. |

## How the library follows

**Transactions.** A transaction that is in several files counts once, because its ID is made from its account, day, amount and text. Two files can write one payment differently. When both files cover both days, two transactions of the same amount at most 5 days apart count as one, without asking. That never happens inside one file. Your choices hold for both ways it's written.

**One payment or two.** Only when the balances don't add up because of such a pair does `repeatedPayments` list it. A file's transaction can be such a pair with one you typed, too. Your answer is kept either way. When you typed the payment yourself and say that it is one, the file's counts, with what you said about yours.

**Balances.** A file's balance on its last day is the balance of the moment the file was made. What a later file has for that day is added to it. From a known balance, the transactions give the balance on the day before a file's first day, on its last day, and at the end of each month in between.

**Money in and out.** Each value gets the sums of the transactions since the value before. When they don't lead from one balance to the other, a typed value keeps what was typed for it, a gap gets your answer, and anything else is unknown. When a file covers a part of the days that a converted value counts, the value keeps what's left.

**Gaps.** Days that no file covers are only missing when the balances on both sides disagree. The difference is the amount. An account without any balance has a gap when the break is longer than its files are ever quiet. An answer counts while the gap has the same days and amount.

**Transfers.** They are found over all files each time, so the files of two accounts can come weeks apart: the same amount the other way, in the same currency, at most 4 days apart. Only transactions that nothing sure says anything about can become one. Your choice is sure, and so are the importer's suggestions in `settled`. One whose other account is known says what the transaction there is. A deposit in a broker's file matches the bank's transaction the same way.

**Money on its way.** A transfer to an account whose files end earlier counts there from the day it left, as a value or a deposit with the source `onItsWay`. It isn't saved, and goes once the account's file has it.

**Undo.** `removeBatch` takes back the files that were added together and what was typed with them. `removeImport` takes back one file. Transactions that another file has too stay.

## Changes made to the library

The screens change a `Library`. `Records.record(_:over:)` finds what changed and saves it: a category becomes a choice, a typed balance a typed value. Numbers that follow from something else are left out.

## The file

`Records` is `Codable`. Its JSON is one object with sorted lists and a `version`. No version of the app writes it yet, so it can still change. It gets its schema in docs/schema, and keeps the keys it doesn't know, before the first version that does.
