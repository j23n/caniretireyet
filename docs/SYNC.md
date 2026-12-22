# Encrypted sync

How Last Monday keeps a person's devices in step with end-to-end encryption. [SyncKit](https://github.com/j23n/synckit) does the cryptography, the list of devices, pairing, recovery and merging; its [FORMAT.md](https://github.com/j23n/synckit/blob/main/docs/FORMAT.md) is the specification of what goes into the store. This document says how this app uses it. The code is the `DeviceSync` module (`EncryptedLibrary`); the app's side is `EncryptedSyncStore` and the Encrypted sync screen.

Sync is off until the person turns it on. Until then the app only looks whether another of their devices did.

## What syncs

- **Each library file is one entity**, `file:<path>`, such as `file:history/2026/2026-12.json`. Prices, FX rates and index values in a month file sync like the rest, because the person edits and imports them.
- **Inside a document**, the file's JSON is the map `file`. Record lists are maps keyed by each record's key fields joined with `|`: a month's lines, valuations, trades, prices, FX and index records, a valuation's positions by instrument, and a headline file's headlines. Two devices that add the same record share one entry. Every other list, such as the categories in `library.json`, an import profile's rules or a plan's jobs, stays a list, because the person chose its order.
- **Items of a list** are changed in place (`ListAlignment`), so edits to their fields on two devices merge. Objects with the same `id` are the same item. Without an `id`, an object is the same item when it has the same `name`, or when at least half of its fields are equal. So a job whose pay changes on two devices stays one job.
- **Deleting an object** in a file marks it instead of taking it out: `sync:deleted` in it holds a hash of what it was. If another device edited it at the same time, the contents no longer match the hash, and it stays, with the edit. A list left out of its file has `sync:absent:<key>` beside it, and is back once another device adds something to it.
- **Numbers** are Automerge `F64`. Money and dates are strings already, as in the files.
- **Genesis changes** make the record maps of month files (`file/2`) and headline files (`file/3`); other files only get the map `file` (`file/1`). The tests pin each one's hash. Never change one.
- **Deleting a file** deletes its entity. An edit made on another device that didn't know brings it back.
- **Not synced:** `README.md`, `backups/`, files the app doesn't know, and the app's caches.

## Files and documents

The library stays a folder of plain JSON files on each device, the local library folder, and the app reads and saves it as before.

- **Base copies.** Sync keeps a copy of each file as it last read or wrote it. What differs from it is what the person changed. Only that change goes into the document, field by field, record by record and item by item (`JSONMerge`), so a file that hasn't caught up with its document undoes nothing in it.
- **Writing.** Sync writes a file only while it still is its base copy. A file changed meanwhile waits for the next sync, which brings that change in first. Files still to be written are remembered, so a stop anywhere loses none.
- **A library without `library.json`** counts as missing, not as deleted: it deletes nothing on other devices.
- **Conflicts.** When two devices change the same value at once, every device shows the same one. A record edited on one device and deleted on another stays, and counts as a conflict too. The screen lists them until someone writes another value; saving something else in the file settles nothing.

## Where things are

| What | Where |
| --- | --- |
| The library | The local library folder, `Application Support/<bundle ID>/Library` |
| Sync's state: SyncKit's database, base copies, what's still to be written | `Application Support/<bundle ID>/Sync`, left out of backups |
| Device keys | The Keychain, after first unlock, this device only |
| The store | `Sync/` in the app's iCloud container, beside `Documents/`, so it isn't shown in Files |

The store is a folder of files written with coordinated file access (`StoreFolderAccess`).

## When it syncs

On launch, when the app becomes active, a few seconds after each save, and every minute while the app is open. Then the library store reloads the files that changed.

## Moving a library out of iCloud Drive

A library in iCloud Drive moves once, when the person turns encrypted sync on, on one device, after saving the recovery code. **Its files are never changed**; only the person removes them.

1. The library is open, so every file is downloaded. Its files are read, then copied into the local library folder. Files already there go to `backups/` first.
2. The vault is set up, and everything goes up.
3. Once a sync finished, `MOVED.json` is written beside the plain files. From then on this device opens the local library.
4. Until the plain files are removed, each sync on this device brings in what other devices still change there, the same way as edits to the library's own files.
5. An updated app on another device sees `MOVED.json`, refuses edits to the plain library and offers to join. A new device whose iCloud account has a vault is offered joining instead of onboarding.
6. *Go Back to iCloud Drive* takes the move back: it deletes `MOVED.json` and this device's sync state, and opens the plain library again. When no other device has joined, it deletes the store too. What changed since the move stays in the local library folder.
7. *Remove the Unencrypted Copy* deletes the plain library's files, after a copy of them goes to `backups/`. `MOVED.json` and the README stay.

A library kept only on the device turns on in place.

## Joining, recovering and the library that was there

- **Joining** replaces the library on the device with the one in sync, once all of that has arrived. Its files go to `backups/` first. A device that was removed joins again with the edits it made meanwhile.
- **Both devices show a number**, and the person confirms it on both.
- **Recovering** with the recovery code removes the other devices, and replaces the library the same way.
- **Stopping** anywhere in between leaves the library as it was, or goes on at the next launch.

## Not built

- **Scanning the QR code.** The device in sync shows the code and its QR code; the new device types the code.
- **Keeping some devices when recovering.** SyncKit can; the screen removes all others.
- **A new vault after losing the code.** A person who still has the code can change it on a device. One who lost it can go back to iCloud Drive only while the plain files are there.
