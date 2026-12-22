# Encrypted sync

How Last Monday keeps a person's devices in step with end-to-end encryption. The format, the cryptography and the rules every app follows are in j23n/apple-ci's [docs/encrypted-sync.md](https://github.com/j23n/apple-ci/blob/main/docs/encrypted-sync.md), format 1. This document says how this app applies it and where it differs. The code is the `DeviceSync` module; the app's side is `EncryptedSyncStore` and the Encrypted sync screen.

## What syncs

- **Each library file is one entity**, `file:<path>`, such as `file:history/2026/2026-12.json`. Prices, FX rates and index values in a month file sync like the rest, because the person edits and imports them.
- **The library stays a folder of plain JSON files on each device**, the local library folder. The app reads and saves it as before. A sync brings what changed in the files into their documents, sends it, applies what other devices sent, and writes the files they changed. A file changed on disk since sync last read it waits for the next sync, which brings that change in first.
- **Inside a document**, the file's JSON is the root map. Record lists are maps keyed by each record's key fields joined with `|`: a month's lines, valuations, trades, prices, FX and index records, a valuation's positions by instrument, and a headline file's headlines. Every other list, such as the categories in `library.json` and an import profile's rules, stays a list: the person chose its order. Two devices that add the same record share one entry.
- **Numbers** are Automerge `F64`. Money and dates are strings already, as in the files.
- **Genesis changes** make the record maps of month files (`file/2`) and headline files (`file/3`); other files need none (`file/1`). The tests pin each one's hash.
- **Deleting a file** sets the document's `deleted` flag. A deletion and an edit made at the same time on two devices merge like any two edits. Nothing is erased below the document, and there are no tombstones.
- **Not synced:** `README.md`, `backups/`, files the app doesn't know, and the app's caches.

## Where things are

| What | Where |
| --- | --- |
| The library | The local library folder, `Application Support/<bundle ID>/Library` |
| Sync's state: documents, outbox, what was last brought in from a plain library | `Application Support/<bundle ID>/Sync`, excluded from backups |
| Device keys, and recovery codes while one is being changed | The Keychain, after first unlock, this device only |
| The store | `Sync/` in the app's iCloud container, beside `Documents/`, so it isn't shown in Files |

The store is a folder of files written with coordinated file access. iCloud Drive can't refuse to create a name that exists, which the format allows for: keyring versions are named by their hash, logs carry a random part, and pairing messages are checked by both sides.

## When it syncs

On launch, when the app becomes active, a few seconds after each save, and every minute while the app is open. A sync that changed files asks the library store to reload them.

## Moving to encrypted sync

A library that is in iCloud Drive moves once, when the person turns encrypted sync on, on one device, after saving the recovery code:

1. The library is open, so every file is downloaded. Its files are copied into the local library folder; files already there go to `backups/` first.
2. The vault is set up, and the first snapshot is written and read back.
3. `MOVED.json` is written in the iCloud Drive folder. From then on this device opens the local library.
4. Until the plain files are removed, each sync on this device brings in what other devices still change there: the difference between each file and the copy last brought in, merged record by record into the document as it is now.
5. An updated app on another device sees `MOVED.json`, refuses edits to the plain library and offers to join. A new device whose iCloud account has a vault is offered joining instead of onboarding.
6. Once every device has joined, *Remove the Unencrypted Copy* deletes the plain library's files, keeping `MOVED.json` and the README. iCloud Drive keeps deleted files in Recently Deleted for 30 days.

A library kept only on the device turns on in place: step 1 isn't needed.

## Where this app differs

- **No closing a vault.** "Losing the recovery code" isn't built: a person who lost the code changes it while they still have a device. A vault that another app version closed can be reopened with the recovery code.
- **No QR scanning yet.** The offering device shows the code and its QR code; the new device types the code.
- **Recovery removes every other device.** The engine can keep some (`recover(with:keeping:)`); the screen doesn't offer it yet.
- **Two vaults.** For a day after setting up, each sync looks for another vault. The screen then says so, and if the other one wins, offers to join it with a code, keeping this library's changes.
