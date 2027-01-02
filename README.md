# Last Monday

A personal net-worth tracker and retirement planner for iPhone, iPad and Mac.

- **Track.** Once a month, record what each account and holding is worth: cash, ETFs, crypto, gold, pension funds, property and debts. You can open and close accounts without losing their history.
- **Plan.** Start from your real numbers and project forward: savings, spending, pensions and windfalls, with thousands of simulated markets. The model is deliberately simple, so every year can be checked by hand: you enter income from work and pensions after tax, a tax rate on investment gains and income, and optionally a wealth tax; accounts such as a pension fund can be locked until an age. It answers one question: *can I retire yet, and if not, when?* Results are estimates from a simplified model, not financial or tax advice. *Export Calculations…* writes every calculation behind an answer, anonymized if you like, to check it or give it to someone else.
- **Your data is yours.** Everything is stored on each device (iPhone, iPad, Mac), encrypted. Turn on sync, and your devices keep each other up to date through your iCloud, a folder you choose or your Nextcloud, end-to-end encrypted, so nobody else can read it, not even Apple ([docs/SYNC.md](docs/SYNC.md)). A readable copy is written every day, and everything exports as CSV. There is no server, no account to create, and no lock-in.

**Status: MVP.** Tracking (accounts, history, trades) from the files of your banks and brokers, prices, the planner, and the iPhone, iPad and Mac app with sync. The `retire` command-line tool does the same from a terminal. Start with [docs/PLAN.md](docs/PLAN.md); to build and contribute, see [CLAUDE.md](CLAUDE.md).

## Getting started

You need a Mac with Xcode 26 and an Apple Developer account (for iCloud).

1. **Once per Mac:** `brew install xcodegen`, and put your Apple Developer team ID (developer.apple.com → Account → Membership details) in your shell's profile:

   ```sh
   export J23N_TEAM=ABCDE12345
   ```

2. **Get the app,** after a fresh clone and after every pull:

   ```sh
   git pull
   xcodegen
   open CanIRetireYet.xcodeproj
   ```

   Then build in Xcode. `xcodegen` generates the project from `project.yml`; it's never committed. Where `Signing.xcconfig` is missing, `xcodegen` also writes your team into it. Git ignores that file, and `xcodegen` never changes one that's there.

   The bundle identifier is j23n's, `com.j23n.caniretireyet`. To build your own copy under another team, add your own to `Signing.xcconfig`, `APP_BUNDLE_IDENTIFIER = com.<yourdomain>.caniretireyet`, and run `xcodegen` again. In Xcode's *Signing & Capabilities*, check that *iCloud* has *CloudKit* with the container `iCloud.<bundle id>`, and that *Push Notifications* is there; the first build with automatic signing registers them.
3. **Run it** on the Mac, your iPhone and your iPad: one app covers all three (in Xcode, pick the device as the run destination). The first launch creates the library on that device. To have it on the others, sign in to the same iCloud account on each. On the first, choose *Settings → Sync → Turn On Sync* and save the recovery code, then *Add a Device*. On each of the others, choose *Join Another Device* and scan or type the code.
4. **Check the price sources once.** The providers are tested against recorded responses; this checks the live services from your network:

   ```sh
   LIVE_PRICE_TESTS=1 swift test --filter PricesTests
   ```

5. **Add your files:** *Add Files…* (⌘⇧I, or drop them on the window) takes CSV files of your banks and brokers, as many as you like and of any time. The app finds out what each is and whose it is, and asks only what it can't know. For a home, a pension fund or a mortgage you can type what they're worth instead, with *Update* on the account ([docs/ACCOUNTS.md, "Typed values"](docs/ACCOUNTS.md#typed-values)). The prices, exchange rates and inflation figures of the past are fetched by themselves; *Fill In Past Prices…* shows what couldn't be.

The command-line tool works on a folder of JSON files ([docs/schema](docs/schema/README.md)), on a Mac or Linux. It doesn't read the app's library:

```sh
swift run retire --help
swift run retire init <folder> --currency CHF --residence CH --birth-date 1985-03-01
swift run retire settings --library <folder>          # --inflation-index sets it
swift run retire import --library <folder> export.csv            # preview; --apply writes
swift run retire import --library <folder> movimenti.csv --account directa   # a broker's export, as trades
swift run retire import statements --library <folder> conto-*.csv deposito-*.csv   # several bank statements
swift run retire trades list directa --library <folder>          # also summary: a year's gains and dividends
swift run retire instruments --library <folder>
swift run retire instruments find vwce --library <folder>    # Yahoo Finance listings; --set <symbol> saves one
swift run retire spending --library <folder>                    # money in and out of cash accounts, savings rate
swift run retire budget --library <folder> --month 2026-11      # one month of the accounts on budget
swift run retire prices --library <folder> --fill-history --dry-run  # past prices; without --dry-run writes
swift run retire plan --library <folder> --years                 # the answer, and the median run by year
swift run retire plan show --library <folder>                    # the plan's inputs
swift run retire plan date 50 --library <folder>                 # what stopping at 50 would take
swift run retire plan debug --library <folder> --anonymize --output report.md   # every calculation, to share
swift run retire plan pace --library <folder>                    # how much you've saved, the last 12 months
swift run retire audit --library <folder> --check                # where the numbers disagree; --amounts adds them
swift run retire audit --library <folder> --explain 2026-09-30   # one check-in account by account
swift run retire audit --library <folder> --json --plan base     # every number the app shows, to diff
swift run retire export <folder> --library <library>     # the library as CSV files
```

Plans, accounts and trades are edited in the app, or in their JSON files by hand ([docs/schema](docs/schema/)). Commands that change the library back up the files first, and take `--dry-run`; most take `--json`. `retire help <command>` says more.


| Document | What it covers |
| --- | --- |
| [docs/PLAN.md](docs/PLAN.md) | Scope, key decisions, architecture, milestones, open questions |
| [docs/schema](docs/schema/) | The library format: a JSON Schema for every file, how values are computed from them, versions, and the CSV export |
| [docs/TRADES.md](docs/TRADES.md) | Accounts that record trades: buys, sells and dividends, average cost, cash, flows, conversion |
| [docs/PLANNER.md](docs/PLANNER.md) | The retirement simulation |
| [docs/research/tax](docs/research/tax/) | Research notes on the Italian, Swiss and German tax systems, kept from an earlier version that modelled them; not used by the app |
| [docs/IMPORT.md](docs/IMPORT.md) | How files are read and added, and importing any spreadsheet by mapping its columns |
| [docs/PROGRESS.md](docs/PROGRESS.md) | Net worth, history and projection together, baselines, actual vs. projected |
| [docs/UI.md](docs/UI.md) | What the app looks like: screens, navigation, charts, iPhone, iPad and Mac |

## License

MIT, see [LICENSE](LICENSE). The CLI uses [Swift Argument Parser](https://github.com/apple/swift-argument-parser) (Apache-2.0).
