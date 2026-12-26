// # CloudSync
//
// The library folder on this device, as the app reads, writes and watches it.
// Sync between devices is DeviceSync's (docs/SYNC.md).
//
// - `LibraryLocator` finds the library folder in Application Support.
// - `LibrarySync` is the actor the app talks to: load, save and reload
//   changed files, all off the main thread and one at a time.
// - `CoordinatedFileAccess` is Storage's `FileAccessing` through
//   `NSFileCoordinator`: coordinated reads, atomic writes and deletes.
// - `LibraryWatcher` reports files changed on disk as an `AsyncStream` of
//   `LibraryChange`s, by comparing modification dates. Its first look is
//   compared with the snapshot taken when the library was loaded
//   (`LibrarySync.loadWithSnapshot()`), so nothing that lands in between is
//   missed.
// - `LibraryLog` logs each step of finding and opening the library
//   (`os.Logger`, category `library`), for Console.
//
// Apple-only code sits inside `#if canImport(Darwin)`. On Linux the same
// API works on plain files (no coordination), so the logic is tested there.
