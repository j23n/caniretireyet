import Foundation
import Model

/// Reads the files someone adds, any of them, in any order (docs/IMPORT.md,
/// "Adding files"): what each says (``ReadFile``), or that its account
/// isn't known (``UnknownFile``), or that it can't be read.
///
/// Nothing here needs the files to fit together. A file says what's in it;
/// what's twice, missing or moved between accounts is worked out from all
/// of them, by the library.
public struct FileReader: Sendable {
    /// The library the files are added to, with what was read so far:
    /// files read together know each other's accounts, lines and formats.
    public private(set) var library: Library
    /// The names of the files added before, and of those read so far.
    public private(set) var earlier: [EarlierFile]
    public let today: CalendarDate
    /// Starts an account for a file when the library has none it could be
    /// of, if the file's name says what it is.
    public var startsAccounts = true
    /// Whether only a file whose name says what its account is may start one.
    private var startsOnlyNamed = false

    public init(library: Library, earlier: [EarlierFile] = [], today: CalendarDate = .today()) {
        self.library = library
        self.earlier = earlier
        self.today = today
    }

    // MARK: - Reading

    /// Reads files added together. What comes of them doesn't depend on the
    /// order they're given in. One whose account isn't known is tried again
    /// once the others are read, since they may say.
    public mutating func read(_ files: [(name: String, data: Data)]) -> [FileReading] {
        var readings: [FileReading?] = files.map { _ in nil }
        var open = files.indices.sorted { (files[$0].name, $0) < (files[$1].name, $1) }
        // Files with an account that's here first, then those whose name says
        // which one they start, then any.
        let starts = startsAccounts
        for step in starts ? [(false, false), (true, true), (true, false)] : [(false, false)] {
            (startsAccounts, startsOnlyNamed) = step
            var found = true
            while found, !open.isEmpty {
                found = false
                for index in open {
                    let reading = read(files[index].name, files[index].data)
                    readings[index] = reading
                    if case .unknown = reading { continue }
                    open.removeAll { $0 == index }
                    found = true
                }
            }
        }
        (startsAccounts, startsOnlyNamed) = (starts, false)
        return readings.compactMap { $0 }
    }

    /// Reads one file, of `account` when it was chosen for it.
    public mutating func read(_ name: String, _ data: Data, account: AccountID? = nil) -> FileReading {
        let session: ImportSession, profiles: [ImportProfile]
        do {
            (session, profiles) = try open(data, for: account)
        } catch {
            return .unread(UnreadFile(name: name, reason: .file(error)))
        }
        return read(name, session, profiles: profiles, account: account)
    }

    /// Reads a file whose columns were set by hand.
    public mutating func read(_ name: String, _ session: ImportSession, account: AccountID? = nil) -> FileReading {
        var session = session
        settleDates(&session)
        return read(name, session, profiles: [], account: account)
    }

    private mutating func read(_ name: String, _ session: ImportSession, profiles: [ImportProfile],
                               account: AccountID?) -> FileReading {
        guard session.table.columnCount > 1 else { return .unread(UnreadFile(name: name, reason: .noTable)) }
        guard session.dateColumn != nil else { return .unread(UnreadFile(name: name, reason: .columns)) }
        let reading: FileReading = switch session.profile.layout {
        case .statement: readStatement(name, session, profiles: profiles, account: account)
        case .trades: readTrades(name, session, profiles: profiles, account: account)
        default: readTable(name, session)
        }
        if case .read(let file) = reading { remember(file) }
        return reading
    }

