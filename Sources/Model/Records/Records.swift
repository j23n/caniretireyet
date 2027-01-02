import Foundation

/// Everything the app saves (docs/RECORDS.md): what your files say, what you
/// said about it, and what the app noted. Nothing in it is worked out from
/// something else in it.
///
/// ``library()`` works out the ``Library`` that the screens, Tracker and
/// Planner read. ``record(_:over:)`` takes a change made to that library back
/// into the records.
public struct Records: Hashable, Sendable {
    public var settings: LibrarySettings
    public var accounts: [AccountID: Account]
    public var instruments: [InstrumentID: Instrument]
    public var plans: [PlanID: PlanDocument]
    /// The file formats it learned to read.
    public var importProfiles: [ImportProfileID: ImportProfile]
    /// The plan's answers and baselines.
    public var projections: [PlanID: PlanProjections]

    public var imports: [ImportID: ImportRecord]
    /// What you decided about a file's transactions.
    public var choices: [BankLineKey: LineChoice]
    /// The trades of files that you corrected.
    public var tradeChanges: [TradeKey: TradeChange]
    /// The transactions you typed, such as what you paid in cash.
    public var typedLines: [BankLineKey: BankLine]
    /// The trades you typed.
    public var typedTrades: [TradeKey: Trade]
    public var typedValues: [ValuationKey: TypedValue]
    public var paidIn: [String: PaidIn]
    public var gapAnswers: [GapKey: GapAnswer]
    public var paymentAnswers: [PaymentKey: PaymentAnswer]

    /// The prices, rates and index values that the app fetched or you typed.
    /// They count before a file's.
    public var prices: [PriceKey: PriceRecord]
    public var fx: [FXKey: FXRecord]
    public var indices: [IndexKey: IndexRecord]

    public init(settings: LibrarySettings = LibrarySettings()) {
        self.settings = settings
        accounts = [:]
        instruments = [:]
        plans = [:]
        importProfiles = [:]
        projections = [:]
        imports = [:]
        choices = [:]
        tradeChanges = [:]
        typedLines = [:]
        typedTrades = [:]
        typedValues = [:]
        paidIn = [:]
        gapAnswers = [:]
        paymentAnswers = [:]
        prices = [:]
        fx = [:]
        indices = [:]
    }
}

// MARK: - Files

extension Records {
    /// Adds files, or replaces those that are there already: the same file
    /// added again, read again, or moved to the right account. An account
    /// opens the day before its first file begins when that is earlier.
    public mutating func add(_ files: [ImportRecord]) {
        for file in files {
            imports[file.id] = file
            for days in file.covers {
                let before = days.first.adding(days: -1)
                if let opened = accounts[days.account]?.opened, before < opened { accounts[days.account]?.opened = before }
            }
        }
    }

    /// Takes back everything that was added together: the files, and what was
    /// typed with them. What you decided about the files' transactions stays,
    /// and counts again once a file brings them back.
    public mutating func removeBatch(_ batch: ImportMark) {
        imports = imports.filter { $0.value.batch != batch }
        typedValues = typedValues.filter { $0.value.batch != batch }
        paidIn = paidIn.filter { $0.value.batch != batch }
    }

    /// Takes one file back. Transactions that another file has too stay.
    public mutating func removeImport(_ id: ImportID) {
        imports[id] = nil
    }

    /// The files of `account`, or every file, the one added last first.
    public func imports(of account: AccountID? = nil) -> [ImportRecord] {
        imports.values.filter { file in account.map { file.accounts.contains($0) } ?? true }
            .sorted { ($1.addedAt, $1.id) < ($0.addedAt, $0.id) }
    }

    /// The days of `account` that its files cover, oldest first. Files that
    /// overlap or follow each other are one range.
    public func coverage(of account: AccountID) -> [CoveredDays] {
        CoveredDays.joined(imports.values.flatMap { $0.days(of: account) })
    }
}

extension CoveredDays {
    /// `ranges` of one account, oldest first, those that touch as one.
    static func joined(_ ranges: [CoveredDays]) -> [CoveredDays] {
        ranges.sorted { ($0.first, $0.last) < ($1.first, $1.last) }.reduce(into: []) { joined, next in
            if let last = joined.last, next.first <= last.last.adding(days: 1) {
                joined[joined.count - 1].last = max(last.last, next.last)
            } else {
                joined.append(next)
            }
        }
    }
}

