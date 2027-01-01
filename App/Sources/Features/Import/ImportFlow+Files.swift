import Foundation
import Glance
import Importer
import Model

/// What was checked in a file: whether a statement's balance column adds
/// up, or whether every row of a broker's file was read.
enum ImportFileCheck: Hashable, Sendable {
    /// Every line's balance is the one before plus its amount.
    case addsUp
    /// On this many days it isn't.
    case breaks(Int)
    /// The file has no balance column.
    case noColumn
    /// A broker's file, every row of it read.
    case allRead
    /// This many rows of a broker's file can't be read.
    case unread(Int)

    /// "Adds up", "Doesn't add up on 3 days", "No balance", "All read".
    var text: String {
        switch self {
        case .addsUp: "Adds up"
        case .breaks(let days): "Doesn't add up on \(Wording.count(days, "day"))"
        case .noColumn: "No balance"
        case .allRead: "All read"
        case .unread(let rows): "\(Wording.count(rows, "row")) can't be read"
        }
    }

    var isProblem: Bool {
        switch self {
        case .breaks, .unread: true
        default: false
        }
    }
}

/// One file of the Files step: the account it's from, what it covers, its
/// name and bank, and what was checked in it.
struct ImportFileRow: Identifiable, Hashable, Sendable {
    /// The batch's file ID (``StatementBatch/File/id``).
    var id: Int
    var name: String
    /// The bank's or broker's name, e.g. "Fineco"; `nil`: it isn't known.
    var bank: String?
    /// Whether it's a broker's: its rows are trades.
    var hasTrades = false
    /// The lines or trades read; `nil` when none can be.
    var lines: Int?
    /// The days or months the file covers, e.g. "Dec 1 – 31", "Jan – Dec 2025".
    var covers: String?
    var check: ImportFileCheck?
    var account: AccountID?
    var accountName: String?

    /// Whether the file still waits for its account.
    var needsAccount: Bool { account == nil }

    /// *Days…* in the row's menu: a statement whose lines can be read.
    var offersDays: Bool { lines != nil && !hasTrades }

    /// "58 lines", "3 trades", or "no lines read".
    var linesText: String {
        lines.map { Wording.count($0, hasTrades ? "trade" : "line") } ?? "no lines read"
    }

    /// The Mac's line under the name: "DKB · 311 lines", "Bank not known · 58 lines".
    var detail: String {
        "\(bank ?? (hasTrades ? "Broker not known" : "Bank not known")) · \(linesText)"
    }
}

/// An account in a file's account sheet.
struct ImportAccountChoice: Identifiable, Hashable, Sendable {
    var id: AccountID
    var name: String
    /// Whether another of the files is this account's.
    var hasAnotherFile: Bool
    /// Whether the file is this account's now.
    var isChosen: Bool
}

/// A line under the files: that an account's files leave no gaps, or a gap
/// or an overlap between them, or a balance that doesn't add up.
struct ImportBetweenNote: Identifiable, Hashable, Sendable {
    enum Kind: Hashable, Sendable {
        /// No gaps or overlaps.
        case noGaps
        /// Days an account's files leave out.
        case gap
        /// Days two of an account's files both cover.
        case overlap
        /// A statement whose balance column doesn't add up.
        case balance
    }

    var kind: Kind
    var text: String

    var id: String { text }

    var isProblem: Bool {
        kind != .noGaps
    }
}

/// The status line of *How It's Read*: the lines read and what the
/// balance follows from, e.g. "All 58 lines read. The balance column adds up."
struct ImportReadingStatus: Hashable, Sendable {
    var text: String
    var isProblem: Bool
}

/// A row of the file as written, for *How It's Read*'s grid.
struct ImportSampleRow: Identifiable, Hashable, Sendable {
    /// The 1-based row in the file.
    var id: Int
    /// One cell per file column, in order.
    var cells: [String]
}

/// The Files step (UI.md, "Import"): the files given, banks' and brokers'
/// together, each with its account and what it covers; adding and taking
/// out files; and what *How It's Read* says about the file on screen.
extension ImportFlow {
    // MARK: Steps

    /// "Step 1 of 2", for the iPhone's navigation bar; `nil` on Done. Before
    /// a file is read, the steps are a bank's or a broker's.
    var stepText: String? {
        let steps = stepsShown
        guard let index = steps.firstIndex(of: step) else { return nil }
        return "Step \(index + 1) of \(steps.count)"
    }