    /// Takes what was read into ``library`` and ``earlier``, for the files after it.
    private mutating func remember(_ file: ReadFile) {
        for account in file.newAccounts { library.accounts[account.id] = account }
        for instrument in file.newInstruments { library.instruments[instrument.id] = instrument }
        for account in file.startsTrades { library.accounts[account]?.valuation = .trades }
        for account in file.needsValues { library.accounts[account]?.valuation = .balance }
        // A line that's here stays as it is: it may be sorted.
        for line in file.lines where library.line(line.key) == nil { library.upsert(line) }
        for trade in file.trades where library.trade(trade.key) == nil { library.upsert(trade) }
        for value in file.values { library.upsert(value) }
        for account in file.covers.keys.sorted() { earlier.append(EarlierFile(name: file.name, account: account)) }
        if let profile = profile(for: file) { library.importProfiles[profile.id] = profile }
    }

    // MARK: - Columns

    /// The file with the first saved format that reads every column, or
    /// with one proposed for it, and every saved format that reads it. The
    /// format of `account` comes before the others.
    private func open(_ data: Data, for account: AccountID?) throws(ImportError)
        -> (ImportSession, [ImportProfile]) {
        var fitting: [ImportSession] = []
        let profiles = library.importProfiles.values.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
        for profile in profiles {
            guard let session = try? ImportSession(data: data, profile: profile), session.dateColumn != nil,
                  !session.issues.contains(where: { $0.kind == .missingColumn || $0.kind == .unknownColumn })
            else { continue }
            fitting.append(session)
        }
        if var session = fitting.first(where: { account != nil && $0.profile.constants.account == account })
            ?? fitting.first {
            session.profile.rules = StatementBatch.rules(profiles.flatMap(\.rules), addedTo: session.profile)
            return (session, fitting.map(\.profile))
        }
        var session = try ImportSession(data: data)
        session.proposeMapping(layout: !session.looksLikeTransactions
            && session.looksLikeStatement(withBothSigns: false) ? .statement : nil)
        if session.profile.layout == .statement {
            session.profile.rules = StatementBatch.rules(profiles.flatMap(\.rules), addedTo: session.profile)
        }
        settleDates(&session)
        return (session, [])
    }

    /// Chooses between `03/04` as a day and a month by the file itself: the
    /// reading in which its dates run one way and none is still to come.
    private func settleDates(_ session: inout ImportSession) {
        guard let ambiguity = session.ambiguities.first(where: { $0.kind == .dateFormat }),
              let column = ambiguity.column else { return }
        let texts = session.table.values(inColumn: column).map(\.text)
        var best: (option: Int, turns: Int)?
        for (option, format) in ambiguity.options.enumerated() {
            guard let date = format.date else { continue }
            let parser = DateParser(format: date)
            let dates = texts.compactMap { try? parser.parse($0).get() }
            guard dates.count == texts.count, dates.allSatisfy({ $0 <= today.adding(days: 1) }) else { continue }
            let ups = zip(dates, dates.dropFirst()).count { $0 < $1 }
            let downs = zip(dates, dates.dropFirst()).count { $0 > $1 }
            let turns = min(ups, downs)
            if turns < best?.turns ?? .max { best = (option, turns) }
        }
        if let best, best.option != 0 { try? session.choose(best.option, for: ambiguity) }
    }

    /// The library without what was recorded: a file is read by itself, so
    /// it says the same whatever is there already.
    private func bare(_ account: Account? = nil) -> Library {
        var bare = Library(settings: library.settings, accounts: library.sortedAccounts)
        bare.instruments = library.instruments
        bare.importProfiles = library.importProfiles
        if let account { bare.accounts[account.id] = account }
        return bare
    }

    // MARK: - A bank's file