extension TypedValue {
    /// What's left of a balance you set once it's removed: that the value
    /// it was set over is taken away, if it was.
    var withoutCorrection: TypedValue? {
        isHidden ? TypedValue(Valuation(account: value.account, date: value.date), isHidden: true) : nil
    }
}

// MARK: - What you say

extension Records {
    /// Notes what `account` was worth on `date`, and for an account whose
    /// values are typed what was paid in since the value before.
    public mutating func type(_ worth: Decimal, of account: AccountID, on date: CalendarDate, paidIn amount: Decimal? = nil,
                              batch: ImportMark? = nil) {
        let value = Valuation(account: account, date: date, balance: worth, source: .manual,
                              betweenCheckIns: !date.isEndOfMonth)
        typedValues[value.key] = TypedValue(value, batch: batch)
        if let opened = accounts[account]?.opened, date < opened { accounts[account]?.opened = date }
        // Typed again for the same day, it replaces what was paid in too.
        paidIn = paidIn.filter { $0.value.account != account || $0.value.date != date }
        if let amount {
            let paid = PaidIn(account: account, date: date, amount: amount, batch: batch)
            paidIn[paid.id] = paid
        }
    }

    /// Notes the balance that `account` really had at the end of `date`, for
    /// one whose transactions don't lead to it. What they're off by becomes
    /// a transaction of its own (``DataSource/correction``), which changes
    /// with the files added later, and goes once they add up.
    public mutating func setBalance(_ balance: Decimal, of account: AccountID, on date: CalendarDate, batch: ImportMark? = nil) {
        let key = ValuationKey(account: account, date: date)
        let isHidden = typedValues[key]?.isHidden ?? false
        type(balance, of: account, on: date, batch: batch)
        typedValues[key]?.isCorrection = true
        typedValues[key]?.isHidden = isHidden
    }

    /// Takes a balance you set back, with what you said about its
    /// correction. What the files say for the day counts again.
    public mutating func removeBalance(of account: AccountID, on date: CalendarDate) {
        let key = ValuationKey(account: account, date: date)
        guard let set = typedValues[key], set.isCorrection else { return }
        typedValues[key] = set.withoutCorrection
        choices[BankLineKey(account: account, date: date, id: .correction)] = nil
    }

    /// What an account's transactions lead to on a day, without the balance
    /// you set for it.
    public struct WorkedOutBalance: Hashable, Sendable {
        /// `nil` when no balance is known yet.
        public var amount: Decimal?
        /// Whether balances before and after the day agree with the
        /// transactions between them, so there's nothing to correct.
        public var addsUp: Bool
        /// Whether a balance is known before the day. Without one, the
        /// difference isn't a transaction: the others are counted from the
        /// balance you set.
        public var hasEarlier: Bool

        public init(amount: Decimal? = nil, addsUp: Bool, hasEarlier: Bool) {
            self.amount = amount
            self.addsUp = addsUp
            self.hasEarlier = hasEarlier
        }
    }

    public func workedOutBalance(of account: AccountID, on date: CalendarDate) -> WorkedOutBalance {
        guard let known = accounts[account] else { return WorkedOutBalance(addsUp: false, hasEarlier: false) }
        let book = AccountBook(self)
        let typed = typedValues.values.filter { $0.value.account == account }
            .compactMap { $0.isCorrection && $0.value.date >= date ? $0.withoutCorrection : $0 }
        let balances = BalanceBook(known, entries: book.entries[account] ?? [], files: book.files, typed: typed,
                                   choices: choices)
        return WorkedOutBalance(amount: balances.workedOut(on: date), addsUp: balances.addsUp(around: date),
                                hasEarlier: balances.hasEarlier(than: date))
    }

    /// Says what the money of a gap was; `nil` takes the answer back.
    public mutating func answer(_ gap: Gap, _ kind: GapAnswer.Kind?) {
        gapAnswers[gap.key] = kind.map { GapAnswer($0, difference: gap.difference) }
    }

    /// Says whether two transactions are one payment; `nil` takes the answer
    /// back.
    public mutating func answer(_ pair: PaymentPair, _ answer: PaymentAnswer?) {
        paymentAnswers[pair.key] = answer
    }
}
