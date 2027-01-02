import Model

extension Library {
    /// The value to bring `account` up to date with on `date`: the one it
    /// has that day, or else a new one without amounts. A new one is between
    /// two check-ins (``Model/Valuation/betweenCheckIns``), unless the
    /// library has no check-in yet.
    public func valueToUpdate(of account: AccountID, on date: CalendarDate) -> Valuation {
        var value = valuations(for: account).first { $0.date == date }
            ?? Valuation(account: account, date: date, betweenCheckIns: latestCheckInDate != nil)
        value.source = .manual
        return value
    }
}
