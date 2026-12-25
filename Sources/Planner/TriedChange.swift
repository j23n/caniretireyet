import Foundation
import Model

/// One thing a plan being tried does differently from the saved one
/// (UI.md, "Try a change"), as the list of what's tried shows it.
public enum TriedChange: Hashable, Sendable, Identifiable {
    /// Work stops at an age you pick, or as early as it can again (`nil`).
    case stop(age: Int?)
    /// An idea, put into the plan or taken out of it.
    case idea(PlanIdea.Option)
    /// A cost or an income added to the plan, once.
    case event(PlanEvent)
    /// Spending added on top of the budget, from a day on.
    case line(PlanSpendingLine)
    /// Take-home pay a month until you stop.
    case takeHome(from: Decimal, to: Decimal)
    /// The budget until you stop, a month.
    case budget(from: Decimal, to: Decimal)
    /// Spending a month in retirement.
    case retiredSpending(from: Decimal, to: Decimal)
    /// What the money is in, now or later.
    case mix
    /// The share of futures the plan has to work in.
    case confidence(Decimal)
    /// Spending less after bad years.
    case flexible(Bool)
    /// Anything else, which has no place of its own in the list.
    case other

    public var id: String {
        switch self {
        case .stop: "stop"
        case .idea(let option): "idea \(option.idea.rawValue)"
        case .event(let event): "event \(event.name) \(event.timing)"
        case .line(let line): "line \(line.id.rawValue)"
        case .takeHome: "pay"
        case .budget: "budget"
        case .retiredSpending: "retired"
        case .mix: "mix"
        case .confidence: "confidence"
        case .flexible: "flexible"
        case .other: "other"
        }
    }
}

extension PlanLevers {
    /// What the tried plan does differently from the saved one; empty when
    /// nothing is tried.
    public var changes: [TriedChange] {
        guard draft != saved else { return [] }
        var changes: [TriedChange] = []
        // What's left of the plan once each change found is put back.
        var rest = draft
        if isChanged(.retirementAge) {
            changes.append(.stop(age: draft.retirement.age.age))
            rest.retirement.age = saved.retirement.age
        }
        let ideas = triedIdeas
        changes += ideas.map(TriedChange.idea)
        for idea in ideas { rest = PlanLevers(saved: saved, draft: rest, start: start, birthDate: birthDate)
            .toggling(idea.idea) }
        let events = rest.events.filter { !saved.events.contains($0) }
        if events.count == rest.events.count - saved.events.count {
            changes += events.map(TriedChange.event)
            rest.events = saved.events
        }
        let known = Set(saved.spending.lines.map(\.id))
        let lines = rest.spending.lines.filter { $0.isDated && !known.contains($0.id) }
        changes += lines.map(TriedChange.line)
        rest.spending.lines.removeAll(where: lines.contains)
        if isChanged(.takeHome) {
            changes.append(.takeHome(from: Decimal(wholeNumber: planned(.takeHome)),
                                     to: Decimal(wholeNumber: value(.takeHome))))
            rest.work = saved.work
        }
        if rest.spending.working != saved.spending.working || rest.spending.lines != saved.spending.lines {
            changes.append(.budget(from: saved.spending.working / 12, to: rest.spending.working / 12))
        } else if isChanged(.spending) {
            changes.append(.retiredSpending(from: saved.spending.retired / 12, to: rest.spending.retired / 12))
        }
        rest.spending.working = saved.spending.working
        rest.spending.retired = saved.spending.retired
        rest.spending.lines = saved.spending.lines
        if rest.portfolio != saved.portfolio {
            changes.append(.mix)
            rest.portfolio = saved.portfolio
        }
        if rest.simulation.confidence != saved.simulation.confidence {
            changes.append(.confidence(draft.simulation.effectiveConfidence))
            rest.simulation.confidence = saved.simulation.confidence
        }
        if rest.spending.flexible != saved.spending.flexible {
            changes.append(.flexible(draft.spending.flexible?.isEnabled ?? false))
            rest.spending.flexible = saved.spending.flexible
        }
        if rest != saved { changes.append(.other) }
        return changes
    }
}
