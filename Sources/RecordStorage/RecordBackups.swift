import Foundation
import Model

/// A readable copy of the whole library, one JSON file (docs/RECORDS.md,
/// "Backups").
public struct RecordBackup: Hashable, Sendable, Identifiable {
    public var url: URL
    /// The day it's from.
    public var date: CalendarDate
    /// Why it was made, when it isn't the day's, such as `before restoring`.
    public var reason: String?
    public var bytes: Int
    var writtenAt: Date

    public var id: URL { url }
}

/// The backups on this device, in a folder that the device's own backups
/// include. SyncKit's store isn't in those, and nobody can open it without its
/// key, so these bring the library back.
public struct RecordBackups: Sendable {
    /// How many it keeps of the days', and of those made before something.
    public static let kept = 7

    private static let name = "Last Monday "
    private static let ending = ".json"

    public let folder: URL

    public init(folder: URL) { self.folder = folder }

    /// Writes the backup of `date`, in place of an earlier one of that day.
    /// One with a `reason` gets a file of its own.
    @discardableResult
    public func write(_ records: Records, on date: CalendarDate, reason: String? = nil) throws -> RecordBackup {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        var name = Self.name + date.description
        if let reason {
            name += " " + reason
            // Later than all the day's others, also those that went already.
            let numbers = all().filter { $0.date == date }.compactMap(\.reason).compactMap { other in
                other == reason ? 1 : other.hasPrefix(reason + " ") ? Int(other.dropFirst(reason.count + 1)) : nil
            }
            if let last = numbers.max() { name += " \(last + 1)" }
        }
        let url = folder.appendingPathComponent(name + Self.ending)
        try Self.data(of: records).write(to: url, options: .atomic)
        thin()
        guard let backup = Self.backup(at: url) else { throw CocoaError(.fileReadNoSuchFile) }
        return backup
    }

    /// The newest first.
    public func all() -> [RecordBackup] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.compactMap { Self.backup(at: folder.appendingPathComponent($0)) }
            .sorted { one, other in
                if one.date != other.date { return one.date > other.date }
                if one.writtenAt != other.writtenAt { return one.writtenAt > other.writtenAt }
                return (one.reason ?? "").compare(other.reason ?? "", options: .numeric) == .orderedDescending
            }
    }

    private func thin() {
        let all = all()
        for backups in [all.filter { $0.reason == nil }, all.filter { $0.reason != nil }] {
            for old in backups.dropFirst(Self.kept) { try? FileManager.default.removeItem(at: old.url) }
        }
    }

    private static func backup(at url: URL) -> RecordBackup? {
        let file = url.lastPathComponent
        guard file.hasPrefix(name), file.hasSuffix(ending) else { return nil }
        let text = String(file.dropFirst(name.count).dropLast(ending.count))
        guard let date = CalendarDate(String(text.prefix(10))) else { return nil }
        let reason = text.dropFirst(11)
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        return RecordBackup(url: url, date: date, reason: reason.isEmpty ? nil : String(reason), bytes: attributes?[.size] as? Int ?? 0,
                            writtenAt: attributes?[.modificationDate] as? Date ?? .distantPast)
    }

    // MARK: The file

    /// The records as a file that people can read too.
    public static func data(of records: Records) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted, .withoutEscapingSlashes]
        return try encoder.encode(records)
    }

    /// Reads a backup, or a copy that somebody saved elsewhere.
    public static func records(from data: Data) throws -> Records {
        try JSONDecoder().decode(Records.self, from: data)
    }
}
