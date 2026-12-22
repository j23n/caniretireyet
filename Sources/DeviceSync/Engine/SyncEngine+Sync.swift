import Automerge
import Foundation
import Model
import Storage

extension SyncEngine {
    // MARK: Library files

    /// The library files on disk that sync: `library.json` and the data
    /// files, not the README, backups or files the app doesn't know.
    func libraryPaths() throws -> [String] {
        try files.listFiles(in: library).filter { LibraryFile(path: $0) != nil }
    }

    /// Brings edits made to the files into their documents: the app's saves,
    /// and edits made by hand.
    func scanLibrary(_ report: inout SyncReport) throws {
        let onDisk = try libraryPaths()
        for path in onDisk {
            let url = library.appendingPathComponent(path)
            guard let data = try? files.readData(at: url) else { continue }
            let sha = data.sha256
            guard state.fileHashes[path] != sha else { continue }
            // A file that can't be read waits until it's fixed; loading the
            // library points it out.
            guard let json = try? CanonicalJSON.parse(data), case .object = json else {
                report.unreadableFiles.append(path)
                continue
            }
            let document = try documentOrNew(path)
            try document.update(to: json, at: now)
            try store(document)
            state.fileHashes[path] = sha
        }
        let present = Set(onDisk)
        for path in state.fileHashes.keys where !present.contains(path) {
            if let document = try document(path) {
                try document.update(to: nil, at: now)
                try store(document)
            }
            state.fileHashes[path] = nil
        }
        try save()
    }

    /// Writes the files of documents that other devices changed. A file
    /// edited since this device last read it is left for the next sync, which
    /// brings that edit in first.
    func writeArrived(_ report: inout SyncReport) throws {
        for path in arrived.sorted() {
            guard LibraryFile(path: path) != nil, let document = try document(path) else { continue }
            let url = library.appendingPathComponent(path)
            let onDisk = files.fileExists(at: url) ? try? files.readData(at: url) : nil
            guard onDisk?.sha256 == state.fileHashes[path] else { continue }
            let wanted = document.json().map { CanonicalJSON.data(for: $0) }
            guard wanted != onDisk else { continue }
            guard try files.replaceData(at: url, ifContentsAre: onDisk, with: wanted) else { continue }
            state.fileHashes[path] = wanted?.sha256
            report.changedPaths.insert(path)
        }
        arrived = []
        try save()
    }

    // MARK: Applying changes

    /// Applies changes to a document. When everything this device had was
    /// already sent, what arrives needn't be sent again.
    func apply(_ changes: Data, to path: String, _ report: inout SyncReport) throws {
        guard LibraryFile(path: path) != nil else { return }
        let isNew = try document(path) == nil
        let document = try documentOrNew(path)
        let before = document.heads.raw()
        let wasSent = isNew || state.published[path] == before
        let conflictsBefore = Set(document.conflicts())
        try document.document.applyEncodedChanges(encoded: changes)
        try record(document, before: before, wasSent: wasSent, conflictsBefore: conflictsBefore, &report)
    }

    func merge(_ bytes: Data, into path: String, _ report: inout SyncReport) throws {
        guard LibraryFile(path: path) != nil else { return }
        let isNew = try document(path) == nil
        let document = try documentOrNew(path)
        let before = document.heads.raw()
        let wasSent = isNew || state.published[path] == before
        let conflictsBefore = Set(document.conflicts())
        try document.document.merge(other: Document(bytes))
        try record(document, before: before, wasSent: wasSent, conflictsBefore: conflictsBefore, &report)
    }

    private func record(_ document: LibraryDocument, before: Data, wasSent: Bool, conflictsBefore: Set<SyncConflict>,
                        _ report: inout SyncReport) throws {
        let after = document.heads.raw()
        guard after != before else { return }
        try store(document)
        if wasSent { state.published[document.path] = after }
        arrived.insert(document.path)
        let new = document.conflicts().filter { !conflictsBefore.contains($0) }
        report.conflicts += new
        state.conflicts = Array((new + state.conflicts).prefix(Self.keptConflicts))
    }

    // MARK: Logs

