import Foundation
import Model
import Planner
import Tracker

extension Library {
    /// Replaces first launch's round amounts with the accounts that stand for
    /// them (`replacement(of:)`): each closes the day before their values
    /// start, continued by its successor, or goes when they reach back to
    /// its day. Plans pay into the account that takes its place. Estimates
    /// that nothing replaces stay.
    mutating func replaceStartingEstimates() {
        for estimate in openStartingEstimates {
            guard let replacement = replacement(of: estimate) else { continue }
            handOverContributions(of: estimate, replacement: replacement)
            switch replacement {
            case .remove:
                accounts[estimate.id] = nil
                for valuation in valuations(for: estimate.id) { removeValuation(valuation.key) }
                removeReferences(to: estimate.id)
            case .close(let date, let successor):
                accounts[estimate.id]?.closed = date
                accounts[estimate.id]?.successor = successor
            }
        }
    }

    /// Gives the main plan what the bank's files say of a month, while it
    /// still has the pay and spending that first launch asked for
    /// (`guess`, a ``Planner/PlanDocument/monthFingerprint``).
    mutating func replaceGuessedMonth(_ guess: String?) {
        guard let guess, let id = settings.mainPlan, var plan = plans[id], plan.monthFingerprint == guess,
              let month = Valuator(library: self).typicalMonth(in: self), plan.differs(from: month) else { return }
        plan.setMonthly(from: month, asOf: latestValuationDate ?? .today())
        plans[id] = plan
    }
}

extension Records {
    /// What files bring to the accounts and the plan of first launch.
    mutating func replaceGuesses(month guess: String?) {
        let before = library()
        var after = before
        after.replaceStartingEstimates()
        after.replaceGuessedMonth(guess)
        if after != before { record(after, over: before) }
    }
}