    private func readStatement(_ name: String, _ session: ImportSession, profiles: [ImportProfile],
                               account chosen: AccountID?) -> FileReading {
        let lines = statementLines(session, of: nil).lines
        guard let first = lines.first?.date, let last = lines.last?.date else {
            return .unread(UnreadFile(name: name, reason: .rows))
        }
        if let chosen, let account = library.accounts[chosen] {
            return .read(statement(name, session, of: account, source: .chosen))
        }
        let candidates = StatementBatch.statementAccounts(in: library).filter { !$0.isStartingEstimate }
        let balances = Balances(lines)
        let suggestion = suggestedAccount(name, session, kind: lines.likelyKind, opened: first)
        var likely: [AccountID] = []
        if let found = accountByLines(lines, among: candidates, likely: &likely)
            ?? accountByBalance(balances, among: candidates, likely: &likely)
            ?? accountByName(name, session, profiles: profiles, saying: suggestion.isTelling ? suggestion.account.kind : nil,
                             among: candidates, likely: &likely),
           let account = library.accounts[found.account], !disagrees(account.id, with: balances, source: found.source) {
            return .read(statement(name, session, of: account, source: found.source))
        }
        if startsAccounts, candidates.isEmpty && !startsOnlyNamed
            || suggestion.isTelling && !candidates.contains(where: { $0.kind == suggestion.account.kind }) {
            var file = statement(name, session, of: suggestion.account, source: .started)
            file.newAccounts.append(suggestion.account)
            return .read(file)
        }
        let rows = lines.suffix(3).map { $0.bankLine(account: suggestion.account.id) }
        return .unknown(UnknownFile(
            name: name, session: session, hasTrades: false, days: first...last, count: lines.count, lines: rows,
            accounts: Self.ordered(candidates.map(\.id), first: likely), suggestion: suggestion.account))
    }

    /// The file's lines as `account`'s, in date order, or as those of a
    /// bank account nobody knows.
    private func statementLines(_ session: ImportSession, of account: Account?)
        -> (lines: [StatementLine], problems: [ImportCellError]) {
        let account = account ?? Account(id: "statement", name: "Statement", kind: .cash,
                                         currency: library.settings.baseCurrency, opened: PreviewBuilder.earliestDate)
        var session = session
        session.profile.constants.account = account.id
        let preview = session.preview(against: bare(account), today: today)
        return (preview.statementLines, preview.cellErrors)
    }

    private func statement(_ name: String, _ session: ImportSession, of account: Account,
                           source: ReadFile.AccountSource) -> ReadFile {
        var session = session
        session.profile.constants.account = account.id
        let (lines, problems) = statementLines(session, of: account)
        var file = ReadFile(name: name, session: session, source: source)
        file.problems = problems
        file.lines = lines.map { $0.bankLine(account: account.id) }
        file.settled = Set(zip(lines, file.lines).filter { $0.0.source.isSure }.map { $0.1.id })
        if let first = lines.first, let last = lines.last {
            file.covers[account.id] = first.date...last.date
            let balances = Balances(lines)
            if let opening = balances.opening {
                file.values.append(Valuation(account: account.id, date: first.date.adding(days: -1), balance: opening,
                                             source: .import))
            }
            if let closing = balances.closing {
                file.values.append(Valuation(account: account.id, date: last.date, balance: closing, source: .import))
            }
        }
        return file
    }

    // MARK: - A broker's file