    /// Applies other devices' logs in order (docs/SYNC.md, "Bodies"). Logs
    /// of a removed device aren't read; its edits up to `lastLog` come from
    /// the snapshot written with its removal. `limits` caps how far a
    /// device's logs are read.
    func readLogs(_ report: inout SyncReport, limits: [String: Int] = [:]) async throws {
        guard let keyring else { throw SyncError.notSetUp }
        let lastLogs = Dictionary(keyring.removed.map { ($0.id, $0.lastLog) }) { first, _ in first }
        var bodies: [String: LogBody] = [:]
        var retriedSnapshots = false
        while true {
            let listed = try await objects.list("log/").compactMap(Self.parseLog)
            var progressed = false, blocked = false
            repeat {
                progressed = false
                blocked = false
                for (writer, logs) in Dictionary(grouping: listed, by: \.device) where writer != device && keyring.isCurrent(writer) {
                    let next = (state.applied[writer] ?? 0) + 1
                    if let limit = limits[writer], next > limit { continue }
                    let candidates = logs.filter { $0.number == next }
                    guard candidates.count <= 1 else {
                        // Two logs with one number: that device's database
                        // went back. Wait for it to start over.
                        let problem = "log/\(writer)/\(next) (twice)"
                        if !report.rejected.contains(problem) { report.rejected.append(problem) }
                        continue
                    }
                    guard let name = candidates.first?.name else {
                        if logs.contains(where: { $0.number > next }) { blocked = true }
                        continue
                    }
                    if bodies[name] == nil {
                        do { bodies[name] = try await open(LogBody.self, name: name, writer: writer).0 } catch is ObjectStoreError {
                            blocked = true
                            continue
                        } catch SyncError.wentBackwards(let what) {
                            if !report.rejected.contains(name) { report.rejected.append(name + " (" + what + ")") }
                            continue
                        } catch is SyncError {
                            // It stops this device's log here, because later
                            // logs build on it.
                            if !report.rejected.contains(name) { report.rejected.append(name) }
                            continue
                        }
                    }
                    guard let body = bodies[name] else { continue }
                    let ready = body.after.allSatisfy { other, number in
                        if other == writer || other == device { return true }
                        if keyring.isCurrent(other) { return (state.applied[other] ?? 0) >= number }
                        // A removed device counts as read up to its
                        // `lastLog` once the snapshot of its removal is in.
                        if let lastLog = lastLogs[other] { return (state.applied[other] ?? 0) >= min(number, lastLog) }
                        return true
                    }
                    guard ready else { blocked = true; continue }
                    for operation in body.operations {
                        guard let path = LibraryDocument.path(ofEntity: operation.entity), let changes = operation.changes else { continue }
                        try apply(changes, to: path, &report)
                    }
                    state.applied[writer] = next
                    try save()
                    bodies[name] = nil
                    report.appliedLogs += 1
                    progressed = true
                }
            } while progressed
            // Logs this device still needs may be in a snapshot by now.
            guard blocked, !retriedSnapshots else { return }
            retriedSnapshots = true
            try await readSnapshots(&report)
        }
    }

    /// What this device read from a removed device past the point where the
    /// others stop is sent again as this device's own edits.
    func dropSurplusFromRemovedDevices() throws {
        guard let keyring else { return }
        let surplus = keyring.removed.filter { (state.applied[$0.id] ?? 0) > $0.lastLog }
        guard !surplus.isEmpty else { return }
        state.published = [:]
        for removed in surplus { state.applied[removed.id] = removed.lastLog }
        try save()
    }

    /// Sends the documents' new changes in this device's log, in parts of
    /// about 1 MB.
    func writeLogs(_ report: inout SyncReport) async throws {
        var operations: [Operation] = []
        var heads: [String: Data] = [:]
        var size = 0
        func flush() throws {
            guard !operations.isEmpty else { return }
            let number = (state.applied[device] ?? 0) + 1
            // The random part is chosen now and kept in the outbox, so sending
            // it again uses the same name.
            let name = "log/\(device)/\(number)/\(UUID().uuidString.lowercased())"
            try enqueue(name, body: body(LogBody(after: state.applied.filter { $0.key != device }, operations: operations)))
            state.applied[device] = number
            state.published.merge(heads) { _, new in new }
            try save()
            operations = []
            heads = [:]
            size = 0
        }
        for path in state.documents.sorted() {
            guard let document = try document(path) else { continue }
            let current = document.heads.raw()
            let sent = state.published[path]
            guard current != sent else { continue }
            let changes = try document.document.encodeChangesSince(heads: sent?.heads() ?? [])
            if size > 0, size + changes.count > Self.logBytes { try flush() }
            operations.append(Operation(entity: document.entity, changes: changes))
            heads[path] = current
            size += changes.count
        }
        try flush()
        try await upload(&report)
    }

    // MARK: Snapshots

    func readSnapshots(_ report: inout SyncReport) async throws {
        for name in try await objects.list("snap/").sorted() {
            guard let body = try await openSnapshot(name, &report) else { continue }
            for entity in body.entities {
                guard let path = LibraryDocument.path(ofEntity: entity.entity) else { continue }
                try merge(entity.document, into: path, &report)
            }
            for (writer, number) in body.covers where writer != device && number > state.applied[writer] ?? 0 {
                state.applied[writer] = number
            }
            try save()
            report.appliedLogs += 1
        }
    }

    func openSnapshot(_ name: String, _ report: inout SyncReport) async throws -> SnapshotBody? {
        do {
            let (body, signer) = try await open(SnapshotBody.self, name: name)
            let firstSeen = state.snapshots.first { $0.name == name }?.at ?? now
            state.snapshots.removeAll { $0.name == name }
            state.snapshots.append(.init(name: name, covers: body.covers, at: firstSeen, signer: signer))
            return body
        } catch ObjectStoreError.notFound { return nil } catch is SyncError {
            report.rejected.append(name)
            return nil
        }
    }

