import Foundation

/// The transactions of every account, put together from all the files, and
/// the balances worked out from them: the part of ``Records/library()`` that
/// gaps and repeated payments come from too.
struct AccountBook {
    /// A transaction that counts once, with the files that have it.
    struct Entry {
        var line: BankLine
        /// The files, by their place in ``files``; empty for one you typed.
        var files: [Int]
        /// Whether nothing may say what it is but you: you typed it or chose
        /// it, or the importer was sure.
        var isSettled: Bool
    }

    let records: Records
    /// The files that were filed, in the order they were added.
    let files: [ImportRecord]
    /// The trades of every file and those you typed.
    let trades: [Trade]
    /// Those that a transaction may still be matched with.
    private let newTrades: Set<TradeKey>
    var entries: [AccountID: [Entry]] = [:]
    /// The transactions written differently in two files and counted once:
    /// the one that counts, and the one that doesn't.
    var merged: [(kept: BankLineKey, left: BankLine)] = []

    init(_ records: Records) {
        self.records = records
        files = records.imports.values.filter { $0.unfiled == nil }.sorted { ($0.addedAt, $0.id) < ($1.addedAt, $1.id) }
        (trades, newTrades) = records.countedTrades(files)
        var accounts = Set(records.typedLines.values.map(\.account))
        for file in files { accounts.formUnion(file.lines.map(\.account)) }
        for account in accounts where records.accounts[account] != nil { entries[account] = collect(account) }
        pairTransfers()
    }

    // MARK: One transaction from several files

    /// The days that two files may date one payment apart.
    static let daysApart = 5

    private mutating func collect(_ account: AccountID) -> [Entry] {
        var entries: [Entry] = []
        var index: [BankLineKey: Int] = [:]
        // The transactions that count as another one, by that one's place.
        for (number, file) in files.enumerated() {
            let lines = file.lines.filter { $0.account == account }
            guard !lines.isEmpty else { continue }
            let days = file.days(of: account)
            var new: [BankLine] = []
            for line in lines {
                guard let place = index[line.key] else {
                    new.append(line)
                    continue
                }
                if !entries[place].files.contains(number) { entries[place].files.append(number) }
                // Read again, the importer may know better what it is.
                if entries[place].line.key == line.key {
                    entries[place].line = marked(line, file)
                    entries[place].isSettled = file.isSettled(line)
                }
            }
            let twins = place(new, of: file, covering: days, among: entries, in: number)
            for (position, line) in new.enumerated() {
                if let twin = twins[position] {
                    merged.append((entries[twin].line.key, marked(line, file)))
                    entries[twin].files.append(number)
                    index[line.key] = twin
                } else {
                    index[line.key] = entries.count
                    entries.append(Entry(line: marked(line, file), files: [number], isSettled: file.isSettled(line)))
                }
            }
        }
        // What you chose, also for the other way a file wrote it.
        let choices = records.choices
        let left = Dictionary(grouping: merged.filter { $0.left.account == account }, by: \.kept)
        for place in entries.indices {
            let key = entries[place].line.key
            guard let choice = choices[key] ?? left[key]?.compactMap({ choices[$0.left.key] }).first
            else { continue }
            choice.apply(to: &entries[place].line)
            if choice.saysWhatItIs { entries[place].isSettled = true }
        }
        let known = entries.count, typedTwins = typedTwins
        for line in records.typedLines.values.sortedByKey() where line.account == account && index[line.key] == nil {
            // You said that a file has it too: what you said about it goes there.
            if let place = typedTwins[line.key].flatMap({ index[$0] }), place < known {
                if choices[entries[place].line.key] == nil {
                    var choice = LineChoice()
                    choice.note(from: entries[place].line, to: line)
                    choice.apply(to: &entries[place].line)
                    entries[place].isSettled = true
                }
                continue
            }
            entries.append(Entry(line: line, files: [], isSettled: true))
        }
        return entries.sorted { $0.line.key < $1.line.key }
    }

    /// The transactions you typed that you said are one payment with another
    /// one, and that one.
    private var typedTwins: [BankLineKey: BankLineKey] {
        var twins: [BankLineKey: BankLineKey] = [:]
        for key in records.paymentAnswers.keys.sorted() where records.paymentAnswers[key] == .onePayment {
            if records.typedLines[key.first] != nil { twins[key.first] = key.second }
            if records.typedLines[key.second] != nil { twins[key.second] = key.first }
        }
        return twins
    }

    private func marked(_ line: BankLine, _ file: ImportRecord) -> BankLine {
        var line = line
        if line.importMark == nil, !file.isConverted { line.importMark = file.batch }
        if line.source == nil, !file.isConverted { line.source = .import }
        return line
    }

