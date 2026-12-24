import Foundation
import Model

/// The mix of shares and the rest until you stop and after
/// (PLANNER.md, "Shares until you stop and after"), and setting its shares
/// for one of the two. The rest keeps the proportions it has in the saved
/// plan, so moving the shares there and back changes nothing.
public struct StageMixes: Hashable, Sendable {
    /// The saved plan's portfolio.
    public let saved: PlanPortfolio
    /// What the money you can draw holds today, in whole percentages.
    public let today: AssetMix
    /// Age today.
    public let currentAge: Int
    /// The age you stop at, where a new mix for after goes among the plan's changes with age.
    public let stopAge: Int

    public init(saved: PlanPortfolio, today: AssetMix, currentAge: Int, stopAge: Int) {
        self.saved = saved
        self.today = today
        self.currentAge = currentAge
        self.stopAge = stopAge
    }

    /// The mix of `portfolio` in `stage`: until you stop the one in force
    /// now, today's without one; after, the one from retirement, else the
    /// one in force at the age you stop.
    public func mix(of portfolio: PlanPortfolio, _ stage: PlanSpending.Stage) -> AssetMix {
        if stage == .retired, let step = Self.retirementStep(in: portfolio) {
            return portfolio.targetMixByAge[step].mix
        }
        return byAge(portfolio, at: stage == .working ? currentAge : max(currentAge, stopAge))
    }

    /// The mix in force at `age` when nothing changes at retirement.
    private func byAge(_ portfolio: PlanPortfolio, at age: Int) -> AssetMix {
        var portfolio = portfolio
        portfolio.foldTargetMixSteps(passedBy: age)
        return portfolio.targetMix ?? today
    }

    /// A change of the mix at an age, whatever day you stop.
    public struct AgeChange: Hashable, Sendable, Identifiable {
        public var age: Int
        public var mix: AssetMix

        public var id: Int { age }
    }

    /// The plan's other changes: those at an age to come.
    public func changesWithAge(in portfolio: PlanPortfolio) -> [AgeChange] {
        portfolio.targetMixByAge.compactMap { step in
            guard let age = step.fromAge.age, age > currentAge else { return nil }
            return AgeChange(age: age, mix: step.mix)
        }
    }

    /// Makes shares `percent` of the mix in `stage`. After you stop follows
    /// until you stop, until it's set to something else.
    public func setShares(_ percent: Int, in stage: PlanSpending.Stage, of portfolio: inout PlanPortfolio) {
        let base = mix(of: saved, stage)
        let mix = Self.mix(base, shares: percent)
        switch stage {
        case .working:
            portfolio.foldTargetMixSteps(passedBy: currentAge)
            if mix == base {
                var saved = saved
                saved.foldTargetMixSteps(passedBy: currentAge)
                portfolio.targetMix = saved.targetMix
            } else {
                portfolio.targetMix = mix
            }
        case .retired:
            let follows = byAge(portfolio, at: max(currentAge, stopAge))
            if let step = Self.retirementStep(in: portfolio) {
                portfolio.targetMixByAge[step].mix = mix
                // Its own mix goes when it's the same as before, unless the plan had one.
                if Self.retirementStep(in: saved) == nil, mix == follows {
                    portfolio.targetMixByAge.remove(at: step)
                }
            } else if mix != follows {
                let steps = portfolio.targetMixByAge
                let index = steps.firstIndex { ($0.fromAge.age ?? 0) > stopAge } ?? steps.endIndex
                portfolio.targetMixByAge.insert(TargetMixStep(fromAge: .retirement, mix: mix), at: index)
            }
        }
        // Folding alone is no change.
        var folded = saved
        folded.foldTargetMixSteps(passedBy: currentAge)
        if portfolio == folded { portfolio = saved }
    }

    /// `base` with `percent` in shares and the rest in proportion, in whole
    /// percentages; bonds when it's all shares.
    static func mix(_ base: AssetMix, shares percent: Int) -> AssetMix {
        let percent = min(100, max(0, percent))
        let whole = PlanTargetMixModel.wholePercentages(base.shares.mapValues(\.doubleValue))
        guard Decimal(percent) / 100 != whole[.equity] else { return base }
        var shares = base.shares.filter { $0.key != .equity && $0.value > 0 }.mapValues(\.doubleValue)
        if shares.isEmpty { shares = [.bonds: 1] }
        let rest = shares.values.reduce(0, +)
        shares = shares.mapValues { $0 / rest * Double(100 - percent) }
        shares[.equity] = Double(percent)
        return PlanTargetMixModel.wholePercentages(shares)
    }

    private static func retirementStep(in portfolio: PlanPortfolio) -> Int? {
        portfolio.targetMixByAge.lastIndex { $0.fromAge == .retirement }
    }
}

extension StartingMix {
    /// How much of the money you can draw to move out of shares today to
    /// hold what `mix` says, in ``currency``, and into them below zero; `nil` without any.
    public func sharesToMove(toMatch mix: AssetMix) -> Double? {
        let total = accessible.values.filter { $0 > 0 }.reduce(0, +)
        guard total > 0, mix.total > 0 else { return nil }
        return max(0, accessible[.equity] ?? 0) - (mix[.equity] / mix.total).doubleValue * total
    }
}

extension Planner {
    /// A bad year of a mix of assets, rebalanced every year: one in twenty
    /// is this bad or worse, after inflation. Without volatility every year
    /// is the mix's mean.
    public static func badYear(of mix: [AssetClass: Double], assumptions: PlanAssumptions) -> Double {
        let classes = mix.filter { $0.value > 0 }.keys.sorted()
        guard !classes.isEmpty else { return 0 }
        var issues: [PlanIssue] = []
        let model = ReturnModel(assumptions: assumptions, heldClasses: classes, issues: &issues)
        let values = classes.map { mix[$0] ?? 0 }, total = values.reduce(0, +)
        return ReturnModel.badYear(of: values, expected: model.expected, covariances: model.covariances)
            ?? zip(values, model.expected).reduce(0) { $0 + $1.0 / total * $1.1 }
    }
}