    /// The steps along the top, and before a file is read, Files and Review.
    var stepsShown: [ImportStep] { hasFile ? barSteps : [.file, .preview] }

    /// The iPhone's large title of the step on screen.
    var compactTitle: String {
        switch step {
        case .done: ""
        case .file where isBatch || !hasFile: "Your files"
        case .types: wordsTitle
        case .preview where isBatch: "Does this look right?"
        default: step.title
        }
    }

    // MARK: The files

    /// The files as the Files step lists them: those without an account
    /// first, then the banks', then the brokers'.
    func fileRows(today: CalendarDate = .today(), locale: Locale = .current) -> [ImportFileRow] {
        listedFiles.map { fileRow($0, today: today, locale: locale) }
    }

    /// The batch's files in the order of the Files step and of Review.
    private var listedFiles: [StatementBatch.File] {
        func group(_ file: StatementBatch.File) -> Int { file.account == nil ? 0 : file.hasTrades ? 2 : 1 }
        return batchFiles.enumerated().sorted { lhs, rhs in
            (group(lhs.element), lhs.offset) < (group(rhs.element), rhs.offset)
        }.map(\.element)
    }

    /// The accounts of the files, each once, in the files' order.
    var fileAccounts: [AccountID] {
        var accounts: [AccountID] = []
        for account in listedFiles.compactMap(\.account) where !accounts.contains(account) { accounts.append(account) }
        return accounts
    }

    /// The file `id` as the Files step shows it.
    func fileRow(_ id: Int, today: CalendarDate = .today(), locale: Locale = .current) -> ImportFileRow? {
        batch?.files.first { $0.id == id }.map { fileRow($0, today: today, locale: locale) }
    }

    private func fileRow(_ file: StatementBatch.File, today: CalendarDate, locale: Locale) -> ImportFileRow {
        var row = ImportFileRow(id: file.id, name: file.name, bank: bankName(of: file), hasTrades: file.hasTrades,
                                account: file.account, accountName: file.account.map(accountName))
        if file.hasTrades {
            let preview = tradesPreview(of: file, today: today)
            let trades = preview.records.count { $0.imported.trade != nil }
            row.lines = trades == 0 ? nil : trades
            if let from = preview.firstDate, let through = preview.lastDate {
                row.covers = Self.covers(from: from, through: through, days: true, today: today, locale: locale)
            }
            // A word still to answer isn't a row that can't be read.
            let unread = Set(preview.cellErrors.filter { error in
                if case .unmappedTradeType = error.problem { false } else { true }
            }.map(\.cell.row)).count
            row.check = unread > 0 ? .unread(unread) : trades == 0 ? nil : .allRead
            return row
        }
        guard let reading = statementReading(of: file, today: today) else { return row }
        row.lines = reading.lines
        row.covers = Self.covers(from: reading.from, through: reading.through,
                                 days: file.session.statementFrom != nil || file.session.statementThrough != nil,
                                 today: today, locale: locale)
        row.check = !reading.hasBalance ? .noColumn : reading.breaks == 0 ? .addsUp : .breaks(reading.breaks)
        return row
    }

    /// What a broker's file says: its preview, or without an account read as
    /// a new account's would be.
    private func tradesPreview(of file: StatementBatch.File, today: CalendarDate) -> ImportPreview {
        if let preview = batchPreview(of: file) { return preview }
        let id = AccountID("file-without-account")
        var library = library
        library.accounts[id] = Account(id: id, name: file.name, kind: .brokerage,
                                       currency: library.settings.baseCurrency, opened: "1900-01-01",
                                       valuation: .trades)
        var session = file.session
        session.profile.constants.account = id
        return session.preview(against: library, today: today)
    }

    /// The accounts the file `id` can be from, each with whether another
    /// file has it already.
    func accountChoices(forFile id: Int) -> [ImportAccountChoice] {
        let files = batch?.files ?? []
        let own = files.first { $0.id == id }?.account
        let taken = Set(files.filter { $0.id != id }.compactMap(\.account))
        return fileAccountChoices.map {
            ImportAccountChoice(id: $0.id, name: $0.name, hasAnotherFile: taken.contains($0.id), isChosen: $0.id == own)
        }
    }

