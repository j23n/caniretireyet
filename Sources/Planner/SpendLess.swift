import Foundation
import Model

/// A smaller budget to try for something you choose to spend on (UI.md,
/// "Today"): "Eat out for 50 € less a month".
public struct SpendLess: Hashable, Sendable {
    public var category: CategoryID
    /// How much less it is a month.
    public var amount: Decimal
    /// The plan with the smaller budget, before and after you stop.
    public var with: PlanDocument

    /// What it's looked for in, in this order: what most people can spend
    /// less on without moving or going without.
    static let categories: [CategoryID] = ["eating-out", "shopping", "travel"]
}

extension PlanDocument {
    /// A third less for the first of eating out, shopping and travel that
    /// has a budget, rounded down to 1, 2 or 5 and zeros. `nil` when none
    /// has one, or it's too small to say anything.
    public var spendLess: SpendLess? {
        for category in SpendLess.categories {
            let monthly = spending.amount(of: category, .working) / 12
            guard let less = Self.roundStep(below: monthly / 3), less >= 10 else { continue }
            var plan = self
            plan.spending.setBudget((monthly - less) * 12, of: category, from: spending)
            plan.spending.setRetired(following: true, from: spending)
            guard plan != self else { continue }
            return SpendLess(category: category, amount: less, with: plan)
        }
        return nil
    }

    /// The largest of 1, 2 or 5 times a power of ten that isn't above
    /// `amount`.
    private static func roundStep(below amount: Decimal) -> Decimal? {
        guard amount >= 1 else { return nil }
        var step: Decimal = 1
        while step * 10 <= amount { step *= 10 }
        return [5, 2, 1].map { step * $0 }.first { $0 <= amount }
    }
}
