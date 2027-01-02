import Foundation

/// Money that left one of your accounts for another whose files don't go that
/// far yet.
public struct MoneyOnItsWay: Hashable, Sendable {
    public var from: BankLineKey
    public var to: AccountID
    /// The day it left.
    public var date: CalendarDate
    /// What arrives, in the currency of both accounts; below zero for money
    /// that left ``to`` for the other account.
    public var amount: Decimal
}

extension DataSource {
    /// Worked out: money on its way (``MoneyOnItsWay``). It isn't saved.
    public static let onItsWay: DataSource = "onItsWay"
    /// Worked out: what an account's transactions are off by from a balance
    /// you set (``Records/setBalance(_:of:on:batch:)``). It isn't saved,
    /// only what you say about it is.
    public static let correction: DataSource = "correction"
}

extension BankLineID {
    /// A correction's, of which a day has at most one.
    static let correction: BankLineID = "correction"
}

extension BankLine {
    /// Whether it's what a balance you set is off by.
    public var isCorrection: Bool { source == .correction }
}

/// What the records lead to: the library, and what is open in it. Work it out
/// once for the records, and read everything from it.
public struct RecordsReading: Sendable {
    public private(set) var library: Library
    /// Where money is missing between two balances, oldest first.
    public private(set) var gaps: [Gap]
    /// The transactions that may be one payment in twice, or two payments
    /// counted as one, where the balances don't add up.
    public private(set) var repeatedPayments: [PaymentPair]
    public private(set) var onItsWay: [MoneyOnItsWay]

    public func onItsWay(to account: AccountID) -> [MoneyOnItsWay] { onItsWay.filter { $0.to == account } }
}

extension Records {
    /// The library that the records lead to.
    public func library() -> Library { reading().library }

    public func reading() -> RecordsReading {
        let book = AccountBook(self)
        var library = Library(settings: settings)
        library.accounts = accounts
        library.instruments = instruments
        library.plans = plans
        library.importProfiles = importProfiles
        library.projections = projections

        let trades = book.trades
        var values: [Valuation] = []
        var corrections: [BankLine] = []
        var gaps: [Gap] = []
        var pairs: [PaymentPair] = []
        var lastKnown: [AccountID: (date: CalendarDate, balance: Decimal?)] = [:]
        let typedByAccount = Dictionary(grouping: typedValues.values, by: \.value.account)
        let paidByAccount = Dictionary(grouping: paidIn.values, by: \.account)
        let daysByAccount = Dictionary(grouping: book.files.flatMap(\.covers), by: \.account)

        for account in accounts.values.sorted(by: { $0.id < $1.id }) {
            let typed = typedByAccount[account.id] ?? []
            let paid = (paidByAccount[account.id] ?? []).sorted { ($0.date, $0.id) < ($1.date, $1.id) }
            let covered = (daysByAccount[account.id] ?? []).map(\.last).max()
            guard account.valuationMode == .balance, account.kind != .wallet, !holdsPositions(account.id, typed, book.files)
            else {
                let own = plainValues(of: account, typed: typed, paidIn: paid, files: book.files)
                values += own
                let last = max(own.last?.date ?? CalendarDate.distantPast, covered ?? .distantPast)
                lastKnown[account.id] = (last, nil)
                continue
            }
            let balances = BalanceBook(account, entries: book.entries[account.id] ?? [], files: book.files, typed: typed,
                                       choices: choices)
            corrections += balances.lines.filter(\.isCorrection)
            values += balances.values(answers: gapAnswers, paidIn: paid)
            if let last = balances.known.last { lastKnown[account.id] = (max(last.date, covered ?? last.date), last.amount) }
            let open = openQuestions(of: balances, in: book)
            gaps += open.gaps
            pairs += open.pairs
        }

        var allTrades = trades
        let moving = moneyOnItsWay(book, trades: trades, lastKnown: lastKnown)
        for move in moving.sorted(by: { ($0.to, $0.date, $0.from) < ($1.to, $1.date, $1.from) }) {
            if accounts[move.to]?.recordsTrades == true {
                allTrades.append(Trade(account: move.to, date: move.date, id: TradeID(rawValue: move.from.id.rawValue),
                                       type: move.amount > 0 ? .deposit : .withdrawal, amount: move.amount, source: .onItsWay))
            } else if let last = lastKnown[move.to], let balance = last.balance {
                let worth = balance + move.amount
                let value = Valuation(account: move.to, date: move.date, balance: worth, moneyIn: 0, moneyOut: 0,
                                      source: .onItsWay, betweenCheckIns: !move.date.isEndOfMonth)
                if let same = values.lastIndex(where: { $0.key == value.key }) { values[same] = value } else { values.append(value) }
                lastKnown[move.to] = (move.date, worth)
            }
        }

        library.months = months(values: values, lines: book.entries.values.flatMap { $0.map(\.line) } + corrections, trades: allTrades,
                                files: book.files)
        library.countWallets()
        return RecordsReading(library: library, gaps: gaps.sorted { ($0.from, $0.account) < ($1.from, $1.account) },
                              repeatedPayments: pairs.sorted { $0.key < $1.key }, onItsWay: moving)
    }

