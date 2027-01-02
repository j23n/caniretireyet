import Model

extension PlanDocument {
    /// Whether work has stopped by `date`: on the birthday at the plan's
    /// retirement age, or, when it looks for the earliest age, when no work
    /// phase lasts until then. Without a birth date a fixed age hasn't come.
    public func hasStoppedWork(by date: CalendarDate, birthDate: CalendarDate?) -> Bool {
        if let age = retirement.age.age { return birthDate.map { $0.adding(years: age) <= date } ?? false }
        return work.allSatisfy { phase in phase.until.date.map { $0 < date } ?? false }
    }
}
