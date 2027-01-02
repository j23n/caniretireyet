import Foundation

// The screens change a library. What they changed in it goes back into the
// records here: a category becomes a choice, a typed balance a typed value.

extension Records {
    /// Takes over what was changed from `before`, the library these records
    /// lead to (``library()``), to `after`. What only follows from something
    /// else, such as a month's money in, is left out: it's worked out again.
    public mutating func record(_ after: Library, over before: Library) {
        settings = after.settings
        accounts = after.accounts
        instruments = after.instruments
        plans = after.plans
        importProfiles = after.importProfiles
        projections = after.projections

        let changed = Set(before.months.keys).union(after.months.keys)
            .filter { before.months[$0] != after.months[$0] }.sorted()
        guard !changed.isEmpty else { return }
        var new = NewFiles()
        var values: [Change<Valuation>] = []
        for month in changed {
            let old = before.months[month] ?? MonthFile(month: month), now = after.months[month] ?? MonthFile(month: month)
            for change in Self.changes(from: old.lines, to: now.lines) { record(change, in: &new) }
            for change in Self.changes(from: old.trades, to: now.trades) { record(change, in: &new) }
            values += Self.changes(from: old.valuations, to: now.valuations)
            for change in Self.changes(from: old.prices, to: now.prices) { prices[change.key] = change.after }
            for change in Self.changes(from: old.fx, to: now.fx) { fx[change.key] = change.after }
            for change in Self.changes(from: old.indices, to: now.indices) { indices[change.key] = change.after }
        }
        for change in values { record(change, in: &new, library: after) }
        for (mark, file) in new.files { add(file, of: mark) }
    }

    /// A record that came, went or changed.
    private struct Change<Record: KeyedRecord> {
        var key: Record.Key
        var before: Record?
        var after: Record?
    }

    private static func changes<Record: FileRecord>(from old: [Record], to new: [Record]) -> [Change<Record>] {
        guard old != new else { return [] }
        let before = Dictionary(old.map { ($0.key, $0) }) { $1 }
        let after = Dictionary(new.map { ($0.key, $0) }) { $1 }
        return Set(before.keys).union(after.keys).sorted().compactMap { key in
            before[key] == after[key] ? nil : Change(key: key, before: before[key], after: after[key])
        }
    }

    // MARK: Files read by the screens that change the library themselves

    private struct NewFiles {
        struct File {
            var lines: [BankLine] = []
            var trades: [Trade] = []
            var values: [Valuation] = []
        }
        var files: [ImportMark: File] = [:]

        /// The file that brought something of `account` in.
        func mark(of account: AccountID) -> ImportMark? {
            files.filter { $0.value.lines.contains { $0.account == account } || $0.value.trades.contains { $0.account == account } }
                .keys.max()
        }
    }

    private static let unmarked = ImportMark(rawValue: "import")

    private mutating func add(_ file: NewFiles.File, of mark: ImportMark) {
        let id = ImportID(rawValue: "marked-" + FNV1a.hexHash(Data(mark.rawValue.utf8)))
        let added = (imports.values.map(\.addedAt).max() ?? 0) + 1
        var record = imports[id] ?? ImportRecord(id: id, batch: mark, addedAt: added)
        record.lines += file.lines
        record.trades += file.trades
        record.values += file.values
        // The screens matched its transfers already.
        record.settled.formUnion(file.lines.map(\.id))
        for account in Set(file.lines.map(\.account) + file.trades.map(\.account)) {
            let dates = file.lines.filter { $0.account == account }.map(\.date)
                + file.trades.filter { $0.account == account }.map(\.date)
                + file.values.filter { $0.account == account }.map(\.date)
            guard let first = dates.min(), let last = dates.max() else { continue }
            record.covers.append(CoveredDays(account: account, first: first, last: last))
        }
        add([record])
    }

    // MARK: Each kind

    private mutating func record(_ change: Change<BankLine>, in new: inout NewFiles) {
        let key = change.key
        guard let before = change.before else {
            guard let line = change.after else { return }
            if line.source == .import {
                new.files[line.importMark ?? Self.unmarked, default: .init()].lines.append(line)
            } else {
                typedLines[key] = line
            }
            return
        }
        if typedLines[key] != nil {
            typedLines[key] = change.after
            return
        }
        if before.isCorrection, change.after?.isRemoved ?? true {
            // Without it, the balance you set doesn't hold either.
            typedValues[ValuationKey(account: key.account, date: key.date)] = nil
            choices[key] = nil
            return
        }
        var choice = choices[key] ?? LineChoice()
        if let after = change.after {
            choice.note(from: before, to: after)
        } else {
            choice.removed = true
        }
        choices[key] = choice.isEmpty ? nil : choice
    }

    private mutating func record(_ change: Change<Trade>, in new: inout NewFiles) {
        let key = change.key
        if change.after?.source == .onItsWay || (change.after == nil && change.before?.source == .onItsWay) { return }
        if typedTrades[key] != nil {
            typedTrades[key] = change.after
            return
        }
        let isInFile = imports.values.contains { $0.trades.contains { $0.key == key } }
        if isInFile {
            tradeChanges[key] = TradeChange(change.after)
        } else if let trade = change.after {
            if trade.source == .import {
                new.files[trade.importMark ?? Self.unmarked, default: .init()].trades.append(trade)
            } else {
                typedTrades[key] = trade
            }
        }
    }