    /// The values of an account whose transactions don't lead from one to the
    /// next: investments, a pension, a wallet, a home.
    private func plainValues(of account: Account, typed: [TypedValue], paidIn: [PaidIn], files: [ImportRecord]) -> [Valuation] {
        var byDate: [CalendarDate: Valuation] = [:]
        for file in files {
            for var value in file.values where value.account == account.id {
                value.betweenCheckIns = !value.date.isEndOfMonth
                if value.source == nil { value.source = .import }
                byDate[value.date] = value
            }
        }
        for typed in typed { byDate[typed.value.date] = typed.isHidden ? nil : typed.value }
        var values = byDate.values.sorted { $0.date < $1.date }
        guard !paidIn.isEmpty else { return values }
        for place in values.indices.dropFirst() where values[place].saved == nil && account.asksForSaved(of: values[place]) {
            let paid = paidIn.filter { $0.date > values[place - 1].date && $0.date <= values[place].date }
            if !paid.isEmpty { values[place].saved = paid.reduce(Decimal(0)) { $0 + $1.amount } }
        }
        return values
    }

    private func holdsPositions(_ account: AccountID, _ typed: [TypedValue], _ files: [ImportRecord]) -> Bool {
        typed.contains { !$0.value.positions.isEmpty }
            || files.contains { $0.values.contains { $0.account == account && !$0.positions.isEmpty } }
    }

    /// The trades of all files and those you typed. A deposit typed while the
    /// broker's file was missing goes once the file has it.
    /// With those of files that transactions may still be matched with.
    func countedTrades(_ files: [ImportRecord]) -> (all: [Trade], new: Set<TradeKey>) {
        var trades: [TradeKey: Trade] = [:]
        var new = Set<TradeKey>()
        for file in files {
            for var trade in file.trades where accounts[trade.account] != nil {
                if trade.importMark == nil, !file.isConverted { trade.importMark = file.batch }
                if trade.source == nil, !file.isConverted { trade.source = .import }
                if trades[trade.key] == nil, !file.isConverted { new.insert(trade.key) }
                trades[trade.key] = trade
            }
        }
        for (key, change) in tradeChanges where trades[key] != nil { trades[key] = change.trade }
        let moved = trades.values.filter { new.contains($0.key) && ($0.type == .deposit || $0.type == .withdrawal) }
        let arrived = Dictionary(grouping: moved.sortedByKey()) { [$0.account.rawValue, $0.amount?.fileString ?? ""] }
        var used = Set<TradeKey>()
        for trade in typedTrades.values.sortedByKey() where accounts[trade.account] != nil {
            if trade.type == .deposit || trade.type == .withdrawal,
               let same = arrived[[trade.account.rawValue, trade.amount?.fileString ?? ""]]?.first(where: {
                   !used.contains($0.key) && abs($0.date.days(to: trade.date)) <= AccountBook.transferDays
               }) {
                used.insert(same.key)
                continue
            }
            trades[trade.key] = trade
            new.insert(trade.key)
        }
        return (trades.values.sortedByKey(), new)
    }

    /// The transfers to accounts whose files end before them, which no deposit
    /// or transaction there matches.
    private func moneyOnItsWay(_ book: AccountBook, trades: [Trade],
                               lastKnown: [AccountID: (date: CalendarDate, balance: Decimal?)]) -> [MoneyOnItsWay] {
        var moving: [MoneyOnItsWay] = []
        for (account, entries) in book.entries {
            for entry in entries {
                let line = entry.line
                guard line.statementClass == .transfer, !line.isRemoved, let to = line.otherAccount, line.amount != 0,
                      let target = accounts[to], target.currency == accounts[account]?.currency, target.kind != .wallet,
                      target.isOpen(on: line.date), let last = lastKnown[to], line.date > last.date,
                      target.recordsTrades || last.balance != nil else { continue }
                moving.append(MoneyOnItsWay(from: line.key, to: to, date: line.date, amount: -line.amount))
            }
        }
        // Another of the account's trades or transactions near it is the same money.
        var arrived = trades.filter { $0.type == .deposit || $0.type == .withdrawal }
        return moving.sorted { $0.from < $1.from }.filter { move in
            if let same = arrived.firstIndex(where: {
                $0.account == move.to && $0.amount == move.amount && abs($0.date.days(to: move.date)) <= AccountBook.transferDays
            }) {
                arrived.remove(at: same)
                return false
            }
            return !(book.entries[move.to] ?? []).contains {
                $0.line.amount == move.amount && $0.line.otherAccount == move.from.account
                    && abs($0.line.date.days(to: move.date)) <= AccountBook.transferDays
            }
        }
    }

    /// Everything dated, by month.
    private func months(values: [Valuation], lines: [BankLine], trades: [Trade],
                        files: [ImportRecord]) -> [YearMonth: MonthFile] {
        // The app's own price for a day counts before a file's, and a later file's before an earlier one's.
        var prices: [PriceKey: PriceRecord] = [:]
        var fx: [FXKey: FXRecord] = [:]
        var indices: [IndexKey: IndexRecord] = [:]
        for file in files {
            for price in file.prices { prices[price.key] = price }
            for rate in file.fx { fx[rate.key] = rate }
            for value in file.indices { indices[value.key] = value }
        }
        prices.merge(self.prices) { $1 }
        fx.merge(self.fx) { $1 }
        indices.merge(self.indices) { $1 }

        var months: [YearMonth: MonthFile] = [:]
        func add<Record: FileRecord>(_ records: some Collection<Record>, to list: WritableKeyPath<MonthFile, [Record]>) {
            for (month, records) in Dictionary(grouping: records, by: \.date.yearMonth) {
                months[month, default: MonthFile(month: month)][keyPath: list] = records.sortedByKey()
            }
        }
        add(values, to: \.valuations)
        add(lines, to: \.lines)
        add(trades, to: \.trades)
        add(prices.values, to: \.prices)
        add(fx.values, to: \.fx)
        add(indices.values, to: \.indices)
        return months
    }
}

extension CalendarDate {
    static let distantPast: CalendarDate = "0001-01-01"
}