    private func readTrades(_ name: String, _ session: ImportSession, profiles: [ImportProfile],
                            account chosen: AccountID?) -> FileReading {
        let candidates = library.accounts.values.filter {
            !$0.isClosed && !$0.isStartingEstimate && ($0.recordsTrades || $0.kind.isInvestment)
        }
        .sorted { $0.id < $1.id }
        var unnamed = Account(id: "trades", name: "Trades", kind: .brokerage,
                              currency: library.settings.baseCurrency, opened: PreviewBuilder.earliestDate)
        if let chosen, let account = library.accounts[chosen] {
            return Self.filed(trades(name, session, of: account, source: .chosen))
        }
        // A file that names several accounts says itself which row is whose.
        if session.accountNames.count > 1 { return Self.filed(trades(name, session, of: nil, source: .named)) }
        if let named = session.onlyNamedAccount(in: library), let account = library.accounts[named] {
            return Self.filed(trades(name, session, of: account, source: .named))
        }
        var reading = trades(name, session, of: unnamed, source: .chosen)
        if let currency = Self.otherCurrency(in: reading) {
            unnamed.currency = currency
            reading = trades(name, session, of: unnamed, source: .chosen)
        }
        guard let first = reading.trades.first, let last = reading.trades.last else {
            return .unread(UnreadFile(name: name, reason: .rows))
        }
        let suggestion = suggestedAccount(name, session, kind: .brokerage, opened: first.date,
                                          currency: unnamed.currency)
        var likely: [AccountID] = []
        if let found = accountByTrades(reading.trades, among: candidates, likely: &likely)
            ?? accountByName(name, session, profiles: profiles, saying: suggestion.isTelling ? suggestion.account.kind : nil,
                             among: candidates, likely: &likely),
           let account = library.accounts[found.account] {
            return Self.filed(trades(name, session, of: account, source: found.source))
        }
        if startsAccounts, candidates.isEmpty, suggestion.isTelling || !startsOnlyNamed {
            var file = trades(name, session, of: suggestion.account, source: .started)
            file.newAccounts.append(suggestion.account)
            return .read(file)
        }
        return .unknown(UnknownFile(
            name: name, session: session, hasTrades: true, days: first.date...last.date, count: reading.trades.count,
            trades: Array(reading.trades.suffix(3)), accounts: Self.ordered(candidates.map(\.id), first: likely),
            suggestion: suggestion.account))
    }

    /// The currency a broker's file is in, when its rows say it's another
    /// than the account's.
    private static func otherCurrency(in file: ReadFile) -> CurrencyCode? {
        file.problems.lazy.compactMap { problem -> CurrencyCode? in
            if case .currencyMismatch(_, let found) = problem.problem { found } else { nil }
        }.first
    }

    private func trades(_ name: String, _ session: ImportSession, of account: Account?,
                        source: ReadFile.AccountSource) -> ReadFile {
        var session = session
        var library = bare(account)
        for id in library.accounts.keys where library.accounts[id]?.kind.isInvestment == true || id == account?.id {
            library.accounts[id]?.valuation = .trades
        }
        if let account {
            session.profile.constants.account = account.id
            session.nameOnlyAccount(account.id, in: library)
        }
        return read(name, session, source: source, against: library)
    }

    // MARK: - Any other table

    /// A spreadsheet of what accounts were worth or held, or of prices.
    private func readTable(_ name: String, _ session: ImportSession) -> FileReading {
        let blocking = session.issues.contains { if case .missingField = $0.kind { true } else { false } }
        guard !blocking else { return .unread(UnreadFile(name: name, reason: .columns)) }
        return Self.filed(read(name, session, source: .named, against: bare()))
    }

    private func read(_ name: String, _ session: ImportSession, source: ReadFile.AccountSource,
                      against bare: Library) -> ReadFile {
        let preview = session.preview(against: bare, today: today)
        var file = ReadFile(name: name, session: session, source: source)
        var days: [AccountID: (first: CalendarDate, last: CalendarDate)] = [:]
        func covers(_ account: AccountID, _ date: CalendarDate) {
            let known = days[account] ?? (date, date)
            days[account] = (min(known.first, date), max(known.last, date))
        }
        for record in preview.records {
            switch record.incoming {
            case .trade(let trade):
                file.trades.append(trade)
                covers(trade.account, trade.date)
            case .valuation(let value):
                file.values.append(value)
                covers(value.account, value.date)
            case .price(let price): file.prices.append(price)
            case .fx(let rate): file.rates.append(rate)
            }
        }
        file.trades.sort { $0.key < $1.key }
        file.covers = days.mapValues { $0.first...$0.last }
        file.problems = preview.cellErrors
        for type in preview.tradeTypes where type.source == .unmapped { file.unknownTypes[type.value] = type.count }
        let traded = Set(file.trades.map(\.account))
        file.newAccounts = preview.newAccounts.map { proposal in
            var account = proposal.account
            if traded.contains(account.id) {
                account.valuation = account.kind.defaultValuationMode == .trades ? nil : .trades
            }
            return account
        }
        file.newInstruments = preview.newInstruments.map(\.instrument)
        var known = library
        for instrument in file.newInstruments where known.instruments[instrument.id] == nil {
            known.instruments[instrument.id] = instrument
        }
        for account in traded.sorted() {
            if known.tradesTellAll(about: account, with: file.trades) {
                if library.accounts[account]?.recordsTrades == false { file.startsTrades.append(account) }
            } else if library.accounts[account]?.recordsTrades != false, library.trades(for: account).isEmpty {
                file.needsValues.append(account)
            }
        }
        return file
    }