    /// The first rows of a file without an account, to tell which account
    /// it's from: a statement's lines as read, `nil` for the amount of one
    /// without any.
    func firstLines(ofFile id: Int, limit: Int = 3, today: CalendarDate = .today(), locale: Locale = .current)
        -> [(text: String, amount: Decimal?)] {
        guard let file = batch?.files.first(where: { $0.id == id }) else { return [] }
        if file.hasTrades {
            let preview = tradesPreview(of: file, today: today)
            return preview.records.compactMap(\.imported.trade).prefix(limit).map { trade in
                var parts = [AmountFormat.shortDate(trade.date, locale: locale), TradeTypeDisplay.happened(trade.type)]
                if let instrument = trade.instrument {
                    let proposed = preview.newInstruments.first { $0.instrument.id == instrument }?.instrument
                    parts.append((library.instruments[instrument] ?? proposed)?.name ?? instrument.rawValue)
                }
                return (parts.joined(separator: " · "), trade.amount)
            }
        }
        return file.session.statementFirstLines(limit: limit, today: today).map {
            let who = $0.sender.isEmpty ? $0.text : $0.sender
            return ("\(AmountFormat.shortDate($0.date, locale: locale)) · \(who)", $0.amount)
        }
    }

    /// What a statement says, from its preview once it has an account, else
    /// read as an account's would be (``ImportSession/statementSummary(today:)``).
    private func statementReading(of file: StatementBatch.File, today: CalendarDate)
        -> (lines: Int, from: CalendarDate, through: CalendarDate, hasBalance: Bool, breaks: Int)? {
        if let preview = batchPreview(of: file), let first = preview.statementLines.first {
            let period = preview.statementPeriod
                ?? StatementPeriod(from: first.date.startOfMonth,
                                   through: preview.statementLines.last?.date ?? first.date)
            return (preview.statementLines.count, period.from, period.through,
                    preview.statementLines.contains { $0.balance != nil }, preview.runningBalanceBreaks)
        }
        guard let summary = file.session.statementSummary(today: today) else { return nil }
        return (summary.lines, summary.from, summary.through, summary.hasBalance, summary.balanceBreaks)
    }

    /// A file's bank or broker: the name of the saved profile it's read
    /// with, up to its first comma ("Fineco, movimenti" is "Fineco"), else
    /// its account's institution; `nil` when neither says.
    func bankName(of file: StatementBatch.File) -> String? {
        if let profile = library.importProfiles[file.session.profile.id] {
            let name = profile.name.split(separator: ",", maxSplits: 1, omittingEmptySubsequences: false).first
                .map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            if !name.isEmpty { return name }
        }
        if let account = file.account, let institution = library.accounts[account]?.institution,
           !institution.trimmingCharacters(in: .whitespaces).isEmpty {
            return institution
        }
        return nil
    }

    /// The days a file covers when they're in one month, "Dec 1 – 31"; the
    /// months, "Jan – Dec 2025", "Nov 2024 – Feb 2025", when they're in
    /// several, or with `days` its days, "Aug 3 – Sep 15, 2025", when it
    /// starts or ends on a day of its own.
    static func covers(from: CalendarDate, through: CalendarDate, days: Bool, today: CalendarDate = .today(),
                       locale: Locale = .current) -> String {
        let sameYear = from.year == through.year
        if from.yearMonth == through.yearMonth {
            guard from != through else { return AmountFormat.shortDate(from, relativeTo: today, locale: locale) }
            let style = Date.IntervalFormatStyle(locale: locale).month(.abbreviated).day()
            return (from.dateValue..<through.dateValue)
                .formatted(from.year == today.year ? style : style.year())
                .replacingOccurrences(of: "\u{2009}", with: " ")
        }
        if days {
            let start = sameYear ? AmountFormat.shortDate(from, locale: locale)
                : AmountFormat.mediumDate(from, locale: locale)
            return "\(start) – \(AmountFormat.mediumDate(through, locale: locale))"
        }
        let start = sameYear ? GlanceText.shortMonth(from, locale: locale)
            : GlanceText.shortMonthAndYear(from, locale: locale)
        return "\(start) – \(GlanceText.shortMonthAndYear(through, locale: locale))"
    }

