import Foundation
import Model
import SyncKit

/// Which entity of the store holds which record (docs/RECORDS.md, "In the
/// store"). Never change what a kind or a key means: other devices run other
/// versions of the app.
enum RecordEntities {
    enum Kind: String, CaseIterable {
        case settings, account, instrument, plan, format, baseline
        case imported = "import"
        /// What you said and what the app noted about the days of a month.
        case month
        /// The prices, rates and index values of a month.
        case market
    }

    /// The name of the one entity with the settings.
    static let settingsName = "library"

    static func id(_ kind: Kind, _ name: String) throws -> EntityID {
        guard let id = EntityID(kind: kind.rawValue, name: name) else { throw RecordStoreError.badName(name) }
        return id
    }

    /// A record whose JSON doesn't say its key.
    private struct Keyed<Key: Codable, Value: Codable>: Codable {
        var key: Key
        var value: Value
    }


    /// What a dated record's key starts with.
    private enum Prefix: String {
        case choice, trade, line, typedtrade, value, paid, gap, payment, answer, price, fx, index

        var kind: Kind {
            switch self {
            case .price, .fx, .index: .market
            default: .month
            }
        }
    }

    // MARK: Writing

    struct Writes: Sendable {
        var edits: [EntityID: EntityEdit] = [:]
        var deleted: Set<EntityID> = []

        mutating func set(_ id: EntityID, _ key: String, _ text: String) {
            edits[id, default: EntityEdit()].set[key] = text
            edits[id]?.removed.remove(key)
        }

        mutating func remove(_ id: EntityID, _ key: String) {
            guard edits[id]?.set[key] == nil else { return }
            edits[id, default: EntityEdit()].removed.insert(key)
        }
    }

    static func writes(for changes: RecordChanges) throws -> Writes {
        var writes = Writes()

        func whole<Key, Record: Encodable>(_ changes: RecordChanges.Of<Key, Record>, _ kind: Kind, name: (Key) -> String) throws {
            for (key, change) in changes.changes {
                let id = try id(kind, name(key))
                guard let after = change.after else {
                    writes.deleted.insert(id)
                    continue
                }
                let fields = try RecordFields.fields(of: after)
                let old = try change.before.map { try RecordFields.fields(of: $0) }
                writes.edits[id] = EntityEdit(set: fields.filter { old?[$0.key] != $0.value },
                                              removed: Set(old?.keys.filter { fields[$0] == nil } ?? []), isNew: old == nil)
            }
        }
        func dated<Key, Record>(_ changes: RecordChanges.Of<Key, Record>, _ prefix: Prefix,
                                date: (Key, Record) -> CalendarDate, name: (Key) -> String,
                                text: (Key, Record) throws -> String) throws {
            for (key, change) in changes.changes {
                let field = prefix.rawValue + "|" + name(key)
                if let after = change.after {
                    writes.set(try id(prefix.kind, date(key, after).yearMonth.description), field, try text(key, after))
                }
                if let before = change.before { writes.remove(try id(prefix.kind, date(key, before).yearMonth.description), field) }
            }
        }

        try whole(changes.settings, .settings) { _ in settingsName }
        try whole(changes.accounts, .account) { $0.rawValue }
        try whole(changes.instruments, .instrument) { $0.rawValue }
        try whole(changes.plans, .plan) { $0.rawValue }
        try whole(changes.importProfiles, .format) { $0.rawValue }
        try whole(changes.baselines, .baseline) { "\($0.plan)/\($0.item)" }
        for (key, change) in changes.imports.changes {
            let id = try id(.imported, key.rawValue)
            guard let after = change.after else {
                writes.deleted.insert(id)
                continue
            }
            writes.edits[id] = EntityEdit(set: ["record": try RecordJSON.text(of: after)], isNew: change.before == nil)
        }

        try dated(changes.choices, .choice, date: { key, _ in key.date }, name: name) { try RecordJSON.text(of: Keyed(key: $0, value: $1)) }
        try dated(changes.tradeChanges, .trade, date: { key, _ in key.date }, name: name) {
            try RecordJSON.text(of: Keyed(key: BankLineKey($0), value: $1))
        }
        try dated(changes.typedLines, .line, date: { key, _ in key.date }, name: name) { try RecordJSON.text(of: $1) }
        try dated(changes.typedTrades, .typedtrade, date: { key, _ in key.date }, name: name) { try RecordJSON.text(of: $1) }
        try dated(changes.typedValues, .value, date: { key, _ in key.date }, name: { "\($0.account)|\($0.date)" }) { try RecordJSON.text(of: $1) }
        try dated(changes.paidIn, .paid, date: { _, paid in paid.date }, name: { $0 }) { try RecordJSON.text(of: $1) }
        try dated(changes.gapAnswers, .gap, date: { key, _ in key.from }, name: { "\($0.account)|\($0.from)|\($0.through)" }) {
            try RecordJSON.text(of: Keyed(key: $0, value: $1))
        }
        try dated(changes.paymentAnswers, .payment, date: { key, _ in key.first.date }, name: { name($0.first) + "|" + name($0.second) }) {
            try RecordJSON.text(of: Keyed(key: $0, value: $1))
        }
        try dated(changes.answers, .answer, date: { key, _ in key.item }, name: { "\($0.plan)|\($0.item)" }) {
            try RecordJSON.text(of: Keyed(key: $0.plan, value: $1))
        }
        try dated(changes.prices, .price, date: { key, _ in key.date }, name: { "\($0.instrument)|\($0.date)" }) { try RecordJSON.text(of: $1) }
        try dated(changes.fx, .fx, date: { key, _ in key.date }, name: { "\($0.base)|\($0.quote)|\($0.date)" }) { try RecordJSON.text(of: $1) }
        try dated(changes.indices, .index, date: { key, _ in key.date }, name: { "\($0.index)|\($0.date)" }) { try RecordJSON.text(of: $1) }
        return writes
    }

