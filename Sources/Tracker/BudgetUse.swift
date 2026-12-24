import Foundation
import Model

/// What was spent on something against its budget (UI.md, "The new
/// design"). Going over is information: it says by how much.
public struct BudgetUse: Hashable, Sendable {
    /// Where the spending stands.
    public enum Standing: Hashable, Sendable {
        /// Within a twentieth of the budget, over or under.
        case onBudget
        case left(Decimal)
        case over(Decimal)
    }

    public var spent: Decimal
    public var budget: Decimal

    public init(spent: Decimal, budget: Decimal) {
        self.spent = spent
        self.budget = budget
    }

    public var standing: Standing {
        let left = budget - spent
        if abs(left) * 20 <= budget { return .onBudget }
        return left > 0 ? .left(left) : .over(-left)
    }

    /// Its bar as shares of the larger of the two: what's spent within the
    /// budget, and what's beyond it. The rest is what's left. What's about
    /// on budget has nothing beyond it, as ``standing`` says.
    public var bar: (within: Double, over: Double) {
        let whole = max(spent, budget)
        guard whole > 0 else { return (0, 0) }
        if spent > budget, standing == .onBudget { return (1, 0) }
        let within = max(0, min(spent, budget)) / whole
        return (within.doubleValue, (max(0, spent - max(0, budget)) / whole).doubleValue)
    }
}