    /// The files that can't be read, with why.
    var unreadableFiles: [(name: String, reason: String)] {
        (batch?.unreadable ?? []).map { ($0.name, Self.describe($0.error)) }
    }

    // MARK: Between the files

    /// The lines under the files: each statement whose balance doesn't add
    /// up and the days an account's files leave out or cover twice, or with
    /// two statements or more that there are none, once every file has its
    /// account.
    func betweenFilesNotes(locale: Locale = .current) -> [ImportBetweenNote] {
        guard let batch else { return [] }
        var notes: [ImportBetweenNote] = batchFiles.compactMap { file in
            guard let breaks = batchPreview(of: file)?.runningBalanceBreaks, breaks > 0 else { return nil }
            return ImportBetweenNote(kind: .balance, text: "\(file.name)'s balance doesn't add up on "
                + "\(Wording.count(breaks, "day")): a line may be missing.")
        }
        for gap in batchGaps {
            let before = batch.files.first { $0.id == gap.before }?.name ?? ""
            let after = batch.files.first { $0.id == gap.after }?.name ?? ""
            let days = "\(AmountFormat.mediumDate(gap.from, locale: locale)) – "
                + AmountFormat.mediumDate(gap.through, locale: locale)
            let account = accountName(gap.account)
            notes.append(gap.isOverlap
                ? ImportBetweenNote(kind: .overlap, text: "\(before) and \(after) both cover \(days) of \(account): "
                    + "leave one out, or its lines count twice.")
                : ImportBetweenNote(kind: .gap, text: "No file covers \(days) of \(account), between \(before) and "
                    + "\(after): the next value's money in and out leave those days out."))
        }
        if notes.isEmpty, !needsAccount, batch.files.count > 1, batch.files.contains(where: { !$0.hasTrades }) {
            notes.append(ImportBetweenNote(kind: .noGaps, text: "No gaps or overlaps"))
        }
        return notes
    }

    // MARK: How It's Read

    /// "How export (3).csv is read".
    var readingTitle: String {
        "How \(fileName ?? "the file") is read"
    }

    /// The bank of the statement on screen, when it's known.
    var shownFileBank: String? {
        batch?.files.first { $0.id == batchFile }.flatMap(bankName(of:))
    }

    /// What *How It's Read* is for: a bank or a broker it doesn't know, or
    /// one it does.
    var readingSubtitle: String {
        if let bank = shownFileBank {
            return "It's read as \(bank)'s files are. Say what each column holds if this one is read wrongly."
        }
        return "The \(hasTrades ? "broker" : "bank") isn't one it knows. Say what each column holds; its next file is "
            + "read the same way."
    }

    /// Whether the file on screen is a broker's.
    var hasTrades: Bool { layout == .trades }

    /// How many of the file's columns are read, on iPhone's *How It's
    /// Read*: "6 columns recognized".
    var recognizedTitle: String {
        "\(Wording.count(columnRows.count { $0.use != .ignore }, "column")) recognized"
    }

    /// Whether How It's Read on iPhone opens on its menus, with a warning in
    /// place of the check: a setting that doesn't work, a guess still to
    /// confirm, no line read, lines that can't be read, or a balance column
    /// that doesn't add up.
    func readingNeedsChanges(today: CalendarDate = .today()) -> Bool {
        problem != nil || !ambiguities.isEmpty || readingStatus(today: today).isProblem
    }

    /// What the columns read are and how dates and numbers read: "Date,
    /// money in, money out, description, balance. Dates read as
    /// 31/12/2025, numbers as 1.234,56."
    var recognizedSummary: String {
        let uses = columnRows.filter { $0.use != .ignore }.enumerated().map { index, row in
            let title = row.use.title(in: layout)
            let isWord = title.dropFirst().first?.isLowercase == true
            return index == 0 || !isWord ? title : title.prefix(1).lowercased() + title.dropFirst()
        }
        var formats: [String] = []
        if let pattern = datePatternInUse { formats.append("dates read as " + ImportChoices.dateExample(of: pattern)) }
        formats.append("numbers as " + ImportChoices.numberExample(numberStyle ?? detectedNumberStyle))
        let read = formats.joined(separator: ", ").capitalizedFirst + "."
        return uses.isEmpty ? read : uses.joined(separator: ", ") + ". " + read
    }