    private mutating func record(_ change: Change<Valuation>, in new: inout NewFiles, library: Library) {
        let key = change.key
        guard let value = change.after else {
            guard change.before?.source != .onItsWay else { return }
            if typedValues[key]?.isCorrection == true {
                // What the files say for the day counts again.
                typedValues[key] = nil
                return
            }
            let isTyped = typedValues[key].map { !$0.isHidden } ?? false
            typedValues[key] = nil
            paidIn = paidIn.filter { $0.value.account != key.account || $0.value.date != key.date }
            if !isTyped || imports.values.contains(where: { $0.values.contains { $0.key == key } }) {
                typedValues[key] = TypedValue(Valuation(account: key.account, date: key.date), isHidden: true)
            }
            return
        }
        guard value.source != .onItsWay else { return }
        if var set = typedValues[key], set.isCorrection {
            // Its money in and out follow from the transactions.
            if change.before?.balance != value.balance { set.value.balance = value.balance }
            set.value.note = value.note
            typedValues[key] = set
            return
        }
        if let before = change.before, typedValues[key] == nil, before.withoutMoney == value.withoutMoney,
           imports.values.contains(where: { $0.covers(key.date, of: key.account) }) {
            return
        }
        if change.before == nil, value.source == .import, let mark = new.mark(of: key.account) {
            new.files[mark]?.values.append(value.withoutMoney)
            return
        }
        let previous = library.valuations(for: key.account).last { $0.date < key.date }?.date
        typedValues[key] = TypedValue(value, from: previous, batch: typedValues[key]?.batch)
    }
}

extension Valuation {
    /// It without its money in and out, which its transactions say.
    var withoutMoney: Valuation {
        var value = self
        value.moneyIn = nil
        value.moneyOut = nil
        value.oneOff = nil
        value.tax = nil
        value.interest = nil
        return value
    }
}

// MARK: - The library of an earlier version

extension Records {
    /// The records of a library that an earlier version of the app kept. Its
    /// imported transactions and trades become one import for each account,
    /// and its values typed ones, with the money in and out they had.
    /// ``library()`` has the same values again, and more where its
    /// transactions say what an account had at the end of a month.
    public init(converting library: Library) {
        self.init(settings: library.settings)
        accounts = library.accounts
        instruments = library.instruments
        plans = library.plans
        importProfiles = library.importProfiles
        projections = library.projections

        var lines: [AccountID: [BankLine]] = [:]
        var trades: [AccountID: [Trade]] = [:]
        var values: [AccountID: [Valuation]] = [:]
        for file in library.months.values {
            for line in file.lines { lines[line.account, default: []].append(line) }
            for trade in file.trades { trades[trade.account, default: []].append(trade) }
            for value in file.valuations { values[value.account, default: []].append(value) }
            for price in file.prices { prices[price.key] = price }
            for rate in file.fx { fx[rate.key] = rate }
            for value in file.indices { indices[value.key] = value }
        }
        let lastDay = values.values.joined().map(\.date).max()
        for account in Set(lines.keys).union(trades.keys).union(values.keys).sorted() {
            let own = (values[account] ?? []).sortedByKey()
            var previous: CalendarDate?
            for value in own {
                typedValues[value.key] = TypedValue(value, from: previous)
                previous = value.date
            }
            var record = ImportRecord(id: ImportID(rawValue: "converted-\(account)"),
                                      batch: ImportMark(rawValue: "converted"), isConverted: true)
            let all = (lines[account] ?? []).sortedByKey()
            for line in all {
                if line.source == .manual {
                    typedLines[line.key] = line
                    continue
                }
                let (fact, choice) = line.splitUp
                record.lines.append(fact)
                if !choice.isEmpty { choices[line.key] = choice }
            }
            for trade in (trades[account] ?? []).sortedByKey() {
                if trade.source == .manual { typedTrades[trade.key] = trade } else { record.trades.append(trade) }
            }
            guard !record.lines.isEmpty || !record.trades.isEmpty else { continue }
            if let first = record.trades.first?.date, let last = record.trades.last?.date {
                record.covers = [CoveredDays(account: account, first: first, last: max(last, lastDay ?? last))]
            }
            record.covers += Self.daysThatAddUp(of: account, values: own, lines: all.filter { !$0.isRemoved })
            imports[record.id] = record
        }
    }

    /// The days between values that the transactions lead from one to the
    /// other, so they are all there.
    private static func daysThatAddUp(of account: AccountID, values: [Valuation], lines: [BankLine]) -> [CoveredDays] {
        CoveredDays.joined(zip(values, values.dropFirst()).compactMap { from, through in
            guard let opening = from.balance ?? from.cash, let closing = through.balance ?? through.cash else { return nil }
            let inside = lines.filter { $0.date > from.date && $0.date <= through.date }
            guard !inside.isEmpty, inside.reduce(opening, { $0 + $1.amount }) == closing else { return nil }
            return CoveredDays(account: account, first: from.date.adding(days: 1), last: through.date)
        })
    }
}

private extension BankLine {
    /// What a file said, and what you did with it.
    var splitUp: (fact: BankLine, choice: LineChoice) {
        var fact = self
        fact.note = nil
        fact.removed = nil
        fact.confirmed = nil
        fact.separate = nil
        fact.parts = nil
        var choice = LineChoice()
        choice.note(from: fact, to: self)
        return (fact, choice)
    }
}
