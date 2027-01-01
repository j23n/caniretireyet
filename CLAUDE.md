@.apple-ci/claude/j23n.md
@.apple-ci/claude/apps.md
@.apple-ci/claude/synckit.md

# Last Monday

Guidance for engineers and AI sessions working in this repository, after the shared j23n rules above. Start with [docs/PLAN.md](docs/PLAN.md); the file format is defined by the JSON Schemas in [docs/schema](docs/schema/).

**Names.** People see the app as *Last Monday*; "Can I retire yet?" is the question it answers and can appear in copy. The built app is *Last Monday* too: its bundle and executable (`Last Monday.app`, `Last Monday Widgets.appex`, `PRODUCT_NAME` in project.yml). The code keeps the name CanIRetireYet: the repository, the Xcode project, targets, scheme and Swift modules (`CanIRetireYet`, `PRODUCT_MODULE_NAME`), the bundle IDs, iCloud container and App Group (`com.j23n.caniretireyet`), the URL scheme and in-app purchase IDs, and the `retire` CLI. Never rename those: signing, people's iCloud data, placed widgets and purchases depend on them.

## Build and test

```sh
swift build
swift test
swift test --filter ModelTests          # one test target
swift run retire --help                 # the CLI
make test                               # the same through make, as on every j23n app
make build                              # the app for the iOS Simulator and the Mac (a Mac only)
```