    /// The first rows of the file on screen as written, one cell per column.
    func sampleRows(limit: Int = 12) -> [ImportSampleRow] {
        guard let table = session?.table else { return [] }
        return table.rows.prefix(limit).map { row in
            ImportSampleRow(id: row.number, cells: (1...max(table.columnCount, 1)).map { row[$0] })
        }
    }

    /// The lines read of the file on screen, the rows that can't be, and
    /// what its balance follows from, e.g. "All 58 lines read. With no
    /// balance column, the balance follows on from Girokonto's last check-in."
    func readingStatus(today: CalendarDate = .today()) -> ImportReadingStatus {
        let file = batch?.files.first { $0.id == batchFile }
        guard let session else {
            return ImportReadingStatus(text: "The file can't be read.", isProblem: true)
        }
        if hasTrades { return tradesReadingStatus(session, today: today) }
        var lines = 0
        var unreadable = 0
        var hasBalance = false
        var breaks = 0
        if let preview, !preview.statementLines.isEmpty || !preview.cellErrors.isEmpty {
            lines = preview.statementLines.count
            unreadable = Set(preview.cellErrors.map(\.row)).count
            hasBalance = preview.statementLines.contains { $0.balance != nil }
            breaks = preview.runningBalanceBreaks
        } else if let summary = session.statementSummary(today: today) {
            lines = summary.lines
            hasBalance = summary.hasBalance
            breaks = summary.balanceBreaks
        }
        guard lines > 0 || unreadable > 0 else {
            return ImportReadingStatus(text: "No line can be read yet: say which column holds the dates, and which "
                                           + "the amounts or the money in and out.", isProblem: true)
        }
        var text = if unreadable > 0 {
            "\(unreadable) of \(Wording.count(lines + unreadable, "line")) can't be read."
        } else if lines == 1 {
            "1 line read."
        } else {
            "All \(lines) lines read."
        }
        let account = file?.account ?? session.profile.constants.account
        if hasBalance {
            text += breaks == 0 ? " The balance column adds up."
                : " The balance column doesn't add up on \(Wording.count(breaks, "day"))."
        } else if let account {
            text += needsOpeningBalance
                ? " With no balance column, Review asks for the balance before the first line."
                : " With no balance column, the balance follows on from \(accountName(account))'s last check-in."
        } else {
            text += " With no balance column, the balance follows on from its account's last check-in."
        }
        return ImportReadingStatus(text: text, isProblem: unreadable > 0 || breaks > 0)
    }

    /// The trades read of a broker's file, and the rows that can't be:
    /// "All 3 trades read.", "1 of 4 rows can't be read."
    private func tradesReadingStatus(_ session: ImportSession, today: CalendarDate) -> ImportReadingStatus {
        let preview = preview ?? session.preview(against: library, today: today)
        let trades = preview.records.count { $0.imported.trade != nil }
        let unread = Set(preview.cellErrors.map(\.cell.row)).count
        guard trades > 0 || unread > 0 else {
            return ImportReadingStatus(text: "No trade can be read yet: say which column holds the dates, and which "
                                           + "what each row is.", isProblem: true)
        }
        if unread > 0 {
            return ImportReadingStatus(text: "\(unread) of \(Wording.count(trades + unread, "row")) can't be read.",
                                       isProblem: true)
        }
        return ImportReadingStatus(text: trades == 1 ? "1 trade read." : "All \(trades) trades read.", isProblem: false)
    }

    // MARK: Days

    /// The days the file on screen is read as covering: its preview's, or
    /// before it has an account, as a statement's would be.
    func shownFilePeriod(today: CalendarDate = .today()) -> StatementPeriod? {
        if let period = statementPeriod { return period }
        return session?.statementSummary(today: today).map { StatementPeriod(from: $0.from, through: $0.through) }
    }

    /// The day of the file's last line, or the last day it covers, not after
    /// today: where *Ends on a day of its own* starts.
    func shownFileLastDay(today: CalendarDate = .today()) -> CalendarDate? {
        let last = statementLines.last?.date ?? session?.statementSummary(today: today)?.last
            ?? shownFilePeriod(today: today)?.through
        return last.map { min($0, today) }
    }

    /// The first day *Starts on a day of its own* starts from.
    func shownFileFirstDay(today: CalendarDate = .today()) -> CalendarDate? {
        shownFilePeriod(today: today)?.from ?? statementLines.first?.date
    }
}
