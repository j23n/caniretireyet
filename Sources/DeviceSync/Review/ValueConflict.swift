import Foundation
import Model

/// An amount or age that two devices wrote differently, which the app asks
/// about: it changes net worth, what was saved, or the plan's date.
public struct ValueConflict: Sendable, Hashable, Identifiable {
    /// What it's about.
    public enum Subject: Sendable, Hashable {
        /// A field of an account's value.
        case value(ValuationKey, ValueField)
        /// An amount or age in a plan.
        case plan(PlanID, PlanField)
    }

    public var conflict: SyncConflict
    public var subject: Subject

    public init(conflict: SyncConflict, subject: Subject) {
        self.conflict = conflict
        self.subject = subject
    }

    public var id: String { conflict.id }

    /// The values, the one that counts until the person chooses first.
    public var versions: [SyncConflict.Version] { conflict.versions }

    public var measure: PlanField.Measure { if case .plan(_, let field) = subject { field.measure } else { .amount } }

    /// The library with `value` in the conflict's place, to show what
    /// choosing it does. `nil` when the place is gone or the value doesn't fit.
    public func applying(_ value: JSONValue, to library: Library) -> Library? {
        var library = library
        switch subject {
        case .value(let key, let field):
            guard let amount = value.decimal, var valuation = library.valuations(for: key.account).first(where: { $0.date == key.date }) else { return nil }
            valuation[keyPath: field.keyPath] = amount
            library.upsert(valuation)
        case .plan(let id, _):
            guard let plan = library.plans[id], let json = try? JSONValue(encoding: plan),
                  let changed = try? json.replacing(conflict.location[...], with: value)?.decode(as: PlanDocument.self) else { return nil }
            library.plans[id] = changed
        }
        return library
    }

    /// Whether the conflict's first value is the one in `library`, so that
    /// nobody has changed it since.
    public func counts(in library: Library) -> Bool { applying(conflict.shown, to: library) == library }
}

/// A field of an account's value that a person types, by its key in the file.
public enum ValueField: String, Sendable, Hashable, CaseIterable {
    case balance, cash, saved, moneyIn, moneyOut, tax, interest, oneOff

    /// Whether it's what the account holds, and not what moved.
    public var isBalance: Bool { self == .balance || self == .cash }

    /// Whether an account's bank lines say what it is.
    public var followsFromLines: Bool { !isBalance && self != .saved }

    var keyPath: WritableKeyPath<Valuation, Decimal?> {
        switch self {
        case .balance: \.balance
        case .cash: \.cash
        case .saved: \.saved
        case .moneyIn: \.moneyIn
        case .moneyOut: \.moneyOut
        case .tax: \.tax
        case .interest: \.interest
        case .oneOff: \.oneOff
        }
    }

    /// The field in the middle of a sentence: "Two amounts for money in".
    public var name: String {
        switch self {
        case .balance: "the balance"
        case .cash: "the cash"
        case .saved: "what you saved"
        case .moneyIn: "money in"
        case .moneyOut: "money out"
        case .tax: "tax"
        case .interest: "interest"
        case .oneOff: "one-offs"
        }
    }
}

/// An amount or age in a plan, in words.
public struct PlanField: Sendable, Hashable {
    /// In the middle of a sentence: "Two amounts for spending when retired".
    public var name: String
    /// "What will you spend when retired?"
    public var question: String
    public var measure: Measure

    public enum Measure: Sendable, Hashable {
        /// Money, once.
        case amount
        /// Money, by the year in the file. The app shows it by the month.
        case yearly
        /// An age, or a word in place of one: `earliest` or `retirement`.
        case age
    }

    init(_ name: String, _ question: String, _ measure: Measure) {
        self.name = name
        self.question = question
        self.measure = measure
    }

