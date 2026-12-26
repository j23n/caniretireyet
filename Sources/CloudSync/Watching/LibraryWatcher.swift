import Foundation

/// Watches a library folder for files changed on disk, by comparing
/// modification dates every few seconds, and reports them as a stream of
/// ``LibraryChange``s.
///
/// Changes the app makes itself are reported too; reloading them is
/// harmless. Watchers live on the main actor; stop one before dropping it.
@MainActor
public final class LibraryWatcher {
    public let root: URL
    /// Time between two looks at the folder.
    public let interval: Duration
    private var task: Task<Void, Never>?
    private var continuation: AsyncStream<LibraryChange>.Continuation?

    public init(root: URL, interval: Duration = .seconds(3)) {
        self.root = root
        self.interval = interval
    }

    /// Starts watching (stopping a previous run first). Changes arrive on
    /// the stream until ``stop()``, which finishes it.
    ///
    /// `baseline` is the folder as it was when the library was loaded (see
    /// `LibrarySync.loadWithSnapshot()`): the first look reports every file
    /// changed since, so a change that landed between loading and watching
    /// isn't missed.
    public func start(since baseline: FolderSnapshot) -> AsyncStream<LibraryChange> {
        stop()
        let (stream, continuation) = AsyncStream<LibraryChange>.makeStream()
        self.continuation = continuation
        let root = root
        let interval = interval
        task = Task.detached(priority: .utility) {
            var previous = baseline
            while !Task.isCancelled {
                let current = FolderSnapshot.scan(root)
                let change = current.changes(since: previous)
                previous = current
                if !change.isEmpty { continuation.yield(change) }
                try? await Task.sleep(for: interval)
            }
        }
        return stream
    }

    /// Stops watching and finishes the stream.
    public func stop() {
        task?.cancel()
        task = nil
        continuation?.finish()
        continuation = nil
    }
}