    /// The transactions of earlier files that `new` ones of `file` are,
    /// written differently: the same amount a few days apart, on days that
    /// both files cover. Each once, the nearest first.
    private func place(_ new: [BankLine], of file: ImportRecord, covering days: [CoveredDays], among entries: [Entry],
                       in number: Int) -> [Int: Int] {
        guard let first = new.map(\.date).min(), let last = new.map(\.date).max() else { return [:] }
        let earliest = first.adding(days: -Self.daysApart), latest = last.adding(days: Self.daysApart)
        let byAmount = Dictionary(grouping: entries.indices.filter {
            let date = entries[$0].line.date
            return date >= earliest && date <= latest && !entries[$0].files.contains(number)
        }) { entries[$0].line.amount }
        guard !byAmount.isEmpty else { return [:] }
        var pairs: [(new: Int, old: Int, days: Int)] = []
        for (position, line) in new.enumerated() {
            for old in byAmount[line.amount] ?? [] {
                let other = entries[old].line
                let apart = abs(line.date.days(to: other.date))
                switch records.paymentAnswers[PaymentKey(line.key, other.key)] {
                case .onePayment?: pairs.append((position, old, -1))
                case .twoPayments?: continue
                default:
                    guard apart <= Self.daysApart, days.contains(where: { $0.contains(other.date) }),
                          entries[old].files.contains(where: { files[$0].covers(line.date, of: line.account) })
                    else { continue }
                    pairs.append((position, old, apart))
                }
            }
        }
        var twins: [Int: Int] = [:]
        var used = Set<Int>()
        for pair in pairs.sorted(by: { ($0.days, $0.new, $0.old) < ($1.days, $1.new, $1.old) })
        where twins[pair.new] == nil && !used.contains(pair.old) {
            twins[pair.new] = pair.old
            used.insert(pair.old)
        }
        return twins
    }

    // MARK: Transfers

    /// The days that two accounts may date one transfer apart.
    static let transferDays = 4

    /// Says which transactions moved money between two accounts: the same
    /// amount the other way, in the same currency, a few days apart. Files
    /// come in any order, so it's worked out over all of them, for the
    /// transactions that nothing sure says anything about. One whose other
    /// account is known already says what the transaction there is.
    private mutating func pairTransfers() {
        struct Side {
            var account: AccountID
            /// Its place in ``entries``; `nil` for a trade.
            var place: Int?
            var date: CalendarDate
            /// The other account when that is said already. Then only the
            /// other transaction learns something.
            var other: AccountID?
        }
        var ins: [Decimal: [Side]] = [:]
        var outs: [Decimal: [Side]] = [:]
        for trade in trades where newTrades.contains(trade.key) {
            guard let amount = trade.amount, trade.type == .deposit || trade.type == .withdrawal else { continue }
            let side = Side(account: trade.account, place: nil, date: trade.date)
            // A deposit is money that the bank sent.
            if amount > 0 { ins[amount, default: []].append(side) }
            if amount < 0 { outs[-amount, default: []].append(side) }
        }
        // Money in first: there's much less of it, and only its amounts matter for money out.
        let accounts = entries.keys.sorted()
        for isIn in [true, false] {
            for account in accounts {
                for (place, entry) in (entries[account] ?? []).enumerated() {
                    let amount = entry.line.amount
                    guard isIn ? amount > 0 : amount < 0, !entry.line.isRemoved, canPair(entry) else { continue }
                    let side = Side(account: account, place: place, date: entry.line.date, other: entry.line.otherAccount)
                    if isIn {
                        ins[amount, default: []].append(side)
                    } else if ins[-amount] != nil {
                        outs[-amount, default: []].append(side)
                    }
                }
            }
        }
        for amount in ins.keys.sorted() {
            guard let arriving = ins[amount], let leaving = outs[amount] else { continue }
            var pairs: [(out: Int, in: Int, isSaid: Int, days: Int)] = []
            for (o, out) in leaving.enumerated() {
                for (i, into) in arriving.enumerated() where out.place != nil || into.place != nil {
                    let days = abs(out.date.days(to: into.date))
                    if days <= Self.transferDays, out.other ?? into.account == into.account, into.other ?? out.account == out.account,
                       mayMove(from: out.account, out.place, to: into.account, into.place) {
                        pairs.append((o, i, out.other != nil || into.other != nil ? 0 : 1, days))
                    }
                }
            }
            var usedOut = Set<Int>(), usedIn = Set<Int>()
            for pair in pairs.sorted(by: { ($0.isSaid, $0.days, $0.out, $0.in) < ($1.isSaid, $1.days, $1.out, $1.in) })
            where !usedOut.contains(pair.out) && !usedIn.contains(pair.in) {
                usedOut.insert(pair.out)
                usedIn.insert(pair.in)
                let out = leaving[pair.out], into = arriving[pair.in]
                // Paying a card is money out: what was bought with it is on the card.
                let paysCard = records.accounts[into.account]?.kind == .creditCard
                move(out.account, out.place, as: paysCard ? .spending : .transfer, with: into.account)
                move(into.account, into.place, as: .transfer, with: out.account)
            }
        }
    }

    private func canPair(_ entry: Entry) -> Bool {
        guard entry.line.otherAccount != nil || !entry.isSettled && !entry.line.isConfirmed else { return false }
        // What a card bought isn't a transfer, and money back from a shop isn't the card's payment.
        guard records.accounts[entry.line.account]?.kind == .creditCard else { return true }
        return entry.line.amount > 0 && entry.line.statementClass == .transfer
    }

    private func mayMove(from: AccountID, _ out: Int?, to: AccountID, _ into: Int?) -> Bool {
        guard from != to, let source = records.accounts[from], let target = records.accounts[to],
              source.currency == target.currency else { return false }
        // Something bought from the bank isn't the card's payment.
        if target.kind == .creditCard, let out, entries[from]?[out].line.category != nil { return false }
        return true
    }

    private mutating func move(_ account: AccountID, _ place: Int?, as statementClass: StatementClass,
                               with other: AccountID) {
        guard let place, entries[account]?[place].line.otherAccount == nil else { return }
        entries[account]?[place].line.statementClass = statementClass
        entries[account]?[place].line.otherAccount = other
        entries[account]?[place].line.category = nil
        entries[account]?[place].line.parts = nil
    }
}

private extension ImportRecord {
    func isSettled(_ line: BankLine) -> Bool { isConverted || settled.contains(line.id) }
}
