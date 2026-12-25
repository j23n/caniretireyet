import Foundation
import Model

/// A change to a plan that's tried before it's kept (PLANNER.md, "Trying a
/// change"): the plan as it's saved, and the plan with the change.
public struct PlanTrial: Hashable, Sendable {
    /// The plan as it's saved.
    public private(set) var saved: PlanDocument
    /// The plan being tried.
    public var draft: PlanDocument

    public init(_ plan: PlanDocument) {
        saved = plan
        draft = plan
    }

    /// Whether nothing is changed.
    public var isEmpty: Bool { draft == saved }

    /// Moves the trial onto `plan`, the saved plan after another change to
    /// it, such as one from another device: the trial's changes stay, and
    /// everything it leaves alone is `plan`'s. Where both changed the same
    /// value, the trial's counts.
    ///
    /// Returns whether the trial goes on. It doesn't when something it
    /// changed is gone from `plan`, such as a spending line: `draft` is then
    /// `plan`, without any of the trial's changes.
    public mutating func rebase(onto plan: PlanDocument) -> Bool {
        guard plan != saved else { return true }
        let merged = PlanMerge.merge(base: saved, ours: draft, theirs: plan)
        saved = plan
        draft = merged ?? plan
        return merged != nil
    }
}

/// What a trial does to the day you could stop.
public struct TrialEffect: Hashable, Sendable {
    /// The day with the plan as it's saved.
    public var before: StopDay
    /// The day with the plan being tried.
    public var after: StopDay
    /// The day the plan being tried starts from.
    public var start: CalendarDate
    /// How sure stopping at the age picked is, when the trial picks one:
    /// that moves when work stops, not the day it could.
    public var pick: StopChance?

    public init(before: StopDay, after: StopDay, start: CalendarDate, pick: StopChance? = nil) {
        self.before = before
        self.after = after
        self.start = start
        self.pick = pick
    }

    /// How many Mondays sooner you could stop, or later below zero. `nil`
    /// when one of the plans never gets there.
    public var mondaysSooner: Int? { after.weeks(until: before, from: start) }
}

extension Planner {
    /// What `trial` does to the day you could stop: both plans meet the same
    /// 10,000 futures. `before` is the saved plan's day when it's known: a
    /// full run finds it the same way, as ``PlanAnswer/canRetireNow`` or
    /// ``PlanAnswer/earliestMonday``.
    public static func effect(of trial: PlanTrial, library: Library, before: StopDay? = nil,
                              options: PlannerOptions = PlannerOptions()) async throws -> TrialEffect {
        let start = trial.draft.startDate(in: library, today: options.today ?? .today())
        let saved: StopDay
        if let before { saved = before } else {
            saved = try await stopDay(of: trial.saved, library: library, options: options)
        }
        guard !trial.isEmpty else { return TrialEffect(before: saved, after: saved, start: start) }
        let near = saved == .now ? start : saved.date
        let after = try await stopDay(of: trial.draft, library: library, near: near, options: options)
        return TrialEffect(before: saved, after: after, start: start,
                           pick: try await pick(in: trial, start: start, library: library, options: options))
    }
}

extension Planner {
    /// How sure the age `trial` picks is; `nil` when it leaves the saved
    /// plan's age alone.
    private static func pick(in trial: PlanTrial, start: CalendarDate, library: Library, options: PlannerOptions)
        async throws -> StopChance? {
        guard trial.draft.retirement.age != trial.saved.retirement.age, let age = trial.draft.retirement.age.age,
              let birthDate = library.settings.person?.birthDate else { return nil }
        let day = monday(atAge: age, birthDate: birthDate, start: start)
        return try await chance(ofStopping: .monday(day), plan: trial.draft, library: library, options: options)
    }
}

/// Merges two changed copies of a plan, value by value, from its JSON.
enum PlanMerge {
    /// Something `ours` changed isn't in `theirs` anymore.
    private struct Gone: Error {}

