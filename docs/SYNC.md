# Encrypted sync

How Last Monday keeps a person's devices in step with end-to-end encryption. [SyncKit](https://github.com/j23n/synckit) does the cryptography, the list of devices, pairing, recovery and merging; its [FORMAT.md](https://github.com/j23n/synckit/blob/main/docs/FORMAT.md) is the specification of what goes into the store. Its screens (`SyncKitUI`) are the same in every j23n app; its [README](https://github.com/j23n/synckit#the-screens) describes them. This document says how this app uses both. [RECORDS.md](RECORDS.md#in-the-store) says what the store holds, and how changes made on two devices come together.

The library is in SyncKit's store on each device, with and without sync (the `RecordStorage` module). Sync is off until the person turns it on. It goes through their iCloud, unless they choose another place: a folder that they pick, or their account on a Nextcloud server.

## Where things are

Everything is in `Application Support/<bundle ID>` (`LibraryHome`).

| What | Where |
| --- | --- |
| The library: SyncKit's database and the files that were added, encrypted, with the key in the Keychain | `Store`, left out of the device's backups |
| The readable copies ([RECORDS.md](RECORDS.md#backups)) | `Backups`, in the device's backups |
| An earlier version's folder of files | `Library`, only read |
| Device keys | The Keychain, after first unlock, this device only, under the service `com.j23n.caniretireyet.sync` (SyncKit's `KeychainSecretStore`) |
| The store in iCloud | The person's private CloudKit database, in the container `iCloud.<bundle ID>` and the zone `SyncKit` (SyncKit's `CloudKitObjectStore`) |
| The store in another place | A folder named `Last Monday Sync`, in the folder that the person picked or in their account. Every device looks for this name: never change it. |
| Which place it is | The app's settings, under `SyncKit.place` (SyncKit's `SyncPlaceStore`) |
| An account's list of files (encrypted) and its sign-in | `SyncService`, and the Keychain with the device keys |

- **Another place** is chosen in the steps that turn sync on, or that join another device. To move the library later, the person turns sync off on every device and sets it up again. SyncKit's [README](https://github.com/j23n/synckit#using-it) says how each place works.
  - **Nextcloud** gives the app a password of its own, which opens all of the person's files there. The app uses only its own folder.
  - **Google Drive and OneDrive** aren't offered yet. Each needs a client ID for the app, which goes into `LibraryHome.open(deviceName:deviceKind:)`.
- **Which builds sync.** Only one that's signed for iCloud may use CloudKit, so the app looks first (`CloudAccess`). Any other, such as one that `make` built, keeps its library the same way, and its Sync page says that it can't use iCloud. A test profile in a Debug build can use a folder (`SyncTrial`, `make try-sync`).
- **CloudKit's two environments** never see each other's data: a build from Xcode uses the development one, and one from TestFlight or the App Store the production one. Before the first TestFlight build with sync, turn sync on in a build from Xcode with a library that has a file larger than 200 KB once it's sealed, then choose *Deploy Schema Changes* for the container in the CloudKit Console.

### The vault of the earlier version

Earlier versions synced the files of the library's folder. Their vault has the bundle ID as its app ID. This version can't read it, so its own vaults have another one, `RecordStore.appID`: SyncKit shows a device only the vaults of its app ID. The earlier vault stays in iCloud, encrypted and unused. So sync starts again once: the person turns it on, keeps the new recovery code, and adds their other devices.

## When it syncs

On launch, when the app comes to the front, a few seconds after each save, every minute while the app is in front, and when iCloud says that another device wrote something (a silent push). No other place says so, and the app then finds it when it looks the next time. Then `LibraryStore.takeOverStored(opens:)` works the library out again from the records that changed.

## Setting up

Everything about setting up, adding and removing devices, and the recovery code happens in SyncKit's screens. The app decides where they show:

| Where | What it shows |
| --- | --- |
| The first launch, on a device without a library | `SyncWelcomeView`: *Get Started*, which goes on with first launch, or *Join Another Device*, which comes first when iCloud, or the place in use, has a library. The app waits up to five seconds for that answer. |
| The first page, once the library is more than first launch's rough amounts, and it's only on this device | `SyncOfferView`: *Turn On Sync* or *Not Now*. With sync on, it says there when the storage is full. |
| The bottom of the sidebar, and the row for Sync in Settings | `SyncStatusRow`: how sync is doing. |
| In place of everything, while a device that joined is getting the library | `SyncArrivalView`. |
| Settings, *Sync* | `SyncView`. *Turn Off Sync…* is at its end. |

- **Banners.** *Sync needs you* shows above the first page while edits wait for an answer on the Sync page. The way there has a badge with how many things need one.
- **Without iCloud** the app works on this device, and the Sync page says so. Sync can go through another place then.
- **What two devices changed at once** is settled without asking ([RECORDS.md](RECORDS.md#in-the-store)). Only something that one device deleted and another changed is asked about, on SyncKit's page.
- **What can't be read,** because a newer version wrote it, stays in the store and is named in the banner. The rest works.

## Joining and recovering

- **Joining** a device that has a library asks what should happen to it: add it to the one in sync, or remove it. Either way the app writes a backup first. A device that was in sync before, until it was removed or sync was turned off on it, isn't asked: its library goes along, with what changed there meanwhile.
- **Recovering** with the recovery code works the same way. The person says which devices they still have; the others are removed.
- **Stopping** anywhere in between leaves the library as it was, or goes on at the next launch.

## Turning sync off

*Turn Off Sync…* ends sync on this device. It syncs once more first, so that the other devices get the last changes.

- **The library stays** and can be edited as before. Nothing goes out or comes in any more. What's in iCloud, or in the other place, stays there, encrypted.
- **The other devices** go on. They list this one until someone removes it there.
- **To sync again,** the device joins another one, or uses the recovery code.

## When the store can't be opened

The key to the store is only in this device's Keychain. A device that's restored from a backup has the readable copies, but not the store: the library then comes back from the newest copy, and the app says of which day it is. When the store is there and its key isn't, the app says so and offers *Use the Latest Backup*. The store is then renamed, not deleted.

## Not built

- **Replacing a lost recovery code** without the current one.
