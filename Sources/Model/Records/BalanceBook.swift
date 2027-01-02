import Foundation

/// One bank account's balances, day by day: the ones its files and you give,
/// and those its transactions lead to between them.
struct BalanceBook {
    /// A balance that is known, or follows from one that is.
    struct Known {
        var date: CalendarDate
        var amount: Decimal
        /// What you typed, or had in an earlier version of the app.
        var typed: TypedValue?
        /// What a file gives besides the balance, such as a note.
        var given: Valuation?
    }

    /// The transactions between two known balances that don't lead from one to
    /// the other.
    struct Break {
        var from: Known
        var through: Known
        /// What's missing: below zero when money left that no transaction says.
        var difference: Decimal
    }

    let account: Account
    /// The transactions that count, by day, with the corrections.
    private(set) var lines: [BankLine]
    /// The days its bank's files cover.
    let days: [CoveredDays]
    private(set) var known: [Known] = []
    private(set) var breaks: [Break] = []
    /// Those of ``known`` that were given, not worked out.
    private var given: [Known] = []
    /// The days whose value you deleted.
    private let hidden: Set<CalendarDate>
    /// ``lines`` added up: the total before each one.
    private var totals: [Decimal]

    /// What you said about a correction, by its key, is in `choices`.
    init(_ account: Account, entries: [AccountBook.Entry], files: [ImportRecord], typed: [TypedValue],
         choices: [BankLineKey: LineChoice]) {
        self.account = account
        let counted = entries.filter { !$0.line.isRemoved }
        lines = counted.map(\.line)
        totals = Self.totals(of: lines)
        // A broker's file has no balances, and its trades don't lead to one here.
        days = CoveredDays.joined(files.filter { file in !file.trades.contains { $0.account == account.id } }
            .flatMap { $0.days(of: account.id) })

        var byDate: [CalendarDate: Known] = [:]
        for (number, file) in files.enumerated() {
            let last = file.days(of: account.id).map(\.last).max()
            for value in file.values where value.account == account.id {
                guard var amount = value.balance ?? value.cash else { continue }
                // A file made during its last day has the balance of that
                // moment. What a later file has for the day came after it.
                if value.date == last {
                    amount = counted.reduce(amount) {
                        $1.line.date == last && !$1.files.contains(number) && !$1.files.isEmpty ? $0 + $1.line.amount : $0
                    }
                }
                byDate[value.date] = Known(date: value.date, amount: amount, given: value)
            }
        }
        for typed in typed where !typed.isCorrection {
            if typed.isHidden {
                byDate[typed.value.date] = nil
            } else if let amount = typed.value.balance ?? typed.value.cash {
                byDate[typed.value.date] = Known(date: typed.value.date, amount: amount, typed: typed)
            }
        }
        hidden = Set(typed.filter(\.isHidden).map(\.value.date))
        given = byDate.values.sorted { $0.date < $1.date }
        for typed in typed.filter(\.isCorrection).sorted(by: { $0.value.date < $1.value.date }) {
            correct(to: typed, entries: counted, files: files, choices: choices)
        }
        known = given
        addEnds()
        findBreaks()
    }

    private static func totals(of lines: [BankLine]) -> [Decimal] {
        lines.reduce(into: [Decimal(0)]) { $0.append($0[$0.count - 1] + $1.amount) }
    }

    // MARK: Balances you set

    /// What the transactions lead to on `date`: from the balance given
    /// before it, or else from the next one. `nil` without any.
    func workedOut(on date: CalendarDate) -> Decimal? {
        if let before = given.last(where: { $0.date < date }) {
            return before.amount + total(after: before.date, through: date)
        }
        return given.first { $0.date >= date }.map { $0.amount - total(after: date, through: $0.date) }
    }

    /// Whether a balance was given before `date`, to count what the
    /// transactions are off by from.
    func hasEarlier(than date: CalendarDate) -> Bool { given.contains { $0.date < date } }

    /// Whether the transactions lead from a balance given before `date` to
    /// one given after it, so there's nothing to correct between them.
    func addsUp(around date: CalendarDate) -> Bool {
        guard let before = given.last(where: { $0.date < date }), let after = given.first(where: { $0.date > date })
        else { return false }
        return after.amount - before.amount == total(after: before.date, through: after.date)
    }