    private static func name(_ key: BankLineKey) -> String { "\(key.account)|\(key.date)|\(key.id)" }
    private static func name(_ key: TradeKey) -> String { "\(key.account)|\(key.date)|\(key.id)" }

    // MARK: Reading

    /// What one entity holds, as records that hold nothing else.
    struct Part: Sendable {
        var records = Records()
        /// What couldn't be read: fields that a newer version wrote, or the
        /// whole entity.
        var unreadable: Set<String> = []
        var hasSettings = false
    }

    static func read(_ id: EntityID, _ fields: EntityFields) -> Part {
        var part = Part()
        // A kind that a newer version added.
        guard let kind = Kind(rawValue: id.kind) else { return part }
        do {
            switch kind {
            case .settings:
                part.records.settings = try RecordFields.record(from: fields)
                part.hasSettings = true
            case .account: part.records.accounts[AccountID(rawValue: id.name)] = try RecordFields.record(from: fields)
            case .instrument: part.records.instruments[InstrumentID(rawValue: id.name)] = try RecordFields.record(from: fields)
            case .plan: part.records.plans[PlanID(rawValue: id.name)] = try RecordFields.record(from: fields)
            case .format: part.records.importProfiles[ImportProfileID(rawValue: id.name)] = try RecordFields.record(from: fields)
            case .baseline:
                guard let slash = id.name.firstIndex(of: "/") else { throw RecordStoreError.badName(id.name) }
                let plan = PlanID(rawValue: String(id.name[..<slash]))
                let baseline = BaselineID(rawValue: String(id.name[id.name.index(after: slash)...]))
                part.records.projections[plan] = PlanProjections(baselines: [baseline: try RecordFields.record(from: fields)])
            case .imported:
                guard let text = fields["record"] else { throw RecordStoreError.notAnObject }
                part.records.imports[ImportID(rawValue: id.name)] = try RecordJSON.value(from: text)
            case .month, .market:
                for (field, text) in fields {
                    do { try read(field, text, into: &part.records) } catch { part.unreadable.insert("\(id)|\(field)") }
                }
            }
        } catch {
            part.unreadable = [id.description]
        }
        return part
    }

