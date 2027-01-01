import Foundation
import Importer
import Model
import Tracker

/// The files' words (UI.md, "Files"): days, and the one line each account has.
struct FilesWords {
    var today: CalendarDate
    var locale: Locale = .current

    // MARK: Days

    /// "Jan 13", with the year for a day a year or more ago.
    func day(_ date: CalendarDate) -> String {
        date.dateValue.formatted(isLongAgo(date) ? .dateTime.day().month(.abbreviated).year().locale(locale)
            : .dateTime.day().month(.abbreviated).locale(locale))
    }

    /// "Dec 1 – 9", "Oct 1 – Jan 8", "Jan 1, 2025 – Jan 13, 2026".
    func days(_ first: CalendarDate, _ last: CalendarDate) -> String {
        guard first < last else { return day(first) }
        var style = Date.IntervalFormatStyle(locale: locale).day().month(.abbreviated)
        if isLongAgo(first) { style = style.year() }
        return (first.dateValue..<last.dateValue).formatted(style)
    }

    private func isLongAgo(_ date: CalendarDate) -> Bool { date.adding(months: 12) <= today }

    /// "Last added Dec 2", "Last added today"; `nil` before the first files.
    func lastAdded(_ date: CalendarDate?) -> String? {
        date.map { $0 == today ? "Last added today" : "Last added \(day($0))" }
    }

    // MARK: An account's line

    /// "Up to Jan 13", "Missing Dec 1 – 9", "$400 on its way from Checking".
    func line(_ row: FilesOverview.Row, accounts: [AccountID: Account]) -> AmountSentence {
        switch row.status {
        case .needsBalance: return "Its files have no balance"
        case .missing(let gap): return AmountSentence(missing(gap))
        case .repeated: return "One payment or two?"
        case .onItsWay(let amount, let from):
            let text = AmountFormat.amount(abs(amount), currency: row.account.currency, locale: locale)
            let name = from.flatMap { accounts[$0]?.name }
            if amount < 0 { return "\(amount: text) on its way\(name.map { " to \($0)" } ?? "")" }
            return "\(amount: text) on its way\(name.map { " from \($0)" } ?? "")"
        case .upTo(let date): return "Up to \(day(date))"
        case .updated(let date): return date == today ? "Updated today" : "Updated \(day(date))"
        case .empty: return "Nothing yet"
        }
    }

    /// "Missing Dec 1 – 9".
    func missing(_ gap: Gap) -> String { "Missing \(days(gap.from.adding(days: 1), gap.through))" }

    /// A file's line: "Dec 10 – Jan 13 · 38 transactions".
    func contents(_ file: ImportRecord, of account: AccountID?) -> String {
        let covers = account.map { file.days(of: $0) } ?? file.covers
        let lines = file.lines.count { account == nil || $0.account == account }
        let trades = file.trades.count { account == nil || $0.account == account }
        let days = zip([file.unfiled?.first ?? covers.map(\.first).min()].compactMap { $0 },
                       [file.unfiled?.last ?? covers.map(\.last).max()].compactMap { $0 }).map { self.days($0, $1) }
        let counts = [
            Wording.count(file.unfiled?.count ?? lines, "transaction"),
            Wording.count(trades, "trade"),
        ]
        let shown = zip([file.unfiled?.count ?? lines, trades], counts).filter { $0.0 > 0 }.map(\.1)
        return (days + shown).joined(separator: " · ")
    }

    // MARK: What happened

    static func added(_ count: Int) -> String { count == 1 ? "1 file added" : "\(count) files added" }

    /// What Today and the files page's title say while files wait for an account.
    static func waiting(_ count: Int) -> String {
        count == 1 ? "1 file needs its account" : "\(count) files need their account"
    }

    /// Why a file can't be read, and what to do.
    static func problem(_ reason: UnreadFile.Reason) -> String {
        switch reason {
        case .file(.binaryFile(.pdf)): "It's a PDF. Download a CSV file instead."
        case .file(.binaryFile): "It's a spreadsheet. Save it as a CSV file first."
        case .file(.emptyFile): "There's nothing in it."
        case .file, .noTable: "It isn't a table. Download a CSV file instead."
        case .columns: "Say what's in its columns"
        case .rows: "No row has a date and an amount"
        }
    }
}