    /// A file with something in it, or one that can't be read.
    private static func filed(_ file: ReadFile) -> FileReading {
        let isEmpty = file.count == 0 && file.prices.isEmpty && file.rates.isEmpty
        return isEmpty ? .unread(UnreadFile(name: file.name, reason: .rows)) : .read(file)
    }

    // MARK: - Whose file it is

    private typealias Found = (account: AccountID, source: ReadFile.AccountSource)

    private struct RowKey: Hashable {
        var date: CalendarDate
        var amount: Decimal
        var words: [String]
    }

    /// The one account that has lines of the file already. Two lines are
    /// enough, or one when it's the file's only one.
    private func accountByLines(_ lines: [StatementLine], among candidates: [Account],
                                likely: inout [AccountID]) -> Found? {
        // A card's file can have its signs the other way around.
        let rows = Set(lines.map { RowKey(date: $0.date, amount: abs($0.amount), words: TextTools.words($0.text)) })
        let days = Set(rows.map(\.date))
        var counts: [(account: AccountID, count: Int)] = []
        for account in candidates {
            let same = library.lines(for: account.id).count { line in
                days.contains(line.date)
                    && rows.contains(RowKey(date: line.date, amount: abs(line.amount), words: TextTools.words(line.text)))
            }
            if same > 0 { counts.append((account.id, same)) }
        }
        return Self.most(counts, atLeast: min(2, rows.count), source: .overlap, likely: &likely)
    }

    private func accountByTrades(_ trades: [Trade], among candidates: [Account],
                                 likely: inout [AccountID]) -> Found? {
        func key(_ trade: Trade) -> [String] {
            ["\(trade.date)", trade.type.rawValue, trade.instrument?.rawValue ?? "", trade.quantity?.description ?? "",
             trade.amount.map { abs($0).description } ?? ""]
        }
        let rows = Set(trades.map(key))
        let counts = candidates.map { account in
            (account: account.id, count: library.trades(for: account.id).count { rows.contains(key($0)) })
        }.filter { $0.count > 0 }
        return Self.most(counts, atLeast: 1, source: .overlap, likely: &likely)
    }

    private static func most(_ counts: [(account: AccountID, count: Int)], atLeast: Int,
                             source: ReadFile.AccountSource, likely: inout [AccountID]) -> Found? {
        let sorted = counts.sorted { ($1.count, $0.account) < ($0.count, $1.account) }
        likely += sorted.map(\.account)
        guard let first = sorted.first, first.count >= atLeast,
              sorted.count == 1 || first.count > sorted[1].count * 2 else { return nil }
        return (first.account, source)
    }

    /// The one account whose balances are the file's: on a day it covers,
    /// or the last one before it, when that's what the file starts from.
    private func accountByBalance(_ balances: Balances, among candidates: [Account],
                                  likely: inout [AccountID]) -> Found? {
        guard balances.opening != nil else { return nil }
        let matches = candidates.filter { account in
            let values = library.valuations(for: account.id).filter { $0.balance != nil }
            let inside = values.filter { balances.days.contains($0.date) }
            let before = values.last { $0.date < balances.days.lowerBound }
            let compared = (inside + [before].compactMap { $0 }).filter { $0.balance != 0 }
            return compared.contains { value in
                balances.balance(on: value.date) == value.balance
            }
        }
        likely += matches.map(\.id)
        guard matches.count == 1, let match = matches.first else { return nil }
        return (match.id, .balance)
    }

