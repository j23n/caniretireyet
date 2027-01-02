# Library format

The `retire` command line keeps a library in a folder of JSON files. So did earlier versions of the app, which now keeps records in an encrypted store ([RECORDS.md](../RECORDS.md)) and converts such a folder. The format is defined by the [JSON Schemas](https://json-schema.org) (draft 2020-12) in this folder, one per kind of file: every field, its type, whether it's required, its default and range, what it means, and examples. This page covers what a schema can't say: how the files fit together, how values are computed from them, and how they're written and upgraded.

| File | Schema |
| --- | --- |
| `library.json` | [library.schema.json](library.schema.json) |
| `accounts/<id>.json` | [account.schema.json](account.schema.json) |
| `instruments/<id>.json` | [instrument.schema.json](instrument.schema.json) |
| `history/YYYY/YYYY-MM.json` | [history-month.schema.json](history-month.schema.json) |
| `plans/<id>.json` | [plan.schema.json](plan.schema.json) (how the plan uses it: [PLANNER.md](../PLANNER.md)) |
| `projections/<plan-id>/baselines/<id>.json` | [baseline.schema.json](baseline.schema.json) |
| `projections/<plan-id>/headlines/<year>.json` | [headlines.schema.json](headlines.schema.json) |
| `imports/<id>.json` | [import-profile.schema.json](import-profile.schema.json) (how the importer uses it: [IMPORT.md](../IMPORT.md)) |
| `backups/<name>/backup.json` | [backup.schema.json](backup.schema.json) |
| Shared values: decimals, dates, IDs, codes, asset mixes | [common.schema.json](common.schema.json) |

Check files against them with any 2020-12 validator, e.g. from this folder: `check-jsonschema --schemafile account.schema.json /path/to/library/accounts/*.json`.

- **Unknown keys are allowed.** The app keeps keys it doesn't know, at any depth, when it rewrites a file (in list items too: a work phase, an event, an import column, matched by their key, ID, name or position), so you can add your own notes. The schemas don't forbid them; a validator in strict mode, as the tests run it, reports them.
- **Open enums.** A "kind"-like field lists the values this version knows. A newer version may add values, which this one reads and writes back unchanged.
- **Kept in step with the app.** `JSONSchemaTests` (Tests/StorageTests) checks that every key the app reads is in its schema and the other way round, that every file of the example library and every schema's `examples` match strictly, and that documents with every field set, as the app writes them, match too.

## Principles

- **Plain, stable JSON.** The same data always gives byte-identical files ([Canonical layout](#canonical-layout)), with one record per line in lists of records, so a file only changes when its data does, and a diff shows exactly which records changed. The folder works well in git.
- **Small files.** One file for each thing you edit independently, so two devices, or the app and a text editor, rarely change the same one at once.
- **Stable IDs you can read.** Files refer to each other by ID (`conto-fineco`), never by display name, so anything can be renamed.
- **Only inputs are stored.** Files hold what you entered, plus the prices, exchange rates and inflation figures fetched for it. Totals, charts and projections are always computed. The exception is `projections/`: what a plan expected at the time, which can't be recomputed later ([PROGRESS.md](../PROGRESS.md)).

## Layout

```
Last Monday/                        ← the library's folder on the device
├── library.json                    settings and format version
├── README.md                       written by the app: what this folder is and how to read it
├── accounts/                       one file per account, open or closed
│   ├── conto-fineco.json
│   └── …
├── instruments/                    one file per thing you hold a quantity of
│   ├── vwce.json
│   └── …
├── history/                        valuations, trades, bank lines, prices, FX rates and inflation, by month
│   └── 2026/
│       ├── 2026-01.json
│       └── …
├── plans/                          one file per scenario
│   └── base.json
├── projections/
│   └── base/
│       ├── baselines/2026-01-05.json   a saved projection
│       └── headlines/2026.json         the answer at each check-in
├── imports/                        saved import mappings
│   └── net-worth-sheet.json
└── backups/                        copies taken before a migration, an import or a replaced file; the newest 50 and every migration's are kept; safe to delete
```

Files the app doesn't know are ignored. A file's name is its ID (`accounts/<id>.json`), and a record's date decides its month file.

The `category` of a bank line, of one of its `parts` or of an import rule, and a plan's spending line's `group` and the keys of its `categories`, is the ID of a spending category: one of the app's own groups or categories, or one in `library.json`'s `categories`, which can also rename, recolor or hide the app's, and put a category in a group with `parent` ([IMPORT.md](../IMPORT.md#categories)). A group's `fillsUpSince` and `fullAt` say that it saves up ([PROGRESS.md](../PROGRESS.md#filling-up)); on a category that belongs to a group they don't count. A category neither lists still loads, named after its ID.

`library.json`'s `payJobs` says what each month's pay is for ([PROGRESS.md](../PROGRESS.md#giving-pay-a-job)). The keys of its `groups` are IDs of groups of categories, those of `accounts` IDs of accounts, and those of `events` names of the main plan's events, which have no ID. A key that names nothing anymore still loads, and keeps its amount.

## How values are computed

The value of an account on a date **D**:

1. Take the account's latest valuation dated on or before D. Balances, quantities and cash carry forward until the next valuation.
2. Value each position at the instrument's latest price on or before D. So gold coins you never touch still follow the gold price, as long as gold prices are recorded.
3. Convert to the base currency at the latest exchange rate on or before D: direct, inverse, or crossed through another currency. A missing price or rate makes the value incomplete; it's never counted as zero.
4. Count the account only between its `opened` and `closed` dates.

An account that records trades (`"valuation": "trades"`) holds what its trades leave on D, with its cash: the `cash` of its latest valuation on or before D, plus the cash effect of every trade after it, none for a trade paid from outside the account ([TRADES.md](../TRADES.md)). Steps 2 to 4 are the same.

**Net worth** on D is the sum over the accounts included in net worth (`includeIn.netWorth`, default true, false for a `taxPot`); **plan assets** over those included in plans (`includeIn.plan`, with the same defaults). `includeIn.budget` says whether an account is on budget ([ACCOUNTS.md](../ACCOUNTS.md#counted-in-spending)), and changes neither.

**Change since the last check-in.** Each account's change is split into **market**, **saved** and **other**:

- **What a valuation saved** (`saved`) is stored only where the value asks for it: a pension fund, TFR, property or other account recorded as a balance, and a value typed by hand (`source: manual`) of an investment account recorded as a balance. For every other balance it's worked out from the balances: the whole change since the value before, less a savings value's `interest`. An account's first value has none: what it held when its records start.
- **Saved is known** (for every valuation in the period, or there was no new valuation): saved is their sum, and market is the rest, the FX movement for a balance.
- **Balance, saved unknown** (an account that doesn't record trades, its values a balance or cash and positions): when only the account's first value has none, what the other values saved is saved, the first value is other ([PROGRESS.md](../PROGRESS.md#data-this-needs-from-day-one)), and market is the rest. When another value has none (an account that asks for it, left without) or a price or an exchange rate is missing, nothing is saved, only the FX movement of the old value (what it held at the start, each part in its own currency: cash in the account's, a position in its price's) counts as market, and the rest is other.
- **Trades:** saved is the account's deposits, withdrawals, transfers at market value, buys and sales paid from outside the account at their amount, and residuals (a statement's cash that the trades don't explain), each in the period of its date and at its date's rate; a deposit or withdrawal that a `transfer` line of another account in its currency matches, money moved between two of your accounts, converts at the rate of the value of the other account that covers the line instead (that account's first value on or after the line's date, or the period's end without one), as that value's saved does; market is the rest, including dividends, interest and fees ([TRADES.md](../TRADES.md#flows)).

**A wallet's money** ([ACCOUNTS.md](../ACCOUNTS.md#the-wallet)). A `transfer` line of another account in the wallet's currency whose `otherAccount` is the wallet counts in the wallet's balance too, with the opposite sign; the wallet has no line of its own for it. `moneyIn` and `moneyOut` of each count after the first follow from these lines and the wallet's own, and what's missing beyond them is money out.

An account that closes during the period ends at zero: its value on the closing day leaves as saved.

**Staleness.** An account whose latest valuation is older than a threshold (45 days by default, a setting of the app, not of the library) is flagged, unless it holds nothing. For an account that records trades, its latest trade and the day through which you said there were none (`noTradesThrough`) count like a valuation. An account that asks again on a later day (`asksAgain`) isn't flagged before it.

**Check-ins.** A check-in is a date with a valuation, unless each one on it only brought an account up to date between two check-ins (`betweenCheckIns`).

## Canonical layout

The app writes every file the same way, so the same data always gives the same bytes:

- UTF-8 with no byte order mark, two-space indentation, and a newline at the end.
- Object keys sorted by Unicode code point (so `"B"` comes before `"a"`).
- Text is written as is; only `"`, `\` and control characters are escaped (`\n`, `\t`, `\u0007`). Numbers (counts, ages, years) are written in their shortest exact form; amounts are strings (common.schema.json, `decimal`).
- A list or object stays on one line, as `{ "a": "1", "b": 2 }` or `["x", "y"]`, when the whole line fits in **130 columns**, counting indentation, the key and a trailing comma, in characters. Otherwise it's spread over several lines with one member or element per line, each laid out by the same rule. Empty ones are `{}` and `[]`.
- Two exceptions are always spread out: the file's top-level object, and lists of records directly in it (`valuations`, `prices`, `work`, `years`, …), which get one record per line even when they're short.

## Versioning

- `schemaVersion` in `library.json` is 5. Adding optional fields doesn't change it; anything else is a new version, with a migration in the app.
- Versions 1 to 3 were the formats of test versions (version 2 added trades, version 3 dropped the tax systems from plans, [PLANNER.md](../PLANNER.md#the-model-in-brief), version 4 made each account kind record its money one way, [ACCOUNTS.md](../ACCOUNTS.md)). This app has no migration from them: such a library doesn't open, and the error says why.
- Version 4 is the oldest this app upgrades. The upgrade to version 5:
  1. renames account kind `vehicle` to `belongings`, and the statement class `paidBack` to `spending` in import profiles' `rules` and `answers`;
  2. writes a return given by both `real` and `medianReal` with `medianReal` alone, in plans and in the plans that baselines keep: the two keys are exclusive now;
  3. drops a valuation's `flow` on every account that doesn't ask for one (anything but a pension fund, TFR, property or other account recorded as a balance), since what it saved is worked out from the account's records, and renames every other valuation's `flow` to `saved`. A savings value without `interest` whose flow wasn't its change in balance, as one typed before values recorded interest, gets the difference as its `interest`, so what it saved stays the same. An account whose dropped flows weren't its change in balance is named in the upgrade's report;
  4. prices instruments priced from CoinGecko from Yahoo Finance, as the coin's pair in the instrument's currency (`BTC-EUR`), the coin's ticker taken from the instrument's `unit`, its `ticker`, or a CoinGecko symbol written as a ticker (`ETH`). Otherwise the instrument loses its `priceSource`, and the upgrade's report names it.
- Before migrating, the app copies the library into `backups/<yyyy-MM-dd>-v<old>/`. A migration works on the raw JSON of every file, and nothing is written unless every step succeeds.
- An app older than the library opens it read-only: it loads, and every save is refused. A library older than the app is migrated before the app saves anything to it.

## Reading hand-edited files

- A file with a mistake doesn't stop the library from loading. The app lists each problem with the file's path and where in it, like `valuations[2].balance: Expected a decimal such as "1234.56", found "12,5".` or `Line 4, column 3: Expected "," or "}" after a value in an object`.
- A file that can't be read is left out. In a history or headline file only the records that can't be read are left out, and they're kept in the file when the app rewrites it, until you fix them. A file that is left out is copied to `backups/` before the app writes over it or deletes it.
- A `library.json` that exists but can't be read opens the library read-only, as a newer library does: the app would otherwise have only default settings (EUR, no birth date) to save over yours. Fix the file, or restore it from a backup, and open the library again. A folder with no `library.json` at all is how a new library starts.
- A JSON number where text is expected (`"name": 2026`) is read as text, and a whole number written as text where a number is expected (`"endAge": "95"`) as a number.
- The file name wins over the `id` inside the file, and over the `month` inside a history file; the app points out the mismatch.
- A record dated outside its month file stays where it is, and the app points it out. When two records have the same key, the later one in the file is used.
- Records dated before 1900, or more than a year after today, are loaded and pointed out: usually a mistyped year, or a placeholder such as `9999-12-31`.
- JSON files whose names aren't IDs (`My Account.json`) are pointed out, and so are records that refer to accounts, instruments or plans that don't exist.
- A valuation's `moneyIn` or `moneyOut` is loaded and pointed out, and left out of the money in and out summaries, when its account's kind isn't cash or savings, when it has only one of the two, or when either is negative ([PROGRESS.md](../PROGRESS.md#money-in-and-out)). A valuation's `interest` is pointed out, and not used, when its account isn't a savings account.
- Loading points out what each file shows on its own. The checks across files (Tracker's `Library.problems()`: the references and money in and out above, valuations outside an account's dates, debts with a positive balance, check-ins that can't be fully valued, trades that can't be applied as they are) run again after every change, so they follow edits. `retire validate` shows both.

## Merging, saving and undo

How a folder's file that changed on disk since it was read is treated. History and headline files merge **record by record**, matched by their keys: account + date (valuations), account + date + trade ID (trades), account + date + line ID (bank lines), instrument + date (prices), currency pair + date (FX rates), index + date (inflation values), and check-in date (headlines). Other files are taken whole.

- **Saving over a file changed on disk.** Only the files an edit changed are written, and each write compares the file on disk with the version that was last read, so a change made in a text editor meanwhile is never lost. History and headline files: a three-way merge record by record, with the version that was read as the common base. A record changed only on disk keeps the disk's version; one changed only by the edit gets the edit's; one changed on both sides gets the edit's version, unless the edit deleted it, when the changed record is kept. Records added on disk, unknown keys, and records that can't be read are kept; when records changed on both sides, the file is first copied to `backups/<timestamp>-conflict/`. Other files: the edit's version is written, after the file on disk is copied to `backups/<timestamp>-conflict/`; a file the edit deletes is kept instead. Reading, merging and writing a file is one coordinated operation, so a change made meanwhile is merged as well.
- **Unreadable files.** A file that couldn't be read when the library loaded is copied to `backups/<timestamp>-unreadable/` before it's replaced or deleted; unless it's a history or headline file, the new version doesn't keep its unknown keys, which the copy has. `library.json` is never replaced: the settings that would be written are only defaults ([Reading hand-edited files](#reading-hand-edited-files)).
- **Backups.** `backups/<yyyy-MM-dd-HHmmss>-<label>/` (in the device's local time), with the label `import`, `undo-import` (the files as they were before an undo), `fill-history` (*Fill In Past Prices*), `delete-account`, `delete-baseline`, `typed-value` (a balance typed by hand), `starting-estimates` (first launch's round amounts and plan), `replace-estimates` (replacing them after an import), `check-in-number` (a number confirmed in a check-in), `prices` or `settings` (the CLI), `restore` (the files as they were before a backup was restored over them), `conflict` or `unreadable`, and `backups/<yyyy-MM-dd>-v<old>/` for a migration; a second backup with the same name gets `-2`, `-3`, …. Each mirrors the library's layout, with a `backup.json` ([backup.schema.json](backup.schema.json)). After an edit that backs up the files it changes (all of these but `undo-import`, `restore`, `conflict`, `unreadable` and a migration), the files as the edit wrote them are copied to the backup's `result/`. The newest 50 backups are kept, by the timestamp in their names: each new one deletes the older ones, except the backup being restored or undone when it's that backup's `restore` or `undo-import` copy. Migration backups don't count toward the 50 and are never deleted. Folders in `backups/` without a `backup.json` are left alone.
- **Undo import** (`retire import --undo`) compares each file now with the import's `result` and with the copy from before the import. A file unchanged since the import is put back as it was before it, and a file the import created is deleted. In a history or headline file changed since, records unchanged since the import go back to how they were before it (records it added are removed), and records changed since keep their new values. Any other file changed since is left as it is. What was left in place is listed. A backup without `result` is restored as it is, and a backup is only restored into a library with the same `schemaVersion`.

## CSV export

To open the library in a spreadsheet or take it to another app, Settings › Backups › *Export as CSV…* writes a zip of CSV files, and `retire export <folder>` writes them into a folder. The library isn't changed. Every file is UTF-8 and comma-separated, with a header row and CRLF line ends (RFC 4180); dates are `YYYY-MM-DD` and numbers have a `.` and no grouping, as in the library's files. A field with a comma, a quote or a line break is quoted.

| File | One row per | Columns |
| --- | --- | --- |
| `net-worth.csv` | month end | `date`, `currency` (the base currency), `net_worth`, `plan_assets`, `complete` |
| `account-values.csv` | account and month end, while it's open | `date`, `account`, `name`, `currency`, `value` (in the account's currency), `base_currency`, `value_in_base_currency`, `complete` |
| `accounts.csv` | account | `id`, `name`, `kind`, `currency`, `institution`, `country`, `opened`, `closed`, `valuation`, `available_from_age`, `withdrawal_tax_rate`, `in_net_worth`, `in_plans`, `on_budget`, `asset_classes`, `successor`, `tags`, `notes`, `depreciation` |
| `instruments.csv` | instrument | `id`, `name`, `kind`, `currency`, `unit`, `isin`, `ticker`, `asset_classes`, `price_provider`, `price_symbol` |
| `valuations.csv` | valuation | `date`, `account`, `balance`, `cash`, `positions` (how many, in `positions.csv`), `saved` (as recorded), `money_in`, `money_out`, `one_off`, `tax`, `interest`, `note`, `source` |
| `positions.csv` | position in a valuation | `date`, `account`, `instrument`, `quantity`, `cost_basis` |
| `trades.csv` | trade | `date`, `account`, `id`, `type`, `instrument`, `quantity`, `price`, `currency`, `amount`, `fees`, `tax`, `cost`, `ratio`, `settlement`, `note`, `source` |
| `lines.csv` | bank statement line, removed ones too | `date`, `account`, `id`, `amount`, `text`, `class`, `other_account`, `category`, `group` (the category's), `note`, `removed`, `confirmed` (`yes` or `no`), `source`, `parts` (what a line split over categories spent on each, `shopping=-459.8; toys=-120`) |
| `prices.csv` | price | `date`, `instrument`, `price`, `currency`, `source` |
| `fx.csv` | exchange rate | `date`, `base`, `quote`, `rate` (1 base = rate × quote), `source` |
| `inflation.csv` | index value | `date`, `index`, `value`, `source` |

- **The first two are worked out** ([How values are computed](#how-values-are-computed)) at each month end from the first value through the export's date (and on that date when it isn't a month end), rounded to cents. `complete` is `no` where a price or an exchange rate is missing; the value is then what could be valued.
- **The others are what's recorded**, field for field as in the library's files, empty where a field isn't set; their meaning is in the schemas. `asset_classes` reads `bonds=0.4; equity=0.6`, `tags` `a; b`, and the yes/no columns `yes` or `no`.
- Plans, projections and import profiles aren't exported: their files are plain JSON already.
- Read back into a library, the export gives the same export and the same numbers (`ExportRoundTripTests`, in ImporterTests).
- **Worked out again.** `tools/oracle` recomputes the first two files from the others, with what each value saved, money in and out and the savings rate, in Python from this page, [PROGRESS.md](../PROGRESS.md), [ACCOUNTS.md](../ACCOUNTS.md) and [TRADES.md](../TRADES.md) rather than from the Swift code, and compares them with what `retire` prints. CI's Linux job runs it (`make oracle`; its README). It doesn't work out belongings' lost value from their `depreciation` yet.

How this app saves over files changed elsewhere, keeps backups and undoes an import is in [PLAN.md](#merging-saving-and-undo).