    /// Takes a balance you set, and adds what the transactions are off by as
    /// one of its own on that day. A balance that isn't needed anymore,
    /// because files add up around it, doesn't count.
    private mutating func correct(to typed: TypedValue, entries: [AccountBook.Entry], files: [ImportRecord],
                                  choices: [BankLineKey: LineChoice]) {
        let date = typed.value.date
        guard var amount = typed.value.balance, !addsUp(around: date) else { return }
        if hasEarlier(than: date), let worked = workedOut(on: date), worked != amount {
            if Self.isFromLater(amount - worked, on: date, since: typed, entries: entries, files: files) {
                amount = worked
            } else {
                var line = BankLine(account: account.id, date: date, id: .correction, amount: amount - worked,
                                    text: "Balance correction", statementClass: .ignore, confirmed: true,
                                    source: .correction)
                choices[line.key]?.apply(to: &line)
                line.removed = nil
                lines.insert(line, at: end(date))
                totals = Self.totals(of: lines)
            }
        }
        given.removeAll { $0.date == date }
        given.append(Known(date: date, amount: amount, typed: typed))
        given.sort { $0.date < $1.date }
    }

    /// Whether a balance set during its own day is only off by transactions
    /// of that day that came after it: some that files added on a later day
    /// have, and no earlier one.
    private static func isFromLater(_ difference: Decimal, on date: CalendarDate, since typed: TypedValue,
                                    entries: [AccountBook.Entry], files: [ImportRecord]) -> Bool {
        guard typed.batch?.day == date else { return false }
        let later = entries.filter { entry in
            entry.line.date == date && !entry.files.isEmpty
                && entry.files.allSatisfy { files[$0].batch.day.map { $0 > date } ?? false }
        }.map(\.line.amount)
        // Every sum of some of them; a day with more is left alone.
        guard !later.isEmpty, later.count <= 10 else { return false }
        return later.reduce(into: Set([Decimal(0)])) { sums, amount in sums.formUnion(sums.map { $0 + amount }) }
            .contains(-difference)
    }

    /// The amount of the transactions after `from` through `through`.
    func total(after from: CalendarDate, through: CalendarDate) -> Decimal {
        totals[end(through)] - totals[end(from)]
    }

    /// The transactions after `from` through `through`.
    func lines(after from: CalendarDate, through: CalendarDate) -> ArraySlice<BankLine> {
        lines[end(from)..<max(end(from), end(through))]
    }

    /// How many transactions there are through `date`.
    private func end(_ date: CalendarDate) -> Int {
        (lines.lastIndex(onOrBefore: date, date: \.date) ?? -1) + 1
    }

    /// Whether files cover any day after `from` through `through`.
    func covers(after from: CalendarDate, through: CalendarDate) -> Bool {
        days.contains { $0.first <= through && $0.last > from }
    }

    /// Adds the balance the day before each range of covered days and on its
    /// last day, as far as the known ones and the transactions lead to them.
    private mutating func addEnds() {
        for range in days {
            let before = range.first.adding(days: -1)
            var ends: [Known] = []
            func add(_ date: CalendarDate, from anchor: Known) {
                let amount = date < anchor.date ? anchor.amount - total(after: date, through: anchor.date)
                    : anchor.amount + total(after: anchor.date, through: date)
                ends.append(Known(date: date, amount: amount))
            }
            let inside = known.filter { $0.date >= before && $0.date <= range.last }
            if let first = inside.first, let last = inside.last {
                if first.date > before { add(before, from: first) }
                if last.date < range.last { add(range.last, from: last) }
            } else if let earlier = known.last(where: { $0.date < before }) {
                // A file without a balance goes on from the last one.
                add(range.last, from: earlier)
            } else if let later = known.first(where: { $0.date > range.last }) {
                add(before, from: later)
                add(range.last, from: later)
            }
            known += ends.filter { !hidden.contains($0.date) }
            known.sort { $0.date < $1.date }
        }
    }

    private mutating func findBreaks() {
        for (from, through) in zip(known, known.dropFirst()) {
            let difference = through.amount - from.amount - total(after: from.date, through: through.date)
            if difference != 0 { breaks.append(Break(from: from, through: through, difference: difference)) }
        }
    }

    // MARK: Values

    /// The account's values: those you typed, its first and its last, the two
    /// around a break, and one at the end of each month its files cover.
    func values(answers: [GapKey: GapAnswer], paidIn: [PaidIn]) -> [Valuation] {
        guard !known.isEmpty else { return [] }
        let broken = Set(breaks.flatMap { [$0.from.date, $0.through.date] })
        let breakBefore = Dictionary(breaks.map { ($0.through.date, $0) }) { first, _ in first }
        var values: [Valuation] = []
        var previous: Known?
        for (place, point) in known.enumerated() {
            if let before = place > 0 ? known[place - 1] : nil, breakBefore[point.date] == nil {
                for end in monthEnds(after: before.date, before: point.date) {
                    let worked = Known(date: end, amount: before.amount + total(after: before.date, through: end))
                    append(worked, after: previous, to: &values, break: nil, answers: answers, paidIn: paidIn)
                    previous = worked
                }
            }
            guard point.typed != nil || place == 0 || place == known.count - 1 || point.date.isEndOfMonth
                    || broken.contains(point.date) else { continue }
            append(point, after: previous, to: &values, break: breakBefore[point.date], answers: answers, paidIn: paidIn)
            previous = point
        }
        return values
    }