- **This app's own `make` targets:** `make screenshots` takes a picture of each screen, and `make screenshots-us` the US ones for the website and the App Store; `make ci-macos-app` is a pull request's Mac run; `make oracle` works the export's numbers and the planner's deterministic run out again in Python and compares them with `retire`'s (`tools/oracle`, its README), and `make ci-linux` runs it after the tests. `make test-app` runs the app's unit tests (`App/Tests`, `CanIRetireYetTests`) on the Mac, and `make open-mac-app` checks that the Mac app opens.
- **Cloud sessions (Linux):** the Swift toolchain is in `/opt/swift/usr/bin`, not on the PATH. Prefix every shell command that uses Swift with `export PATH=/opt/swift/usr/bin:$PATH;`. Keep the default build directory (`.build`).
- **Automerge on Linux:** automerge-swift ships its Rust core prebuilt for Apple platforms only. On Linux, run `make automerge-linux` (or `tools/automerge-linux/setup.sh`) once before `swift build`; it needs `cargo` and the headers of zlib and SQLCipher (`zlib1g-dev`, `libsqlcipher-dev`), and `make test` runs it for you. A build there takes automerge-swift's pin out of `Package.resolved`, because it uses a local copy: don't commit that.
- **`Package.resolved` is what Xcode writes:** it also pins FeedbackKit, which only `project.yml` names. Without that pin, opening the project changes the file, and a changed file can stop `git pull`. A new FeedbackKit revision goes in both files. `swift build` and `swift test` take the pin out, on a Mac too: don't commit that.
- **The app** can only be built on a Mac: `git pull`, `xcodegen`, then a build in Xcode of `CanIRetireYet.xcodeproj`, generated from `project.yml` at the root; the app's files are in `App/`. CI (`.github/workflows/ci.yml`) builds and tests the package on Linux on every push, and builds the app with its widgets for the Mac and runs the app's unit tests on a pull request labeled `ci:mac` (`make ci-macos-app`), and for the iOS Simulator on one labeled `ci:ios` (`make build-ios`; the review adds it when iPhone-only code changes); on `main` and by hand the Mac also builds for the iOS Simulator and runs CloudSync's tests, the only package tests with Apple-only code (`make ci-macos`). Its screenshots job (`make screenshots`) runs the screen tests (`App/ScreenTests`), which draw each screen on the Mac and iPhone and iPad simulators, and uploads the pictures (App/README.md, "Screenshots"). It runs only when someone asks: by hand with *Take screenshots* ticked, or on a pull request they label `ci:screenshots`. Claude's review never adds that label.
- **TestFlight:** pushing a `v*` tag on `main` uploads the app to TestFlight (`.github/workflows/testflight.yml`, apple-ci's README, "TestFlight"); the tag's version becomes `MARKETING_VERSION`. It signs with the owner's secrets, so only the owner pushes such a tag.
- `swift build` and `swift test` must pass with no warnings in our code before every commit.
- **Stale builds:** after a change to a stored property of a Model type, an incremental build can link stale objects. The symptom is an "undefined reference" linker error, or a test crashing with signal 11 while releasing that type. `rm -rf .build` and rebuild before looking for a code bug.
- **`site/`** is the website on GitHub Pages: the landing page, privacy policy, terms and support page, in plain HTML (its README). `.github/workflows/pages.yml` publishes it from `main`. A change to what the app sends or stores updates the privacy policy too.
- **`tools/statement-backfill/`** is a one-off Python script that reads PDF statements with a local model into CSVs for `retire import` (its README). It isn't part of the package or CI; its tests run with `python3 -m unittest` there.
- **App changes are checked only by CI's macOS job.** Its `xcodebuild -quiet` log ends with the compiler errors.

## Branches

- Branch names follow the shared rule, such as `progress-account-transfers` or `iphone-strip-swipe`.
- **Cloud sessions** are assigned a branch like `<name>/<two random words>-<suffix>`. Don't push to it: before the first push, create a branch named after the work and push there instead. This is standing permission to use that branch in place of the assigned one.
- A cloud session can't delete or rename a branch on GitHub (the proxy refuses deletions), so choose the name before the first push.

## Module map

| Module | What it is | Depends on |
| --- | --- | --- |
| `Model` | The library's data model: every file type, decimals, dates, IDs, `Library`; the answer to "can I retire yet?" (`RetirementAnswer`) and its one readiness rounding (`Readiness`); the counts and lists every module writes in sentences (`Wording`), and how long something takes (`StopWords`); the records the app will save and the library worked out from them (`Records`, docs/RECORDS.md). **Shared contract.** | — |
| `Tracker` | Net-worth math: `Valuator` (values on a date), series, breakdowns, flows; trades (`TradeLedger`: holdings, average cost, gains; converting and editing); the CSV export (`CSVExport`); what the Files page shows (`FilesOverview`, `FileLanes`); the charts' values and value scale (`ChartPoint`, `AmountScale`), the history chart (`HistoryChartData`, `HistoryRange`, `FutureHorizon`), Trends' money in and out (`PlanMoneyInOut`), and the budget's months (`BudgetMonth`, `BudgetYear`, `FillingUp`) | Model |
| `Storage` | Library folder ⇄ `Library`: JSON writer, validation, migrations, merging | Model |
| `Importer` | CSV reading, format detection, column mapping, import profiles; reading any added file by itself into a record, with its account and what's new in it (`Files/`, docs/IMPORT.md, "Adding files in the app") | Model |
| `Prices` | Price, FX and inflation-index providers | Model |
| `Planner` | Simulation engine (docs/PLANNER.md): income after tax, two tax rates set by hand, no tax law; the results the app keeps and shows (`PlanResults`) and the one rule that picks the answer shown (`LatestAnswer`); Progress and Trends' year-by-year backend (`PlanProgress`, `PlanProgressYear`, `PlanTrends`); the plan screen's math (`PlanChaptersModel`, `PlanMilestones`, `PlanWhatIfModel`, `PlanTargetMixModel`, `PlanOnTrack`); the money scale the app's strips (the plan's chapters, Progress's years) are fitted to (`StripFit`, `PlanStripScale`) | Model, Tracker |
| `CloudSync` | The library's folder on the device: finding it, file coordination, change watching; it keeps its name, but sync is `DeviceSync`; Apple-only code inside `#if canImport(Darwin)` | Model, Storage |
| `DeviceSync` | End-to-end encrypted sync between devices (docs/SYNC.md) with SyncKit (j23n/synckit), which does the cryptography, devices and merging: the library folder read into and written from one Automerge document per file (`EncryptedLibrary`, `LibraryDocument`), and what SyncKit's shared screens ask of the app (`LibrarySyncService`); a month's amounts worked out again from its lines after a merge | Model, Storage, Tracker; SyncKit and its SyncKitUI, automerge-swift |
| `RecordStorage` | The records in SyncKit's encrypted store, which the app keeps its library in (docs/RECORDS.md, "In the store"): `RecordStore`, what SyncKit's shared screens ask of the app (`RecordSyncService`), the daily backups (`RecordBackups`), and the folder of an earlier version as records (`LibraryConversion`) | Model, Storage, Tracker; SyncKit and its SyncKitUI, automerge-swift |
| `Glance` | What the widgets show: a snapshot of net worth, the plan's answer, the latest month's budget, which the app writes into the App Group and the widget extension reads (`GlanceFile`); deep links; the words the app's screens share with them (`GlanceText`: the confidence, months); short amounts for a chart's callout (`ShortAmount`: `12.3M`) | Model, Tracker |
| `TestSupport` | Test helpers and the made-up example library (`Fixtures`), with a US one in dollars (`ExampleLibraryUS`) — tests only, not a product; the app bundles both folders for its previews and screen tests (`PreviewLibrary`) | Model |
| `RetireCLI` | The `retire` commands (Swift Argument Parser), a library so `RetireCLITests` can run them | Model, Tracker, Storage, Importer, Planner, Prices |
| `retire` | Command-line tool: the executable that starts `RetireCLI` | RetireCLI |
| `App/` | SwiftUI app for iPhone, iPad and Mac, and its widgets (`App/Widgets`, a WidgetKit extension) (XcodeGen) | all library products; the widgets Model and Glance; SyncKitUI (j23n/synckit), sync's shared screens; FeedbackKit (j23n/feedbackkit), in Debug builds only (App/README.md, "Feedback") |

Rules:

- Dependencies only point the way the table says. Add a new edge only with a reason, in `Package.swift`'s `libraries` table. Test targets that need more (e.g. `ImporterTests` checks imported trades with Tracker's `TradeLedger`) list it in its `testDependencies` table.
- `Model` depends on nothing.
- Only `CloudSync` and `App/` may use Apple-only frameworks. Everything else builds and tests on Linux.
- No third-party dependencies in the library modules (Foundation only). The CLI may use Swift Argument Parser. `DeviceSync` and `RecordStorage` may use SyncKit, and swift-crypto and automerge-swift, which SyncKit uses. SyncKit is pinned to a revision, in `Package.swift`, `Package.resolved` and `project.yml`; what it stores is a format, so a newer revision that changes it needs a migration once a release has shipped.