    /// Writes every document into a new snapshot, reads it back, then deletes
    /// the snapshots it covers.
    func writeSnapshot(_ report: inout SyncReport) async throws {
        try await writeLogs(&report)
        let name = "snap/\(UUID().uuidString.lowercased())"
        var entities: [SnapshotEntity] = []
        for path in state.documents.sorted() {
            guard let document = try document(path) else { continue }
            entities.append(SnapshotEntity(entity: document.entity, document: document.save()))
        }
        let snapshot = SnapshotBody(covers: state.applied, at: now, entities: entities)
        try enqueue(name, body: body(snapshot))
        try save()
        try await upload(&report)
        let written = try await open(SnapshotBody.self, name: name, writer: device).0
        guard written.covers == snapshot.covers, written.entities.count == snapshot.entities.count else { throw SyncError.damaged(name) }
        for old in state.snapshots where old.covers.allSatisfy({ $0.value <= snapshot.covers[$0.key] ?? 0 }) {
            try await objects.delete(old.name)
            state.snapshots.removeAll { $0.name == old.name }
        }
        state.snapshots.append(.init(name: name, covers: snapshot.covers, at: snapshot.at, signer: device))
        try save()
    }

    // MARK: Read markers

    func writeSeen(_ report: inout SyncReport) async throws {
        guard let keyring else { return }
        guard state.lastSeen?.applied != state.applied || state.lastSeen?.keyring != keyring.id else { return }
        let number = state.seenNumber + 1
        let seen = SeenBody(applied: state.applied, keyring: keyring.id, at: now, formats: [SyncFormat.version])
        try enqueue("seen/\(device)/\(number)", body: body(seen))
        state.lastSeen = seen
        state.seenNumber = number
        try save()
        try await upload(&report)
        for name in try await objects.list("seen/\(device)/") where Self.parseNumbered(name).map({ $0.number < number }) ?? false {
            try await objects.delete(name)
        }
    }

    func readSeen(_ report: inout SyncReport) async throws {
        guard let keyring else { return }
        let latest = Dictionary(grouping: try await objects.list("seen/").compactMap(Self.parseNumbered), by: \.device)
            .compactMapValues { $0.map(\.number).max() }
        for (writer, number) in latest where writer != device && keyring.isCurrent(writer) && number > state.seen[writer]?.number ?? 0 {
            let name = "seen/\(writer)/\(number)"
            do { state.seen[writer] = .init(number: number, body: try await open(SeenBody.self, name: name, writer: writer).0) }
            catch ObjectStoreError.notFound {} catch is SyncError { report.rejected.append(name) }
        }
        try save()
    }

    // MARK: Tidying up

    /// Writes a snapshot when many logs aren't covered by one, and deletes
    /// what every current device has read.
    func cleanUp(_ report: inout SyncReport) async throws {
        try await readSeen(&report)
        guard let keyring else { return }
        let others = keyring.devices.map(\.id).filter { $0 != device }
        report.quietDevices = others.filter { other in
            state.seen[other].map { now.timeIntervalSince($0.body.at) > Self.quietAfter } ?? false
        }
        func seenByAll(_ writer: String, _ number: Int) -> Bool {
            (state.applied[writer] ?? 0) >= number && others.allSatisfy { (state.seen[$0]?.body.applied[writer] ?? 0) >= number }
        }
        // Snapshots count only from current devices.
        let stored = try await Set(objects.list("snap/"))
        for name in stored where !state.snapshots.contains(where: { $0.name == name }) { _ = try await openSnapshot(name, &report) }
        state.snapshots.removeAll { !stored.contains($0.name) || !keyring.isCurrent($0.signer) }

        let logs = try await objects.list("log/").compactMap(Self.parseLog)
        let newest = state.newestSnapshot
        let uncovered = logs.filter { keyring.isCurrent($0.device) && $0.number > newest?.covers[$0.device] ?? 0 }.count
        let isOld = newest.map { now.timeIntervalSince($0.at) > Self.snapshotAge } ?? true
        if uncovered >= Self.logsBeforeSnapshot || (isOld && uncovered > 0) { try await writeSnapshot(&report) }

        guard let covers = state.newestSnapshot?.covers else { return }
        let limits = Dictionary(uniqueKeysWithValues: keyring.removed.map { ($0.id, $0.lastLog) })
        for log in logs {
            let covered = log.number <= covers[log.device] ?? 0
            if let lastLog = limits[log.device] {
                if (covers[log.device] ?? 0) >= lastLog { try await objects.delete(log.name) }
            } else if covered, seenByAll(log.device, log.number) {
                try await objects.delete(log.name)
            }
        }
        for name in try await objects.list("seen/") where Self.parseNumbered(name).map({ limits[$0.device] != nil }) ?? false {
            try await objects.delete(name)
        }
        try save()
    }
}