    /// Whether a name says it's `account`'s, and the account had other
    /// balances on the file's days.
    private func disagrees(_ account: AccountID, with balances: Balances, source: ReadFile.AccountSource) -> Bool {
        guard source != .overlap, source != .balance, balances.opening != nil else { return false }
        let eve = balances.days.lowerBound.adding(days: -1)
        return library.valuations(for: account).contains { value in
            guard let balance = value.balance, balance != 0, value.date >= eve, balances.days.upperBound >= value.date
            else { return false }
            return balances.balance(on: value.date) != balance
        }
    }

    /// The account by what the file is called, or by its saved format.
    /// Two accounts at one bank have files with the same columns, so a
    /// format alone says whose it is only when no other account is left,
    /// and the file's name doesn't say it's of another `kind`.
    private func accountByName(_ name: String, _ session: ImportSession, profiles: [ImportProfile],
                               saying kind: AccountKind?, among candidates: [Account], likely: inout [AccountID]) -> Found? {
        let open = Set(candidates.map(\.id))
        let signature = FileName.signature(name)
        let named = Set(earlier.filter { FileName.signature($0.name) == signature }.map(\.account)).intersection(open)
        let formats = Set(profiles.compactMap(\.constants.account)).intersection(open)
        if named.count == 1, let account = named.first,
           FileName.isTelling(signature) || formats == named { return (account, .fileName) }
        if let account = StatementBatch.named(in: name + "\n" + session.table.titleText, from: candidates) {
            return (account, .named)
        }
        // "savings.csv", with one savings account.
        let ofKind = candidates.filter { $0.kind == kind }
        if ofKind.count == 1, let account = ofKind.first { return (account.id, .named) }
        if formats.count == 1, let account = formats.first, open.count == 1,
           kind == nil || kind == candidates.first?.kind { return (account, .profile) }
        likely += named.sorted() + formats.sorted()
        return nil
    }

    private static func ordered(_ accounts: [AccountID], first: [AccountID]) -> [AccountID] {
        var seen = Set<AccountID>()
        return (first + accounts).filter { accounts.contains($0) && seen.insert($0).inserted }
    }

    // MARK: - An account that isn't here

    /// An account to start with the file: its kind and name from the
    /// file's name and title rows, and whether those said anything.
    private func suggestedAccount(_ name: String, _ session: ImportSession, kind: AccountKind,
                                  opened: CalendarDate, currency: CurrencyCode? = nil) -> (account: Account, isTelling: Bool) {
        let words = TextTools.words((name as NSString).deletingPathExtension + " " + session.table.titleText)
        let fits: (AccountKind) -> Bool = { kind == .brokerage ? $0.takesBrokerFiles : $0.hasStatements && $0 != .taxPot }
        let byWords = Keywords.accountKinds.first { fits($0.0) && TextTools.contains(words, anyOf: $0.1) }?.0
        let found = byWords ?? kind
        let title = Self.accountNames.first { $0.0 == found }?.1 ?? "Account"
        var names = Set(library.accounts.values.map(\.name)), unique = title, number = 2
        while names.contains(unique) {
            unique = "\(title) \(number)"
            number += 1
        }
        names.insert(unique)
        let account = Account(id: .make(from: unique, existing: library.accounts.keys), name: unique, kind: found,
                              currency: currency ?? library.settings.baseCurrency, opened: opened)
        return (account, byWords != nil)
    }

    private static let accountNames: [(AccountKind, String)] = [
        (.cash, "Checking"), (.savings, "Savings"), (.creditCard, "Credit card"), (.brokerage, "Brokerage"),
        (.crypto, "Crypto"), (.metals, "Metals"), (.pensionFund, "Pension"),
    ]

    // MARK: - Remembering

