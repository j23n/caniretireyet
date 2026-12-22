/// Which import a bank line or trade came from: the day, the import's own ID,
/// and the device, as `2026-10-31 k3f9q2ab MacBook` (docs/IMPORT.md,
/// "Lines"). The same for everything one import adds. It's one string, so two
/// devices' marks never mix when they sync.
public struct ImportMark: StringValue {
    public let rawValue: String

    public init(rawValue: String) { self.rawValue = rawValue }

    /// A new import's.
    /// - Parameter device: the device's name, when it's known.
    public init(on day: CalendarDate, id: String = TradeID.random().rawValue, device: String?) {
        rawValue = [day.description, id, device?.trimmingWhitespace ?? ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    private var parts: [Substring] { rawValue.split(separator: " ", maxSplits: 2) }

    public var day: CalendarDate? { parts.first.flatMap { CalendarDate(String($0)) } }

    /// The name of the device that imported it.
    public var device: String? { parts.count == 3 ? String(parts[2]) : nil }
}

private extension String {
    var trimmingWhitespace: String {
        let start = drop { $0.isWhitespace }
        return String(start.reversed().drop { $0.isWhitespace }.reversed())
    }
}

extension Library {
    /// Marks the imported lines and trades that `previous` doesn't have as
    /// coming from one import.
    public mutating func markImported(_ mark: ImportMark, since previous: Library) {
        for (month, file) in months where file != previous.months[month] {
            for line in file.lines where line.source == .import && line.importMark == nil && previous.line(line.key) == nil {
                var line = line
                line.importMark = mark
                upsert(line)
            }
            for trade in file.trades where trade.source == .import && trade.importMark == nil && previous.trade(trade.key) == nil {
                var trade = trade
                trade.importMark = mark
                upsert(trade)
            }
        }
    }
}
