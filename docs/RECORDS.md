# Records

What the app saves, and how the library follows from it. The types are in `Sources/Model/Records`.

This is what the app keeps, in an encrypted store ([In the store](#in-the-store)). Earlier versions kept the library in a folder of JSON files, which [schema/README.md](schema/README.md) defines. `Records(converting:)` makes records from such a library. The `retire` command line still works on such a folder.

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
| Set balance (`TypedValue.isCorrection`) | account and day | What was really in an account with a bank's files, when its transactions don't lead to it. |
| Paid in (`PaidIn`) | a random ID | Money paid into an account whose values are typed. |
| Gap answer (`GapAnswer`) | account and the two days around the gap | What money that no file explains was. Without balances, only that you know about the gap. |
| Payment answer (`PaymentAnswer`) | the two transactions | One payment or two. |
| Prices, rates, index values | instrument, pair or index, and day | What the app fetched, or you typed. They count before a file's. |
| Settings, accounts, instruments, plans, file formats, baselines, answers | their ID | The same types as in the library. |

## How the library follows

**Transactions.** A transaction that is in several files counts once, because its ID is made from its account, day, amount and text. Two files can write one payment differently. When both files cover both days, two transactions of the same amount at most 5 days apart count as one, without asking. That never happens inside one file. Your choices hold for both ways it's written.

**One payment or two.** Only when the balances don't add up because of such a pair does `repeatedPayments` list it. A file's transaction can be such a pair with one you typed, too. Your answer is kept either way. When you typed the payment yourself and say that it is one, the file's counts, with what you said about yours.

**Balances.** A file's balance on its last day is the balance of the moment the file was made. What a later file has for that day is added to it. From a known balance, the transactions give the balance on the day before a file's first day, on its last day, and at the end of each month in between.

**Balances you set.** `setBalance` notes what an account really had at the end of a day. What its transactions are off by from there, counted from the balance before it, becomes a transaction of that day: "Balance correction", with the source `correction`, not counted as spent or as income. It isn't saved. What you say it is, such as a category, is a choice like any other. So it follows the files: one that brings what was missing makes it smaller, and once the transactions lead from a balance before the day to one after it, the set balance counts for nothing. On its own day it counts in place of the bank's balance. Without an earlier balance there's nothing to correct, and the set one is where the others are counted from: when a later balance disagrees with it, that's a gap like any other. A balance set during its own day can be off by what was paid later that day. When transactions of that day, in files added on a later day, make up the difference, there's no correction. Removing the correction or the value takes the set balance back, with what you said about its correction, and a value you had deleted for that day stays deleted.

**Money in and out.** Each value gets the sums of the transactions since the value before. When they don't lead from one balance to the other, a typed value keeps what was typed for it, a gap gets your answer, and anything else is unknown. When a file covers a part of the days that a converted value counts, the value keeps what's left.

**Gaps.** Days that no file covers are only missing when the balances on both sides disagree. The difference is the amount. An account without any balance has a gap when the break is longer than its files are ever quiet. An answer counts while the gap has the same days and amount.

**Transfers.** They are found over all files each time, so the files of two accounts can come weeks apart: the same amount the other way, in the same currency, at most 4 days apart. Only transactions that nothing sure says anything about can become one. Your choice is sure, and so are the importer's suggestions in `settled`. One whose other account is known says what the transaction there is. A deposit in a broker's file matches the bank's transaction the same way.

**Money on its way.** A transfer to an account whose files end earlier counts there from the day it left, as a value or a deposit with the source `onItsWay`. It isn't saved, and goes once the account's file has it.

**Undo.** `removeBatch` takes back the files that were added together and what was typed with them. `removeImport` takes back one file. Transactions that another file has too stay.

## Changes made to the library

The screens change a `Library`. `Records.record(_:over:)` finds what changed and saves it: a category becomes a choice, a typed balance a typed value. Numbers that follow from something else are left out.

## In the store

`RecordStorage` keeps the records in [SyncKit](https://github.com/j23n/synckit)'s encrypted store on the device. It's the only module that reads or edits the store's documents. It works without a place to sync through, so every build can open it.

Each entity is one Automerge document, a flat map from a key to a text, which is JSON. There are no containers inside it, so it needs no genesis change.

| Entity | What it holds |
| --- | --- |
| `settings:library` | The settings. Without it there's no library. |
| `account:<id>`, `instrument:<id>`, `plan:<id>`, `format:<id>`, `baseline:<plan>/<id>` | One record, with a key for each key of its JSON. |
| `import:<id>` | The key `record`: what the file says. The file itself is the blob `original`. |
| `month:<yyyy-mm>` | What you said and the app noted about the days of a month, a key for each: `choice`, `trade` (a change), `line`, `typedtrade`, `value`, `paid`, `gap`, `payment` and `answer`, then the record's own key, all joined with a bar. |
| `market:<yyyy-mm>` | A month's `price`, `fx` and `index` records, the same way. |

- **Lists:** a list whose items all have an `id`, such as the categories, has the key `<key>#<id>` for each item and `<key>#` for their order.
- **Conflicts:** two devices that change different keys keep both changes. Of two changes to one key, Automerge picks the same one on every device. Nothing is asked. An item or an entity that one device deleted and another changed stays. SyncKit's Sync page asks about such an entity.
- **The same file added on two devices** is one import, because its ID is made from its contents.
- **Newer versions:** a key that this version doesn't know stays as it is. A record that can't be read stays too, and `RecordStore.unreadable` names it. Never change what an entity or a key means.

A save writes only the keys that changed (`RecordChanges`), all of them or none.

### What earlier versions kept

Earlier versions had budgets. What they saved stays in the store as it is: nothing reads it, and nothing erases it. A key that a record no longer knows is kept like a newer version's.

| Where | Key | What it was |
| --- | --- | --- |
| `settings:library` | `payJobs` | What each month's pay was for. |
| `settings:library`, a group in `categories` | `fillsUpSince`, `fullAt` | That the group saved up, and to how much. They go when the group itself is changed. |
| `plan:<id>`, a line in `spending` without dates | `working`, `retired`, `categories` | A group's budget in the plan, a part of the plan's totals. |
| `month:<yyyy-mm>`, an `answer` of a plan | `budget` | The budget that the month closed with. It goes when the answer is worked out again. |

## Backups

SyncKit's store isn't in the device's own backups, and only this device has its key. So the app writes `RecordBackups`: one readable JSON file a day, in a folder that the device's backups include. It keeps the last seven, and the last seven made before something replaced the library.

The file is the `Codable` form of `Records`: one object with sorted lists and a `version`. Model's types define it, so it has no JSON Schema of its own. A later version has to open the copies that an earlier one wrote.

Settings, *Backups* lists them. Restoring one replaces the library, after a copy of how it is. When the store isn't there, as on a device restored from its own backup, the library comes back from the newest copy by itself.

## From the folder of files

`LibraryConversion` reads the folder of an earlier version, from a copy, so the folder is never changed. It compares the library it gets with the old one: each account's worth and holdings on each day it had a value or traded, its transactions, its money in and out, the prices, and everything that was set up. What isn't the same is in `differences`.

The app does this by itself the first time it opens without a library in its store. When something differs, it lists it and waits for *Use It Anyway*.

## In the app

`LibraryStore` holds the `records` and the `reading` worked out from them. A screen changes the library with `update(_:)` or `commit(_:)`, or the records with `updateRecords(files:_:)`. The last two return a `LibraryChange`, and `undo(_:)` takes back what nobody has changed since.