    /// `base` with the changes of `ours` and of `theirs`; those of `ours`
    /// where both changed a value. `nil` when something `ours` changed is
    /// gone from `theirs`.
    static func merge(base: PlanDocument, ours: PlanDocument, theirs: PlanDocument) -> PlanDocument? {
        guard ours != base else { return theirs }
        do {
            guard let merged = try value(json(base), json(ours), json(theirs)) else { return nil }
            var plan = try JSONDecoder().decode(PlanDocument.self, from: JSONEncoder().encode(merged))
            // Each side's lines moved its totals. What no line is for is
            // merged on its own, and the lines there are now come on top.
            for stage in PlanSpending.Stage.allCases {
                let (was, mine, other) = (rest(base, stage), rest(ours, stage), rest(theirs, stage))
                plan.spending[stage] = max(0, (mine == was ? other : mine) + lines(plan, stage))
            }
            return plan
        } catch {
            return nil
        }
    }

    /// What the plan's lines without dates add up to.
    private static func lines(_ plan: PlanDocument, _ stage: PlanSpending.Stage) -> Decimal {
        plan.spending.lines.filter { !$0.isDated }.reduce(0) { $0 + $1[stage] }
    }

    /// The total without those lines, below zero when they're more.
    private static func rest(_ plan: PlanDocument, _ stage: PlanSpending.Stage) -> Decimal {
        plan.spending[stage] - lines(plan, stage)
    }

    private static func json(_ plan: PlanDocument) throws -> JSONValue {
        try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(plan))
    }

    private static func value(_ base: JSONValue?, _ ours: JSONValue?, _ theirs: JSONValue?) throws -> JSONValue? {
        // A plan leaves out an empty list, which isn't one taken away.
        let three = [base, ours, theirs]
        if three.contains(where: { $0?.arrayValue != nil }), three.contains(nil) {
            let none = JSONValue.array([])
            return try value(base ?? none, ours ?? none, theirs ?? none)
        }
        if ours == base { return theirs }
        if theirs == base || theirs == ours { return ours }
        guard let ours else { return nil }
        guard let theirs else {
            if base?.objectValue != nil, ours.objectValue != nil { throw Gone() }
            return ours
        }
        if let mine = ours.objectValue, let other = theirs.objectValue {
            let was = base?.objectValue ?? [:]
            var merged: [String: JSONValue] = [:]
            for key in Set(mine.keys).union(other.keys) {
                merged[key] = try value(was[key], mine[key], other[key])
            }
            return .object(merged)
        }
        if let mine = ours.arrayValue.flatMap(Items.init), let other = theirs.arrayValue.flatMap(Items.init),
           let was = Items(base?.arrayValue ?? []) {
            return .array(try items(was, mine, other))
        }
        return ours
    }

    /// The items of `theirs` in their order, each merged with ours, and the
    /// ones only `ours` has after the item they follow there.
    private static func items(_ base: Items, _ ours: Items, _ theirs: Items) throws -> [JSONValue] {
        var merged: [(key: String, value: JSONValue)] = []
        for key in theirs.keys {
            if let item = try value(base.byKey[key], ours.byKey[key], theirs.byKey[key]) { merged.append((key, item)) }
        }
        var place = 0
        for key in ours.keys {
            if let index = merged.firstIndex(where: { $0.key == key }) {
                place = index + 1
            } else if let item = try value(base.byKey[key], ours.byKey[key], nil) {
                merged.insert((key, item), at: place)
                place += 1
            }
        }
        return merged.map(\.value)
    }

    /// A list of objects by what tells them apart.
    private struct Items {
        var keys: [String] = []
        var byKey: [String: JSONValue] = [:]

        /// The first of these an item has is its key. Those with the same
        /// one, such as two events of one name, are told apart by their order.
        private static let identifying = ["id", "name", "account", "from", "fromAge", "year"]

        /// `nil` when an item isn't an object.
        init?(_ array: [JSONValue]) {
            for item in array {
                guard let object = item.objectValue else { return nil }
                let field = Self.identifying.first { object[$0] != nil }
                let name = field.map { "\($0) \(object[$0].map { "\($0)" } ?? "")" } ?? ""
                let key = (1...).lazy.map { "\(name) \($0)" }.first { byKey[$0] == nil } ?? name
                keys.append(key)
                byKey[key] = item
            }
        }
    }
}
