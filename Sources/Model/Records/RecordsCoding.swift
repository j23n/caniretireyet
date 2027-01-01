/// The records as one JSON file: the backup, and a copy to keep. Lists are
/// sorted, so the same records are the same file.
extension Records: Codable {
    enum CodingKeys: String, CodingKey {
        case version, settings, accounts, instruments, plans, importProfiles, baselines, answers, imports, choices
        case tradeChanges, typedLines, typedTrades, typedValues, paidIn, gapAnswers, paymentAnswers, prices, fx, indices
    }

    /// The version this app writes.
    public static let currentVersion = 1

    private struct Keyed<Key: Codable, Value: Codable>: Codable {
        var key: Key
        var value: Value
    }

    private struct OfPlan<Value: Codable>: Codable {
        var plan: PlanID
        var value: Value
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let version = try c.decode(Int.self, forKey: .version)
        guard version <= Self.currentVersion else {
            throw DecodingError.dataCorruptedError(forKey: .version, in: c, debugDescription: "Written by a newer version of the app.")
        }
        self.init(settings: try c.decode(LibrarySettings.self, forKey: .settings))
        func keyed<Key: Hashable & Codable, Value: Codable>(_ key: CodingKeys) throws -> [Key: Value] {
            let pairs = try c.decodeArray([Keyed<Key, Value>].self, forKey: key)
            return Dictionary(pairs.map { ($0.key, $0.value) }) { $1 }
        }
        func listed<Key: Hashable, Value: Codable>(_ key: CodingKeys, by id: (Value) -> Key) throws -> [Key: Value] {
            Dictionary(try c.decodeArray([Value].self, forKey: key).map { (id($0), $0) }) { $1 }
        }
        accounts = try listed(.accounts) { $0.id }
        instruments = try listed(.instruments) { $0.id }
        plans = try listed(.plans) { $0.id }
        importProfiles = try listed(.importProfiles) { $0.id }
        for item in try c.decodeArray([OfPlan<Keyed<BaselineID, Baseline>>].self, forKey: .baselines) {
            projections[item.plan, default: PlanProjections()].baselines[item.value.key] = item.value.value
        }
        for item in try c.decodeArray([OfPlan<Keyed<Int, HeadlineFile>>].self, forKey: .answers) {
            projections[item.plan, default: PlanProjections()].headlines[item.value.key] = item.value.value
        }
        imports = try listed(.imports) { $0.id }
        choices = try keyed(.choices)
        tradeChanges = Dictionary(try c.decodeArray([Keyed<BankLineKey, TradeChange>].self, forKey: .tradeChanges).map {
            (TradeKey(account: $0.key.account, date: $0.key.date, id: TradeID(rawValue: $0.key.id.rawValue)), $0.value)
        }) { $1 }
        typedLines = try listed(.typedLines) { $0.key }
        typedTrades = try listed(.typedTrades) { $0.key }
        typedValues = try listed(.typedValues) { $0.value.key }
        paidIn = try listed(.paidIn) { $0.id }
        gapAnswers = try keyed(.gapAnswers)
        paymentAnswers = try keyed(.paymentAnswers)
        prices = try listed(.prices) { $0.key }
        fx = try listed(.fx) { $0.key }
        indices = try listed(.indices) { $0.key }
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(Self.currentVersion, forKey: .version)
        try c.encode(settings, forKey: .settings)
        func sorted<Key: Comparable, Value>(_ records: [Key: Value]) -> [Value] {
            records.sorted { $0.key < $1.key }.map(\.value)
        }
        func keyed<Key: Comparable & Codable, Value: Codable>(_ records: [Key: Value]) -> [Keyed<Key, Value>] {
            records.sorted { $0.key < $1.key }.map { Keyed(key: $0.key, value: $0.value) }
        }
        try c.encodeIfNotEmpty(sorted(accounts), forKey: .accounts)
        try c.encodeIfNotEmpty(sorted(instruments), forKey: .instruments)
        try c.encodeIfNotEmpty(sorted(plans), forKey: .plans)
        try c.encodeIfNotEmpty(sorted(importProfiles), forKey: .importProfiles)
        let saved = projections.sorted { $0.key < $1.key }
        try c.encodeIfNotEmpty(saved.flatMap { plan, saved in keyed(saved.baselines).map { OfPlan(plan: plan, value: $0) } },
                               forKey: .baselines)
        try c.encodeIfNotEmpty(saved.flatMap { plan, saved in keyed(saved.headlines).map { OfPlan(plan: plan, value: $0) } },
                               forKey: .answers)
        try c.encodeIfNotEmpty(sorted(imports), forKey: .imports)
        try c.encodeIfNotEmpty(keyed(choices), forKey: .choices)
        try c.encodeIfNotEmpty(tradeChanges.sorted { $0.key < $1.key }.map { key, change in
            Keyed(key: BankLineKey(account: key.account, date: key.date, id: BankLineID(rawValue: key.id.rawValue)), value: change)
        }, forKey: .tradeChanges)
        try c.encodeIfNotEmpty(sorted(typedLines), forKey: .typedLines)
        try c.encodeIfNotEmpty(sorted(typedTrades), forKey: .typedTrades)
        try c.encodeIfNotEmpty(sorted(typedValues), forKey: .typedValues)
        try c.encodeIfNotEmpty(sorted(paidIn), forKey: .paidIn)
        try c.encodeIfNotEmpty(keyed(gapAnswers), forKey: .gapAnswers)
        try c.encodeIfNotEmpty(keyed(paymentAnswers), forKey: .paymentAnswers)
        try c.encodeIfNotEmpty(sorted(prices), forKey: .prices)
        try c.encodeIfNotEmpty(sorted(fx), forKey: .fx)
        try c.encodeIfNotEmpty(sorted(indices), forKey: .indices)
    }
}
