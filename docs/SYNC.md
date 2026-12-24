# Encrypted sync

How Last Monday keeps a person's devices in step with end-to-end encryption. [SyncKit](https://github.com/j23n/synckit) does the cryptography, the list of devices, pairing, recovery and merging; its [FORMAT.md](https://github.com/j23n/synckit/blob/main/docs/FORMAT.md) is the specification of what goes into the store. This document says how this app uses it. The code is the `DeviceSync` module (`EncryptedLibrary`); the app's side is `EncryptedSyncStore` and `EncryptedSyncScreen`.

There is one way to sync, it's always on, and there's no switch. Where the sealed objects are kept is behind SyncKit's `ObjectStore`, so another place than iCloud can be added without changing anything else here.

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

| Asked, on Today and the Sync screen | Settled, and listed on the Sync screen for 30 days |
| --- | --- |
| Two typed balances, or two typed totals for a month. Two or more accounts with different balances on one date are one question: the check-in was done twice. | A month imported on two devices whose lines add up. A balance that the lines confirm isn't asked about. |
| Two amounts or ages in a plan. | Names, notes, colors, trades, what an account holds (its positions), and the plan's and accounts' other settings, a plan's years and phases included: the later one counts. A line's kind and category: the confirmed one counts. |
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
| Device keys | The Keychain, after first unlock, this device only |
| The store | `Sync/` in the app's iCloud container, beside `Documents/`, so it isn't shown in Files |

The store is a folder of files written with coordinated file access (`StoreFolderAccess`). A store that has lost everything gets it back from any device, so a folder that can't be read must not look empty: while the iCloud container is gone, such as after signing out of iCloud, or a folder in it can't be listed, sync stops with an error and tries again later. When only `Sync/` is missing in the container, it does count as empty: that's how a new library starts, and how it looks after someone deletes the app's data in iCloud. A device that sees this too early, because iCloud Drive hasn't listed the folder yet, puts back the list of devices, under the same names and with the same contents, and an encrypted copy of the library under a new name. When the store's own files show up, nothing changes: both hold the same library, and the next copy that a device writes replaces them. A file that iCloud Drive hasn't downloaded after a minute ends that sync too. The download goes on.

## When it syncs

On launch, when the app becomes active, a few seconds after each save, and every minute while the app is open. Then the library store reloads the files that changed.

## Setting up

A device can't sync before the person has saved the recovery code or let it join, so the app asks for that before anything else (`SyncSetup`, shown by the root view):

| This device | What it shows |
| --- | --- |
| Someone new | First launch as before. After its last step: *Save your recovery code*. |
| Updated from a version without encrypted sync, first device | *Save your recovery code*, then the library moves (below). |
| Updated, and another device moved the library already | *Add this device*: a code from the other device, or the recovery code. *Look at This Device's Library* opens it read-only until the next launch. |
| New, and iCloud has a synced library | *Add this device* instead of onboarding. The app asks iCloud for a few seconds first (`LibraryLocator.containsSyncedLibrary`). |
| Without iCloud Drive | Nothing. The library works on this device. The app looks again whenever it becomes active. A device that synced before says *Sync is paused*. |
| Removed on another device | The library stays and can be edited. A banner says that it doesn't sync, and the screen offers to join again with those edits. It keeps looking, and syncs again by itself if the removal is undone. |
| Neither another device nor the recovery code left | *Start Again* sets up another vault with the library on this device, or with a new one. |

- Edits are refused while a device should join and hasn't, because joining replaces its library.
- When setting up fails, *Try Again Later* opens the library as before. The next launch asks again.
- A device that can't tell whether iCloud has a vault doesn't set one up. It asks iCloud for a few seconds first.
- When sync's folder was copied to another Mac without the Keychain, that Mac can't read it. It deletes the folder and joins as a new device. The library's files aren't in there.
- When two devices set up at the same time, both say so, and one joins the other.
- When a library was started on this device while iCloud Drive was off, and iCloud Drive has another one, the screen offers to use that one instead.
- A read-only library (written by a newer app, or with a broken `library.json`) isn't set up until it can be edited. Any other file that can't be read, or is too large to send, stays on its device until it's fixed; the rest syncs.
- **Size.** SyncKit takes about a million entries in the history of a file's document, where each record, each value and each change of a value counts. A month with 3,000 bank lines has about 30,000, and saving a file adds only what changed. When several devices together go past twice the limit, each may leave something out: `LibrarySyncReport.tooLargeFiles`, which the Sync screen names. That file can't sync in this vault any more.

## Moving a library out of iCloud Drive

A library in iCloud Drive moves once, on one device, after the person saved the recovery code. **Its files are never changed**; only the person removes them.

1. The library is open, so every file is downloaded. Its files are read, then copied into the local library folder. Files already there go to `backups/` first.
2. The vault is set up, and everything goes up.
3. Once a sync finished, `MOVED.json` is written beside the plain files. From then on this device opens the local library.
4. Until the plain files are removed, each sync on this device brings in what other devices still change there, the same way as edits to the library's own files.
5. An updated app on another device sees `MOVED.json`, refuses edits to the plain library and offers to join.
6. *Restore This Library* puts the plain files back as the library on every device, after a copy of the library as it is goes to `backups/`. The plain files stay. An older version of the app opens the local library folder, and can switch to the plain library in iCloud Drive.
7. *Remove the Unencrypted Copy* deletes the plain library's files, after a copy of them goes to `backups/`. `MOVED.json` and the README stay.

A library kept only on the device is set up in place.

## Joining, recovering and the library that was there

- **Joining** replaces the library on the device with the one in sync, once all of that has arrived. Its files go to `backups/` first. A device that was removed joins again with the edits it made meanwhile.
- **Both devices show a number**, and the person confirms it on both.
- **Recovering** with the recovery code removes the other devices, and replaces the library the same way. It uploads the whole library again under the new device's name first, and can be canceled until then. When two devices removed each other, the person picks the list of devices to go on with.
- **A removed device that's back.** When its removal crossed another change to the devices, or it added a device itself, nobody can tell whether it may stay. Each device that notices sends nothing and asks: a banner on Today, and *Yes, Keep It* or *No, Remove It* on the Sync screen. When two devices removed each other, a third one asks about both.
- **A recovery code changed on two devices at once** leaves two lists of devices. After the missing ones are added again, *Keep This List* settles it.
- **Changes that don't arrive.** When something another device wrote, also a removed one, hasn't arrived after three days, the Sync screen names that device.
- **Stopping** anywhere in between leaves the library as it was, or goes on at the next launch.

## Not built

- **Scanning the QR code.** The device in sync shows the code and its QR code; the new device types the code.
- **Keeping some devices when recovering.** SyncKit can; the screen removes all others.
- **Replacing a lost recovery code** on a device that still syncs. Changing it needs the current one.
- **Choosing where the data is kept.** It's always the app's iCloud container.
