# Encrypted sync

How Last Monday keeps a person's devices in step with end-to-end encryption. [SyncKit](https://github.com/j23n/synckit) does the cryptography, the list of devices, pairing, recovery and merging; its [FORMAT.md](https://github.com/j23n/synckit/blob/main/docs/FORMAT.md) is the specification of what goes into the store. Its screens (`SyncKitUI`) are the same in every j23n app; its [README](https://github.com/j23n/synckit#the-screens) describes them. This document says how this app uses both. The code is the `DeviceSync` module: `EncryptedLibrary`, and `LibrarySyncService`, which the screens work on. The app's side is `EncryptedSyncStore` and `SyncPage`.

Sync is off until the person turns it on. It goes through their iCloud, unless they choose another place: a folder that they pick, or their account on a Nextcloud server. The library is on each device either way: the app never asks where to keep it.

## What syncs

- **Each library file is one entity**, `file:<path>`, such as `file:history/2026/2026-12.json`. Prices, FX rates and index values in a month file sync like the rest, because the person edits and imports them.
- **Inside a document**, the file's JSON is the map `file`. Record lists are maps keyed by each record's key fields joined with `|`: a month's lines, valuations, trades, prices, FX and index records, a valuation's positions by instrument, and a headline file's headlines. Two devices that add the same record, such as a line that's in both their imports, share one entry whose fields merge. The same goes for any object that two devices make at one place, such as a plan's spending. Every other list, such as the categories in `library.json`, an import profile's rules or a plan's jobs, stays a list, because the person chose its order.
- **Items of a list** are changed in place (`ListAlignment`), so edits to their fields on two devices merge. Objects with the same `id` are the same item. Without an `id`, an object is the same item when it has the same `name`, or when at least half of its fields are equal. So a job whose pay changes on two devices stays one job.
- **Deleting an object** in a file marks it instead of taking it out: `sync:deleted` in it holds a hash of what it was. If another device edited it at the same time, the contents no longer match the hash, and it stays, with the edit. A list left out of its file has `sync:absent:<key>` beside it, and is back once another device adds something to it.
- **A value written again** beside another copy of its object, to settle a conflict, has `sync:chosen:<key>` beside it, because the history doesn't show writing the same value again.
- **Numbers** are Automerge `Int` when they're whole, and otherwise strings such as `sync:number:0.04`, so none goes through binary floating point. Money and dates are strings already, as in the files. A string that starts with `sync:` itself has `sync:text:` before it.
- **Genesis changes** make the record maps of month files (`file/2`) and headline files (`file/3`); other files only get the map `file` (`file/1`). The tests pin each one's hash. Never change one.
- **Deleting a file** deletes its entity. An edit made on another device that didn't know brings it back.
- **Not synced:** `README.md`, `backups/`, files the app doesn't know, and the app's caches.

## Files and documents

The library stays a folder of plain JSON files on each device, the local library folder, and the app reads and saves it as before.

- **Base copies.** Sync keeps a copy of each file as it last read or wrote it. What differs from it is what the person changed. Only that change goes into the document, field by field, record by record and item by item (`JSONMerge`), so a file that hasn't caught up with its document undoes nothing in it.
- **Writing.** Sync writes a file only while it still is its base copy. A file changed meanwhile waits for the next sync, which brings that change in first. Files still to be written are remembered, so a stop anywhere loses none.
- **A library without `library.json`** counts as missing, not as deleted: it deletes nothing on other devices.
- **Conflicts.** When two devices change the same value at once, the later one counts on every device, by the clock of the device that wrote it (`LibraryDocument.ranked`). What a line is and its category are the exception: what the person confirmed counts before a suggestion. A record edited on one device and deleted on another stays, and counts as a conflict too. A conflict is settled once someone writes another value or chooses one, also the one that already counts; saving something else in the file settles nothing.

## What the app asks

`SyncReview` sorts what two devices changed at once. It asks about the numbers a person types most: balances, a month's totals, and a plan's amounts and ages. Everything else is settled or worked out. The app shows a value all the same, the one that counts until the person chooses.

