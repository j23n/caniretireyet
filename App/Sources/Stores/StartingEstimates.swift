import Foundation
import Model
import Planner
import Tracker

extension Library {
    /// Replaces first launch's round amounts with the accounts that stand for
    /// them (`replacement(of:)`): each closes the day before their values
    /// start, continued by its successor, or goes when they reach back to
    /// its day. Plans pay into the account that takes its place. Of an
    /// estimate that new accounts hold only a small part of, the rest stays
    /// (`remainder(of:since:on:)`). `before` is the library without them.
    mutating func replaceStartingEstimates(since before: Library, on date: CalendarDate) {
        for estimate in openStartingEstimates {
            guard let rest = remainder(of: estimate, since: before, on: date) else { continue }
            guard rest == 0, let replacement = replacement(of: estimate) else {
                lower(estimate, to: rest, since: before)
                continue
            }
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
    /// (`guess`, a ``Planner/PlanDocument/monthFingerprint``). One month or
    /// two can be far from the others, so it takes three.
    mutating func replaceGuessedMonth(_ guess: String?) {
        guard let guess, let id = settings.mainPlan, var plan = plans[id], plan.monthFingerprint == guess,
              let month = Valuator(library: self).typicalMonth(in: self), month.months.count >= 3, plan.differs(from: month) else { return }
        plan.setMonthly(from: month, asOf: latestValuationDate ?? .today())
        plans[id] = plan
    }
}

extension Records {
    /// What files and typed values bring to the accounts and the plan of
    /// first launch, since the library was `earlier`.
    mutating func replaceGuesses(month guess: String?, since earlier: Library, today: CalendarDate) {
        let before = library()
        var after = before
        after.replaceStartingEstimates(since: earlier, on: today)
        after.replaceGuessedMonth(guess)
        if after != before { record(after, over: before) }
    }
}