    /// What's at a place in a plan's file; `nil` for anything that isn't an
    /// amount or age.
    static func at(_ location: [String], in plan: PlanDocument, _ library: Library) -> PlanField? {
        switch location {
        case ["retirement", "age"]: return PlanField("when you retire", "When will you retire?", .age)
        case ["endAge"]: return PlanField("how long your money must last", "Until what age must your money last?", .age)
        case ["spending", "working"]: return PlanField("spending while working", "What will you spend while working?", .yearly)
        case ["spending", "retired"]: return PlanField("spending when retired", "What will you spend when retired?", .yearly)
        default: break
        }
        func named(_ name: String?, or other: String) -> String { name.flatMap { $0.isEmpty ? nil : $0 } ?? other }
        // A line has an ID, which is its place in the list
        // (``LibraryDocument``).
        if location.count == 4, location[0] == "spending", location[1] == "lines",
           let line = plan.spending.lines.first(where: { $0.id.rawValue == location[2] }) {
            let name = named(line.name, or: library.settings.category(line.effectiveGroup).name)
            switch location[3] {
            case "working": return PlanField("\(name) while working", "What will you spend on \(name) while working?", .yearly)
            case "retired": return PlanField("\(name) when retired", "What will you spend on \(name) when retired?", .yearly)
            default: return nil
            }
        }
        guard location.count == 3, let index = Int(location[1]) else { return nil }
        switch (location[0], location[2]) {
        case ("work", "netIncome") where plan.work.indices.contains(index):
            let name = plan.work[index].name.map { " from \($0)" } ?? ""
            return PlanField("your take-home pay\(name)", "What's your take-home pay\(name)?", .yearly)
        case ("pensions", let field) where plan.pensions.indices.contains(index):
            let name = named(plan.pensions[index].name, or: "your pension")
            if field == "perYear" { return PlanField(name, "How much is \(name)?", .yearly) }
            if field == "fromAge" { return PlanField("when \(name) starts", "When does \(name) start?", .age) }
        case ("income", let field) where plan.income.indices.contains(index):
            let name = named(plan.income[index].name, or: "other income")
            if field == "perYear" { return PlanField(name, "How much is \(name)?", .yearly) }
            if field == "from" { return PlanField("when \(name) starts", "When does \(name) start?", .age) }
            if field == "untilAge" { return PlanField("when \(name) stops", "When does \(name) stop?", .age) }
        case ("contributions", let field) where plan.contributions.indices.contains(index):
            let id = plan.contributions[index].account, name = library.accounts[id]?.name ?? id.rawValue
            if field == "perYear" { return PlanField("what goes into \(name)", "How much goes into \(name)?", .yearly) }
            if field == "amount" { return PlanField("what goes into \(name) once", "How much goes into \(name) once?", .amount) }
        case ("events", let field) where plan.events.indices.contains(index):
            let name = named(plan.events[index].name, or: "a one-off")
            if field == "amount" { return PlanField(name, "How much is \(name)?", .amount) }
            if field == "age" { return PlanField("when \(name) happens", "At what age does \(name) happen?", .age) }
        default: break
        }
        return nil
    }
}

extension SyncConflict: Identifiable {
    public var id: String { ([path] + location).joined(separator: "/") }

    /// When the latest of its values was written.
    public var latest: Date? { versions.compactMap(\.writtenAt).max() }
}

extension JSONValue {
    /// An amount or age as the files write it: a string or a number.
    public var decimal: Decimal? {
        switch self {
        case .number(let number): number
        case .string(let text): Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
        default: nil
        }
    }

    /// This value with another one at a place inside it. `nil` when the place
    /// isn't there.
    func replacing(_ location: ArraySlice<String>, with value: JSONValue) -> JSONValue? {
        guard let key = location.first else { return value }
        switch self {
        case .object(var members):
            guard members[key] != nil || location.count == 1,
                  let changed = members[key, default: .null].replacing(location.dropFirst(), with: value) else { return nil }
            members[key] = changed
            return .object(members)
        case .array(var items):
            guard let index = items.firstIndex(where: { $0["id"]?.stringValue == key }) ?? Int(key), items.indices.contains(index),
                  let changed = items[index].replacing(location.dropFirst(), with: value) else { return nil }
            items[index] = changed
            return .array(items)
        default: return nil
        }
    }
}