    private static func read(_ field: String, _ text: String, into records: inout Records) throws {
        // A prefix that a newer version added.
        guard let prefix = Prefix(rawValue: String(field.prefix { $0 != "|" })) else { return }
        switch prefix {
        case .choice:
            let read = try RecordJSON.value(Keyed<BankLineKey, LineChoice>.self, from: text)
            records.choices[read.key] = read.value
        case .trade:
            let read = try RecordJSON.value(Keyed<BankLineKey, TradeChange>.self, from: text)
            records.tradeChanges[TradeKey(read.key)] = read.value
        case .line:
            let line = try RecordJSON.value(BankLine.self, from: text)
            records.typedLines[line.key] = line
        case .typedtrade:
            let trade = try RecordJSON.value(Trade.self, from: text)
            records.typedTrades[trade.key] = trade
        case .value:
            let value = try RecordJSON.value(TypedValue.self, from: text)
            records.typedValues[value.value.key] = value
        case .paid:
            let paid = try RecordJSON.value(PaidIn.self, from: text)
            records.paidIn[paid.id] = paid
        case .gap:
            let read = try RecordJSON.value(Keyed<GapKey, GapAnswer>.self, from: text)
            records.gapAnswers[read.key] = read.value
        case .payment:
            let read = try RecordJSON.value(Keyed<PaymentKey, PaymentAnswer>.self, from: text)
            records.paymentAnswers[read.key] = read.value
        case .answer:
            let read = try RecordJSON.value(Keyed<PlanID, Headline>.self, from: text)
            records.projections[read.key, default: PlanProjections()]
                .headlines[read.value.date.year, default: HeadlineFile()].headlines.append(read.value)
        case .price:
            let price = try RecordJSON.value(PriceRecord.self, from: text)
            records.prices[price.key] = price
        case .fx:
            let rate = try RecordJSON.value(FXRecord.self, from: text)
            records.fx[rate.key] = rate
        case .index:
            let value = try RecordJSON.value(IndexRecord.self, from: text)
            records.indices[value.key] = value
        }
    }

    // MARK: What belongs to an entity

    /// The records that are in the entity `id`, with no others.
    static func part(_ id: EntityID, of records: Records) -> Records {
        var part = Records()
        guard let kind = Kind(rawValue: id.kind) else { return part }
        switch kind {
        case .settings: part.settings = records.settings
        case .account: part.accounts = only(AccountID(rawValue: id.name), of: records.accounts)
        case .instrument: part.instruments = only(InstrumentID(rawValue: id.name), of: records.instruments)
        case .plan: part.plans = only(PlanID(rawValue: id.name), of: records.plans)
        case .format: part.importProfiles = only(ImportProfileID(rawValue: id.name), of: records.importProfiles)
        case .baseline: part.baselines = records.baselines.filter { "\($0.key.plan)/\($0.key.item)" == id.name }
        case .imported: part.imports = only(ImportID(rawValue: id.name), of: records.imports)
        case .month:
            func isIn(_ date: CalendarDate) -> Bool { date.yearMonth.description == id.name }
            part.choices = records.choices.filter { isIn($0.key.date) }
            part.tradeChanges = records.tradeChanges.filter { isIn($0.key.date) }
            part.typedLines = records.typedLines.filter { isIn($0.key.date) }
            part.typedTrades = records.typedTrades.filter { isIn($0.key.date) }
            part.typedValues = records.typedValues.filter { isIn($0.key.date) }
            part.paidIn = records.paidIn.filter { isIn($0.value.date) }
            part.gapAnswers = records.gapAnswers.filter { isIn($0.key.from) }
            part.paymentAnswers = records.paymentAnswers.filter { isIn($0.key.first.date) }
            part.answers = records.answers.filter { isIn($0.key.item) }
        case .market:
            func isIn(_ date: CalendarDate) -> Bool { date.yearMonth.description == id.name }
            part.prices = records.prices.filter { isIn($0.key.date) }
            part.fx = records.fx.filter { isIn($0.key.date) }
            part.indices = records.indices.filter { isIn($0.key.date) }
        }
        return part
    }

    private static func only<Key, Record>(_ key: Key, of records: [Key: Record]) -> [Key: Record] {
        records[key].map { [key: $0] } ?? [:]
    }
}

private extension BankLineKey {
    init(_ key: TradeKey) { self.init(account: key.account, date: key.date, id: BankLineID(rawValue: key.id.rawValue)) }
}

private extension TradeKey {
    init(_ key: BankLineKey) { self.init(account: key.account, date: key.date, id: TradeID(rawValue: key.id.rawValue)) }
}
