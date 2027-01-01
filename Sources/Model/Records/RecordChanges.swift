import Foundation

/// What is different between two ``Records``: what a save writes, what an undo
/// takes back, and what is made again on records that changed meanwhile.
public struct RecordChanges: Hashable, Sendable {
    /// One kind of record: what was there, and what is there now.
    public struct Of<Key: Hashable & Sendable, Value: Hashable & Sendable>: Hashable, Sendable {
        public struct Change: Hashable, Sendable {
            public var before: Value?
            public var after: Value?

            public init(before: Value?, after: Value?) {
                self.before = before
                self.after = after
            }
        }

        public var changes: [Key: Change] = [:]

        init(from old: [Key: Value], to new: [Key: Value]) {
            guard old != new else { return }
            for (key, value) in new where old[key] != value { changes[key] = Change(before: old[key], after: value) }
            for (key, value) in old where new[key] == nil { changes[key] = Change(before: value, after: nil) }
        }

        func apply(to records: inout [Key: Value]) {
            for (key, change) in changes { records[key] = change.after }
        }

        /// Puts back what was there, except where something else is there now.
        func undo(in records: inout [Key: Value]) {
            for (key, change) in changes where records[key] == change.after { records[key] = change.before }
        }
    }

    /// The settings are one record under one key.
    public var settings: Of<Int, LibrarySettings>
    public var accounts: Of<AccountID, Account>
    public var instruments: Of<InstrumentID, Instrument>
    public var plans: Of<PlanID, PlanDocument>
    public var importProfiles: Of<ImportProfileID, ImportProfile>
    public var baselines: Of<PlanItem<BaselineID>, Baseline>
    public var answers: Of<PlanItem<CalendarDate>, Headline>
    public var imports: Of<ImportID, ImportRecord>
    public var choices: Of<BankLineKey, LineChoice>
    public var tradeChanges: Of<TradeKey, TradeChange>
    public var typedLines: Of<BankLineKey, BankLine>
    public var typedTrades: Of<TradeKey, Trade>
    public var typedValues: Of<ValuationKey, TypedValue>
    public var paidIn: Of<String, PaidIn>
    public var gapAnswers: Of<GapKey, GapAnswer>
    public var paymentAnswers: Of<PaymentKey, PaymentAnswer>
    public var prices: Of<PriceKey, PriceRecord>
    public var fx: Of<FXKey, FXRecord>
    public var indices: Of<IndexKey, IndexRecord>

    public init(from old: Records, to new: Records) {
        settings = Of(from: [0: old.settings], to: [0: new.settings])
        accounts = Of(from: old.accounts, to: new.accounts)
        instruments = Of(from: old.instruments, to: new.instruments)
        plans = Of(from: old.plans, to: new.plans)
        importProfiles = Of(from: old.importProfiles, to: new.importProfiles)
        let isSamePlans = old.projections == new.projections
        baselines = Of(from: isSamePlans ? [:] : old.baselines, to: isSamePlans ? [:] : new.baselines)
        answers = Of(from: isSamePlans ? [:] : old.answers, to: isSamePlans ? [:] : new.answers)
        imports = Of(from: old.imports, to: new.imports)
        choices = Of(from: old.choices, to: new.choices)
        tradeChanges = Of(from: old.tradeChanges, to: new.tradeChanges)
        typedLines = Of(from: old.typedLines, to: new.typedLines)
        typedTrades = Of(from: old.typedTrades, to: new.typedTrades)
        typedValues = Of(from: old.typedValues, to: new.typedValues)
        paidIn = Of(from: old.paidIn, to: new.paidIn)
        gapAnswers = Of(from: old.gapAnswers, to: new.gapAnswers)
        paymentAnswers = Of(from: old.paymentAnswers, to: new.paymentAnswers)
        prices = Of(from: old.prices, to: new.prices)
        fx = Of(from: old.fx, to: new.fx)
        indices = Of(from: old.indices, to: new.indices)
    }

    public var isEmpty: Bool { self == RecordChanges(from: Records(), to: Records()) }
}

extension Records {
    /// Makes the changes here too, whatever was there.
    public mutating func apply(_ changes: RecordChanges) {
        if let after = changes.settings.changes[0]?.after { settings = after }
        change(changes, isUndo: false)
    }

    /// Takes the changes back, except where something was changed again since.
    public mutating func undo(_ changes: RecordChanges) {
        if let change = changes.settings.changes[0], change.after == settings, let before = change.before { settings = before }
        change(changes, isUndo: true)
    }

    private mutating func change(_ changes: RecordChanges, isUndo: Bool) {
        func make<Key, Value>(_ change: RecordChanges.Of<Key, Value>, _ records: inout [Key: Value]) {
            if isUndo { change.undo(in: &records) } else { change.apply(to: &records) }
        }
        make(changes.accounts, &accounts)
        make(changes.instruments, &instruments)
        make(changes.plans, &plans)
        make(changes.importProfiles, &importProfiles)
        if !changes.baselines.changes.isEmpty { make(changes.baselines, &baselines) }
        if !changes.answers.changes.isEmpty { make(changes.answers, &answers) }
        make(changes.imports, &imports)
        make(changes.choices, &choices)
        make(changes.tradeChanges, &tradeChanges)
        make(changes.typedLines, &typedLines)
        make(changes.typedTrades, &typedTrades)
        make(changes.typedValues, &typedValues)
        make(changes.paidIn, &paidIn)
        make(changes.gapAnswers, &gapAnswers)
        make(changes.paymentAnswers, &paymentAnswers)
        make(changes.prices, &prices)
        make(changes.fx, &fx)
        make(changes.indices, &indices)
    }
}

/// Something of one plan, such as its answer on a day.
public struct PlanItem<Item: Hashable & Comparable & Sendable>: Hashable, Comparable, Sendable {
    public var plan: PlanID
    public var item: Item

    public init(plan: PlanID, item: Item) {
        self.plan = plan
        self.item = item
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { (lhs.plan, lhs.item) < (rhs.plan, rhs.item) }
}

extension Records {
    /// Each plan's baselines.
    public var baselines: [PlanItem<BaselineID>: Baseline] {
        get {
            var all: [PlanItem<BaselineID>: Baseline] = [:]
            for (plan, saved) in projections { for (id, baseline) in saved.baselines { all[PlanItem(plan: plan, item: id)] = baseline } }
            return all
        }
        set {
            for plan in projections.keys { projections[plan]?.baselines = [:] }
            for (key, baseline) in newValue { projections[key.plan, default: PlanProjections()].baselines[key.item] = baseline }
            dropEmptyProjections()
        }
    }

    /// Each plan's answers, by day.
    public var answers: [PlanItem<CalendarDate>: Headline] {
        get {
            var all: [PlanItem<CalendarDate>: Headline] = [:]
            for (plan, saved) in projections {
                for headline in saved.headlines.values.flatMap(\.headlines) { all[PlanItem(plan: plan, item: headline.date)] = headline }
            }
            return all
        }
        set {
            for plan in projections.keys { projections[plan]?.headlines = [:] }
            for (key, headline) in newValue.sorted(by: { $0.key < $1.key }) {
                projections[key.plan, default: PlanProjections()].headlines[key.item.year, default: HeadlineFile()].headlines.append(headline)
            }
            dropEmptyProjections()
        }
    }

    private mutating func dropEmptyProjections() {
        projections = projections.filter { !$0.value.baselines.isEmpty || !$0.value.headlines.isEmpty }
    }
}