## Shared contract: Model

Every other module builds on `Model`, and the app and the CLI read and write the library's files through it, so change their public API with care:

- **Until the first public release (1.0)**, the API may also shrink: removing or renaming something public, or dropping a field or a compatibility path for versions that never shipped, is allowed when the commit message says why and every caller (Sources, App, Tests, docs) is updated in the same change. Files that existing libraries contain must still load: what a library may hold stays readable (an unknown key survives, an unknown open-enum value decodes), or a migration in Storage converts it.
- **From 1.0 on, additive changes only:** new types, new optional fields, new cases on open enums, new methods, new protocol requirements *with default implementations*. Never rename, remove or change the meaning or type of anything public.
- **State the reason in the commit message** of any commit that changes `Sources/Model` (e.g. "Model: add `Account.iban` (optional), needed by the RW helper").
- A change to the file format updates its JSON Schema in docs/schema first: the schemas are the format's definition (`JSONSchemaTests` fails until the schema and the Model's `knownKeys` agree). Also docs/schema/README.md where cross-file rules change (or PLANNER.md, IMPORT.md, PROGRESS.md for behavior), the example library, and the round-trip tests. Adding optional fields keeps `schemaVersion`; anything else is a new schema version with a migration in Storage.

## Conventions

- **Money types.** `Decimal` in `Model` and `Tracker` (and Storage, Importer, Prices); decimals are written to JSON as strings in their shortest exact form (`"1500"`, `"0.1"`) and read from strings or numbers, never through `Double`. Use the container helpers `decodeDecimal(forKey:)`, `decodeDecimalIfPresent(forKey:)`, `encodeDecimal(_:forKey:)`. `Double` in `Planner`: the simulation is an estimate.
- **Dates.** `CalendarDate` (`"YYYY-MM-DD"`) and `YearMonth` (`"YYYY-MM"`); no time zones in the model. Convert a `Date` only at the edges (`CalendarDate(date, in: timeZone)`). `CalendarDate("2026-09-30")` with a literal is a literal (it traps if invalid); parse user input from a `String` variable, which returns an optional.
- **Open enums.** Every "kind"-like field is a `RawRepresentable` string struct conforming to `OpenEnum`, with static constants, so values written by a newer app still decode. Typed IDs (`AccountID`, `InstrumentID`, `PlanID`, …) are `SlugID` string structs. Don't add Swift `enum`s for values stored in files.
- **Defaults are computed, not stored.** Stored properties mirror the JSON exactly (optional when the key is optional); defaults from the docs are computed properties, usually named `effective…` (`plan.effectiveEndAge`) or by what they answer (`account.valuationMode`, `account.includedInPlan`). Files stay minimal: empty collections and empty sections are left out.
- **Unknown keys survive.** Every JSON object type with fixed keys exposes `static var knownKeys`; Storage keeps other keys when it rewrites a file. Free-form objects are `[String: JSONValue]`.
- **Records have keys.** `Valuation.key` (account + date), `Trade.key` (account + date + trade ID), `PriceRecord.key`, `FXRecord.key`, `IndexRecord.key`, `Headline.key`; keys sort by date, then ID, which is the order records are written in.
- **Trades accounts.** An account with `"valuation": "trades"` gets its holdings from its trades (docs/TRADES.md). Read what an account holds with `Valuator.snapshot(of:on:)` or `holdings(of:on:)`, not from its latest valuation's `positions`, which for such an account are only a reconciliation check.
- **Files.** One type family per file; public API has short doc comments.
- **Tests.** One test target per module (`<Module>Tests`), each depending on `TestSupport`. Use `Fixtures.exampleLibrary()` for a ready `Library` without depending on Storage. The app's own logic that the package can't reach is tested in `App/Tests` (`CanIRetireYetTests`, `@testable import CanIRetireYet`, `make test-app`). `CategoryColorTests` in `GlanceTests` checks the contrast of the categories' color sets (`App/Resources`) on Linux.
- **Hiding amounts** is SwiftUI's redaction, one mechanism for the eye button, the widgets on a locked device and feedback screenshots (App/README.md, "Hiding amounts"). An amount on its own is `.privacySensitive()` (`AmountText`, `.privacySensitiveAmount()`); a sentence with amounts in it is an `AmountSentence`, drawn by `AmountSentenceText`, never `.privacySensitive()` as a whole. A view asks `redactionReasons.hidesAmounts`. Fields you type into stay unmarked.
- **Feedback screenshots.** FeedbackKit's `.privacySensitiveViews` redaction hides only the views marked `.privacySensitive()` and the text in text fields; the app's own text (labels, headers, footers, buttons, empty states) stays readable (App/README.md, "Feedback"). Amounts are marked always. The rest of the person's data (names they chose or imported, their records' dates, notes, the plan's ages and years, a chart) is `.privacySensitiveInFeedback()`, redacted only while a screenshot is taken, so the eye still hides amounts alone, the amounts inside it too; a new view that shows such data must be marked. A sentence (`AmountSentenceText`) hides its words in a screenshot too. A title with the person's data is `.personalNavigationTitle(_:hidden:)`, and a picker, date picker or menu the system draws with it `.personalControl()`. Never mark a view that shows the person's data `.unredacted()`.
- **Made-up data only.** Never commit real financial data, real account numbers or personal details. The example library (`Sources/TestSupport/Resources/ExampleLibrary/`) is fake; keep it valid against the schemas (the tests check), and when you change it, keep the tests that check its totals in step. The app's previews and screen tests show it too. The US example library (`Sources/TestSupport/Resources/ExampleLibraryUS/`), for the US screenshots, follows the same rules; the round-trip and schema tests check it too.