| Asked, on Today and the Sync page | Settled, and listed on the Sync page for 30 days |
| --- | --- |
| Two typed balances, or two typed totals for a month. Two or more accounts with different balances on one date are one question: the check-in was done twice. | A month imported on two devices whose lines add up. A balance that the lines confirm isn't asked about. |
| Two amounts or ages in a plan. | Names, notes, colors, trades, what an account holds (its positions), and the plan's and accounts' other settings, a plan's years and phases included: the later one counts. A line's kind and category: the confirmed one counts. What pay is for: the later one counts for each job in each month. |
| A payment that may be in twice ([IMPORT.md](IMPORT.md#lines)). | A record, an account, a plan or an instrument deleted on one device and changed on another: it stays. An account's values are records of their own, so those that nobody changed stay deleted. |

Fetched prices and rates, and what the app writes itself, are neither asked about nor listed. `EncryptedLibrary.settle(_:)` settles a conflict on every device. An answer counts only while the conflict is still there with the values the person saw (`SyncAnswer.basis`), so a late one never replaces another device's answer. The devices' names come from SyncKit, which puts the device's ID in every change.

## Imported on two devices

An import keeps every line of the file, and the balance and the money in and out follow from the lines. So when two devices import the same month:

- **The lines come together.** A line that's in both files is one record, because its ID is made from the line. The rest are added.
- **The amounts are worked out again** right after the files are written and before the app shows them (`EncryptedLibrary.countMergedLines`), for accounts that were on this device and whose lines or balances changed with what came in. A month whose lines add up gets its money in, money out, tax, interest and one-offs from them, as an import writes them.
- **Of two balances, the one the lines add up to counts:** those since the balance before, or else those up to the next one. When that decides nothing, the later one counts, like any other value. A wallet's count is never decided by its lines: two different ones are asked about.
- **Every device does this on its own.** The result depends only on the lines and balances, and two devices that write the same value have no conflict. A device counts the same lines and balances only once, so two versions of the app that count differently can't go on correcting each other.

## Where things are

| What | Where |
| --- | --- |
| The library | The local library folder, `Application Support/<bundle ID>/Library` |
| Sync's state: SyncKit's database (encrypted, with its key in the Keychain), base copies, what's still to be written | `Application Support/<bundle ID>/Sync`, left out of backups |
| Device keys | The Keychain, after first unlock, this device only, under the service `com.j23n.caniretireyet.sync` (SyncKit's `KeychainSecretStore`) |
| The store in iCloud | The person's private CloudKit database, in the container `iCloud.<bundle ID>` and the zone `SyncKit` (SyncKit's `CloudKitObjectStore`) |
| The store in another place | A folder named `Last Monday Sync`, in the folder that the person picked or in their account. Every device looks for this name: never change it. |
| Which place it is | The app's settings, under `SyncKit.place` (SyncKit's `SyncPlaceStore`) |
| An account's list of files (encrypted) and its sign-in | `Application Support/<bundle ID>/SyncService`, and the Keychain with the device keys |

- **Another place** is chosen in the steps that turn sync on, or that join another device. To move the library later, the person turns sync off on every device and sets it up again. SyncKit's [README](https://github.com/j23n/synckit#using-it) says how each place works.
  - **Nextcloud** gives the app a password of its own, which opens all of the person's files there. The app uses only its own folder.
  - **Google Drive and OneDrive** aren't offered yet. Each needs a client ID for the app, which goes into `EncryptedSyncStore.open()`.
- **Which builds sync.** Only one that's signed for iCloud may use CloudKit, so the app looks first (`CloudAccess`). Any other, such as one that `make` built, has no Keychain either, so it has no store: its Sync page says that it can't use iCloud. A test profile in a Debug build can use a folder (`SyncTrial`, `make try-sync`).
- **CloudKit's two environments** never see each other's data: a build from Xcode uses the development one, and one from TestFlight or the App Store the production one. Before the first TestFlight build with sync, turn sync on in a build from Xcode with a library that has a file larger than 200 KB once it's sealed, then choose *Deploy Schema Changes* for the container in the CloudKit Console.
- **The folder it was in.** Development versions kept the store in `Sync/` in the iCloud container. This version doesn't read it, and leaves it there. A device that synced through it goes on in CloudKit by itself, with the same devices and the same recovery code: a store that has lost everything gets it back from any device.

## When it syncs

On launch, when the app comes to the front, a few seconds after each save, every minute while the app is in front, and when iCloud says that another device wrote something (a silent push). No other place says so, and the app then finds it when it looks the next time. Then the library store reloads the files that changed.

## Setting up

Everything about setting up, adding and removing devices, and the recovery code happens in SyncKit's screens. The app decides where they show:

| Where | What it shows |
| --- | --- |
| The first launch, on a device without a library | `SyncWelcomeView`: *Get Started*, which goes on with first launch, or *Join Another Device*, which comes first when iCloud, or the place in use, has a library. The app waits up to five seconds for that answer. |
| The first page, once the library is more than first launch's rough amounts, and it's only on this device | `SyncOfferView`: *Turn On Sync* or *Not Now*. With sync on, it says there when the storage is full. |
| The bottom of the sidebar, and the row for Sync in Settings | `SyncStatusRow`: how sync is doing. |
| In place of everything, while a device that joined is getting the library | `SyncArrivalView`. |
| Settings, *Sync* | `SyncView`, with the app's own sections: what two devices changed at once. *Turn Off Sync…* is at its end. |

- **Banners.** *Sync needs you* shows above the first page while edits wait for an answer on the Sync page. The way there has a badge with how many things need one.
- **Without iCloud** the app works on this device, and the Sync page says so. Sync can go through another place then.
- **How much room it needs** is the size of the library's files without their backups, which never sync (`LibrarySyncService.contents()`).
- **When sync's folder can't be opened**, the Sync page says so, and the library works as usual. When it was copied to another device without the Keychain, it can never be opened: *Set Up Sync Again* deletes it, and the device joins as a new one. The library's files aren't in there.
- **A read-only library** (written by a newer app, or with a broken `library.json`) isn't set up until it can be edited. Any other file that can't be read, or is too large to send, stays on its device until it's fixed; the rest syncs, and a card on the Sync page says so.
- **Size.** SyncKit takes about a million entries in the history of a file's document, where each record, each value and each change of a value counts. A month with 3,000 bank lines has about 30,000, and saving a file adds only what changed. When several devices together go past twice the limit, each may leave something out. The Sync page names the file, which can't sync in this vault any more.

## Joining, recovering and the library that was there

- **Joining** replaces the library on the device with the one in sync, once all of that has arrived. The screens say so first (`joinQuestion()`), and its files go to `backups/`. A device that was in sync before, until it was removed or sync was turned off on it, isn't asked: its library goes along, with what changed there meanwhile (`hasBeenInSync`).
- **Recovering** with the recovery code replaces the library the same way. The person says which devices they still have; the others are removed. It uploads the whole library again under this device's name first, and can be canceled until then.
- **Conflicts that a deletion left** are listed under *Settled for you* with the rest, each with *Remove*, so the shared screens don't ask about them (`returned()`).
- **Stopping** anywhere in between leaves the library as it was, or goes on at the next launch. So does a device that wasn't added on the other one.

## Turning sync off

*Turn Off Sync…* ends sync on this device. It syncs once more first, so that the other devices get the last changes, and writes everything that has come in into the files.

- **The library stays** and can be edited as before. Nothing goes out or comes in any more. What's in iCloud, or in the other place, stays there, encrypted.
- **The other devices** go on. They list this one until someone removes it there.
- **Questions** about what two devices changed go away here. The values that count stay. The other devices still ask.
- **To sync again,** the device joins another one, or uses the recovery code. What changed here while sync was off goes along (`LibraryState.isTurnedOff`).
- **Not while the library is still arriving:** a device that has just joined first gets all of it.

## Not built

- **Replacing a lost recovery code** without the current one.