    /// The ends of the months that files cover between two known balances.
    private func monthEnds(after from: CalendarDate, before through: CalendarDate) -> [CalendarDate] {
        var ends: [CalendarDate] = []
        var end = from.adding(days: 1).endOfMonth
        while end < through {
            if !hidden.contains(end), days.contains(where: { $0.contains(end) }) { ends.append(end) }
            end = end.adding(days: 1).endOfMonth
        }
        return ends
    }

    private func append(_ point: Known, after previous: Known?, to values: inout [Valuation], break gap: Break?,
                        answers: [GapKey: GapAnswer], paidIn: [PaidIn]) {
        var value = point.typed?.value
            ?? Valuation(account: account.id, date: point.date, balance: point.amount, note: point.given?.note,
                         source: .import, betweenCheckIns: !point.date.isEndOfMonth)
        let isSet = point.typed?.isCorrection == true
        if isSet { value.balance = point.amount }
        defer { values.append(value) }
        guard let previous, account.kind.recordsMoneyInOut else {
            if account.asksForSaved(of: value), value.saved == nil, point.typed != nil, let previous {
                let paid = paidIn.filter { $0.date > previous.date && $0.date <= point.date }
                if !paid.isEmpty { value.saved = paid.reduce(Decimal(0)) { $0 + $1.amount } }
            }
            return
        }
        let inside = lines(after: previous.date, through: point.date)
        var amounts = inside.reduce(LineAmounts()) { $0 + $1.amounts(recordsInterest: account.kind.recordsInterest) }
        let difference = point.amount - previous.amount - total(after: previous.date, through: point.date)
        if difference == 0, isSet || !inside.isEmpty || covers(after: previous.date, through: point.date) {
            write(amounts, to: &value)
        } else if let typed = point.typed, typed.value.hasMoneyInOut {
            takeWhatIsCounted(from: typed, to: &value, after: previous.date, counted: values)
        } else if let gap, let answer = answers[GapKey(account: account.id, from: gap.from.date, through: gap.through.date)],
                  answer.difference == gap.difference {
            switch answer.kind {
            case .spent: amounts.moneyOut -= difference
            case .cameIn: amounts.moneyIn += difference
            case .moved: break
            default: return
            }
            write(amounts, to: &value)
        } else if inside.isEmpty, account.kind.recordsInterest {
            // Savings typed by hand: what wasn't paid in is interest.
            let paid = paidIn.filter { $0.date > previous.date && $0.date <= point.date }
            guard !paid.isEmpty else { return }
            value.moneyIn = 0
            value.moneyOut = 0
            value.interest = difference - paid.reduce(Decimal(0)) { $0 + $1.amount }
        }
    }

    private func write(_ amounts: LineAmounts, to value: inout Valuation) {
        value.moneyIn = max(amounts.moneyIn, 0)
        value.moneyOut = max(amounts.moneyOut, 0)
        value.oneOff = amounts.oneOff != 0 ? amounts.oneOff : nil
        // A tax pot's tax is what moved into it.
        value.tax = amounts.tax != 0 && account.kind != .taxPot ? amounts.tax : nil
        if account.kind.recordsInterest { value.interest = amounts.interest != 0 ? amounts.interest : nil }
    }

    /// Money in and out typed for a longer time than since the value before,
    /// because a file came in between: what the values between don't count.
    private func takeWhatIsCounted(from typed: TypedValue, to value: inout Valuation, after previous: CalendarDate,
                                   counted values: [Valuation]) {
        guard let from = typed.from, from < previous else { return }
        func rest(_ field: KeyPath<Valuation, Decimal?>) -> Decimal? {
            typed.value[keyPath: field].map { total in
                values.filter { $0.date > from }.reduce(total) { $0 - ($1[keyPath: field] ?? 0) }
            }
        }
        value.moneyIn = rest(\.moneyIn).map { max($0, 0) }
        value.moneyOut = rest(\.moneyOut).map { max($0, 0) }
        value.oneOff = rest(\.oneOff).flatMap { $0 > 0 ? $0 : nil }
        value.tax = rest(\.tax).flatMap { $0 != 0 ? $0 : nil }
        value.interest = rest(\.interest).flatMap { $0 != 0 ? $0 : nil }
    }
}