    /// The format that reads the next file like `file`, with its account
    /// (``StatementBatch/rememberedProfiles(in:today:)``): the saved one it
    /// was read with when that's the account's, else one of its own.
    public func profile(for file: ReadFile) -> ImportProfile? {
        guard file.covers.count == 1 || file.session.profile.layout != .statement else { return nil }
        let account = file.session.profile.constants.account
        let saved = library.importProfiles[file.session.profile.id]
        let own = saved?.constants.account == account ? saved : library.importProfiles.values
            .filter { $0.layout == file.session.profile.layout && $0.constants.account == account && account != nil }
            .min { $0.id < $1.id }
        if let own, own.id == file.session.profile.id {
            return file.session.makeProfile(id: own.id, name: own.name, library: library)
        }
        let institution = account.flatMap { library.accounts[$0] }.flatMap { known in
            known.institution.map { "\($0), \(known.name)" } ?? known.name
        }
        let name = institution ?? (file.name as NSString).deletingPathExtension
        let id = ImportProfileID.make(from: name.isEmpty ? "file" : name, existing: library.importProfiles.keys)
        return file.session.makeProfile(id: id, name: name, library: library)
    }
}

/// What a bank's file says of its account's balance, when its balance
/// column adds up: each line's balance is the one before plus its amount.
struct Balances {
    /// Before the first line, and after the last.
    private(set) var opening: Decimal?
    private(set) var closing: Decimal?
    let days: ClosedRange<CalendarDate>
    private var ends: [(date: CalendarDate, balance: Decimal)] = []

    init(_ lines: [StatementLine]) {
        days = (lines.first?.date ?? PreviewBuilder.earliestDate)...(lines.last?.date ?? PreviewBuilder.earliestDate)
        // Some banks list a day's lines the other way around from its days.
        let byDay = Dictionary(grouping: lines, by: \.date)
        let turned = byDay.keys.sorted().flatMap { (byDay[$0] ?? []).reversed() }
        for order in [lines, turned] where Self.addsUp(order) {
            guard let first = order.first, let start = first.balance, let end = order.last?.balance else { continue }
            opening = start - first.amount
            closing = end
            for line in order { ends.append((line.date, line.balance ?? 0)) }
            return
        }
        // It doesn't add up, such as with a line still pending: what it says last is still a balance.
        closing = lines.last?.balance
    }

    private static func addsUp(_ lines: [StatementLine]) -> Bool {
        guard !lines.isEmpty, lines.allSatisfy({ $0.balance != nil }) else { return false }
        return zip(lines, lines.dropFirst()).allSatisfy { before, line in
            (before.balance ?? 0) + line.amount == line.balance ?? 0
        }
    }

    /// The balance at the end of a day the file covers, or what it starts
    /// from on a day before it.
    func balance(on date: CalendarDate) -> Decimal? {
        guard opening != nil else { return nil }
        return ends.last { $0.date <= date }?.balance ?? opening
    }
}

extension AccountKind {
    /// Whether an account of this kind can have a broker's file, with trades.
    public var takesBrokerFiles: Bool { isInvestment || self == .pensionFund }
}

extension [StatementLine] {
    /// The kind of account the lines read like: a card's, a savings
    /// account's, or else a current account's.
    fileprivate var likelyKind: AccountKind {
        looksLikeCard ? .creditCard : earnsOnly ? .savings : .cash
    }

    /// Whether interest comes in and nothing is spent.
    private var earnsOnly: Bool {
        contains { $0.statementClass == .interest } && allSatisfy { $0.amount > 0 || $0.statementClass == .transfer }
    }

    /// Whether the lines read like a card's: some say that the card was
    /// paid, and few others are money in.
    fileprivate var looksLikeCard: Bool {
        let paid = count { StatementWords.saysCardPaid(TextTools.words($0.text)) }
        return paid > 0 && !contains { $0.statementClass == .income || $0.statementClass == .interest }
    }
}
