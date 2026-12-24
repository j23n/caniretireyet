import DeviceSync
import Foundation
import Glance
import Model
import Tracker

/// The words for what two devices changed at once (UI.md, "Changed on two
/// devices").
struct SyncQuestionText {
    let library: Library
    var locale = Locale.current
    var now = Date()
    var calendar = Calendar.current

    // MARK: Rows

    /// The question's row on Accounts and the Sync page: what it's about.
    func title(_ question: SyncQuestion) -> String {
        switch question {
        case .value(let value):
            switch value.subject {
            case .value(let key, _): accountName(key.account)
            case .plan(let id, _): library.plans[id]?.name ?? id.rawValue
            }
        case .checkIn(let checkIn): "\(AmountFormat.monthName(checkIn.date, locale: locale)) check-in"
        case .payment(let payment): accountName(payment.account)
        }
    }

    /// Why it's asked: "Two balances for 31 October".
    func detail(_ question: SyncQuestion) -> AmountSentence {
        switch question {
        case .value(let value):
            let count = value.versions.count == 2 ? "Two" : "\(value.versions.count)"
            switch value.subject {
            case .value(let key, .balance): return "\(count) balances for \(day(key.date))"
            case .value(let key, let field): return "\(count) amounts for \(field.name) on \(day(key.date))"
            case .plan(_, let field): return "\(count) \(field.measure == .age ? "ages" : "amounts") for \(field.name)"
            }
        case .checkIn(let checkIn):
            return "Done on two devices, \(Wording.count(checkIn.values.count, "balance")) \(checkIn.values.count == 1 ? "differs" : "differ")"
        case .payment(let payment):
            let off = amount(abs(payment.stretch.difference ?? 0), of: payment.account)
            return devices(of: payment).count > 1 ? "Two imports, off by \(amount: off)" : "A payment may be in twice, off by \(amount: off)"
        }
    }

    func systemImage(_ question: SyncQuestion) -> String { "arrow.triangle.branch" }

    func action(_ question: SyncQuestion) -> String {
        switch question {
        case .value: "Choose"
        case .checkIn: "Compare"
        case .payment: "Check"
        }
    }

    // MARK: Values

    /// A value as its option shows it: "17.875,12 €", "3.000 € a month", "63".
    func value(_ json: JSONValue, of question: ValueConflict) -> AmountSentence {
        switch question.measure {
        case .age:
            switch json.stringValue {
            case "earliest"?: return "As early as possible"
            case "retirement"?: return "When you stop working"
            default: return "\(json.decimal.map { AmountFormat.number($0, locale: locale) } ?? "?")"
            }
        case .yearly:
            guard let yearly = json.decimal else { return "?" }
            let monthly = AmountFormat.amount(yearly / 12, currency: library.settings.baseCurrency, precision: .whole, locale: locale)
            return "\(amount: monthly) a month"
        case .amount:
            guard let decimal = json.decimal else { return "?" }
            return .amount(AmountFormat.amount(decimal, currency: currency(of: question), precision: .cents, locale: locale))
        }
    }

    func currency(of question: ValueConflict) -> CurrencyCode {
        if case .value(let key, _) = question.subject, let account = library.accounts[key.account] { return account.currency }
        return library.settings.baseCurrency
    }

    /// The question over a value's options.
    func question(_ question: ValueConflict) -> String {
        switch question.subject {
        case .value(_, .balance): "Which balance is right?"
        case .value(_, let field): "What's right for \(field.name)?"
        case .plan(_, let field): field.question
        }
    }

    /// What it's about and why there are several, with the balance before to
    /// compare with.
    func explanation(_ question: ValueConflict) -> AmountSentence {
        switch question.subject {
        case .value(let key, let field):
            let typed = AmountSentence("This is for \(accountName(key.account)) on \(day(key.date)). "
                + "You typed it on two devices before they could sync.")
            guard field.isBalance, let before = previous(key) else { return typed }
            return typed + " \(before)."
        case .plan: return "You changed this on two devices before they could sync. Your date depends on it."
        }
    }

    /// "On 30 September it was 18.450,12 €": the account's balance before.
    func previous(_ key: ValuationKey) -> AmountSentence? {
        guard let before = library.valuations(for: key.account).last(where: { $0.date < key.date }),
              let balance = before.balance ?? before.cash else { return nil }
        return "On \(day(before.date)) it was \(amount: amount(balance, of: key.account))"
    }

    /// Who wrote a value and when: "MacBook · Saturday, 21:14".
    func written(_ version: SyncConflict.Version) -> String {
        [version.device, version.writtenAt.map(when)].compactMap { $0 }.joined(separator: " · ")
    }

    /// The row's other value on the account's page: "also 18.775,12 € on your MacBook".
    func others(_ question: ValueConflict) -> AmountSentence {
        guard question.versions.count > 1 else { return "" }
        let version = question.versions[1], other = value(version.value, of: question)
        let sentence: AmountSentence = "also \(other)"
        return version.device.map { sentence + AmountSentence(" on your \($0)") } ?? sentence
    }

    /// The last Monday at work that a plan comes to.
    func lastMonday(_ answer: RetirementAnswer) -> String {
        if answer.canRetireNow { return "You could stop working today" }
        guard let last = LastMonday(answer) else { return "No age works out" }
        return "Last Monday at work: \(AmountFormat.longDate(last.date, locale: locale))"
    }

    // MARK: Payments

    /// The names of the devices whose imports have the two lines.
    func devices(of payment: RepeatedPayment) -> Set<String> {
        Set([payment.kept, payment.repeated].compactMap { $0.importMark?.device })
    }

    func explanation(_ payment: RepeatedPayment) -> String {
        let differently = "The bank may have written this payment differently in each file, so it's in twice."
        let month = payment.stretch.through.map { AmountFormat.monthName($0, locale: locale) } ?? "this month"
        return devices(of: payment).count > 1 ? "You imported \(month) on two devices. \(differently)" : differently
    }

    /// Which import a line came from: "MacBook, imported Saturday".
    func imported(_ line: BankLine) -> String? {
        guard let mark = line.importMark, let day = mark.day else { return nil }
        let when = "imported \(relativeDay(day.dateValue) ?? "on \(self.day(day))")"
        return mark.device.map { "\($0), \(when)" } ?? when.prefix(1).uppercased() + when.dropFirst()
    }

    /// "Counted once, October adds up to the bank's 4.280,10 €."
    func countedOnce(_ payment: RepeatedPayment) -> AmountSentence {
        guard let through = payment.stretch.through, let closing = payment.stretch.closing else { return "Counted once, it adds up." }
        return "Counted once, \(AmountFormat.monthName(through, locale: locale)) adds up to the bank's \(amount: amount(closing, of: payment.account))."
    }

    /// What answering changes.
    func consequence(_ payment: RepeatedPayment) -> String {
        let others = payment.stretch.countedLines.count - 2
        let together = devices(of: payment).count > 1 && others > 0
            ? "The other \(Wording.count(others, "line")) \(others == 1 ? "is" : "are") already together. " : ""
        return together + "Your net worth is right either way. What you spent isn't, until you answer."
    }

    // MARK: A check-in done twice

    /// "3 balances you typed differ. What you imported is together already."
    func explanation(_ checkIn: CheckInConflict) -> String {
        "\(Wording.count(checkIn.values.count, "balance")) you typed \(checkIn.values.count == 1 ? "differs" : "differ"). "
            + "What you imported is together already."
    }

    /// The account of a check-in's value, and the field when it isn't its balance.
    func name(_ value: ValueConflict) -> String {
        guard case .value(let key, let field) = value.subject else { return "" }
        return field.isBalance ? accountName(key.account) : "\(accountName(key.account)), \(field.name)"
    }

    // MARK: After choosing

    /// When an answer came too late.
    static let answeredAlready = "This was answered or changed meanwhile, so nothing changed just now."

    /// What the banner says after an answer or an undo.
    func outcome(_ choice: SyncChoice) -> String {
        if choice.isOvertaken { return Self.answeredAlready }
        return choice.countsBoth ? "Two payments, both count." : chosen(choice.question)
    }

    func chosen(_ question: SyncQuestion) -> String {
        guard case .payment(let payment) = question else { return "Chosen. Your other devices follow." }
        let month = payment.stretch.through.map { AmountFormat.monthName($0, locale: locale) } ?? "The month"
        return "Counted once. \(month) adds up."
    }

    // MARK: Settled

    func title(_ change: SettledChange) -> String {
        switch change.kind {
        case .imported(let month): "\(accountName(month.account)), \(AmountFormat.monthName(month.through, locale: locale))"
        case .changed(_, let subject): change.field == "note" ? "Note on \(name(subject))" : name(subject)
        case .kept(_, let subject): name(subject)
        }
    }

    func detail(_ change: SettledChange) -> AmountSentence {
        switch change.kind {
        case .imported(let month):
            let closing = library.valuations(for: month.account).first { $0.date == month.through }.flatMap { $0.balance ?? $0.cash }
            let start: AmountSentence = "Imported on \(month.devices.count == 2 ? "both" : "\(month.devices.count)") devices. The lines are together"
            return closing.map { start + ", and add up to \(amount: amount($0, of: month.account))." } ?? start + "."
        case .kept(let conflict, let subject):
            let device = conflict.versions.first?.device.map { "your \($0)" } ?? "one device"
            let other = conflict.versions.dropFirst().first?.device.map { "your \($0)" } ?? "another"
            // An account's values, trades and lines are deleted one by one, and
            // only the changed ones stay.
            let isAccount = if case .account = subject { conflict.location.isEmpty } else { false }
            return AmountSentence("Deleted on \(device), but changed on \(other). It stays\(isAccount ? ", without what was deleted with it" : "").")
        case .changed(let conflict, let subject):
            guard let field = change.field, let other = conflict.versions.dropFirst().first else { return "" }
            let place = other.device.map { " on your \($0)" } ?? " on another device"
            if field == "note" { return "Written on two devices. The later one stays." }
            if field == "name", let name = other.value.stringValue {
                return AmountSentence("You also named it “\(name)”\(place). The later name stays.")
            }
            if case .line = subject, let sorted = sorted(other.value, field) {
                return AmountSentence("Sorted as “\(sorted)”\(place). What you confirmed counts, or else the later one.")
            }
            return AmountSentence("Its \(field) is different\(place). The later one counts.")
        }
    }

    /// A line's kind, category or other account in words.
    private func sorted(_ value: JSONValue, _ field: String) -> String? {
        guard let text = value.stringValue else { return nil }
        switch field {
        case "kind": return MonthText.kind(StatementClass(rawValue: text), other: nil)
        case "category": return library.settings.allCategories.first { $0.id.rawValue == text }?.name ?? text
        case "other account": return accountName(AccountID(text))
        default: return nil
        }
    }

    private func name(_ subject: SettledChange.Subject) -> String {
        switch subject {
        case .account(let id): accountName(id)
        case .category(let id): "Category “\(library.settings.allCategories.first { $0.id == id }?.name ?? id.rawValue)”"
        case .instrument(let id): library.instruments[id]?.name ?? id.rawValue
        case .line(let key):
            [library.line(key).map(\.text).flatMap { $0.isEmpty ? nil : $0 } ?? "Line", day(key.date)].joined(separator: ", ")
        case .plan(let id): library.plans[id]?.name ?? id.rawValue
        case .settings: "Settings"
        case .trade(let key): "Trade in \(accountName(key.account)), \(day(key.date))"
        case .value(let key): "\(accountName(key.account)), \(day(key.date))"
        }
    }

    // MARK: Dates and amounts

    /// "Saturday, 21:14", "today, 09:02", "12 October, 09:02".
    func when(_ date: Date) -> String {
        let time = date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).hour().minute())
        let style = Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone)
        return "\(relativeDay(date) ?? date.formatted(style.day().month(.wide))), \(time)"
    }

    /// "today", "yesterday" or the weekday, for a day in the last week.
    private func relativeDay(_ date: Date) -> String? {
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: now)).day ?? .max
        switch days {
        case 0: return "today"
        case 1: return "yesterday"
        case 2...6: return date.formatted(Date.FormatStyle(locale: locale, calendar: calendar, timeZone: calendar.timeZone).weekday(.wide))
        default: return nil
        }
    }

    /// "31 October", with the year when it isn't this one.
    func day(_ date: CalendarDate) -> String {
        date.year == CalendarDate(now, in: calendar.timeZone).year
            ? date.dateValue.formatted(.dateTime.day().month(.wide).locale(locale)) : AmountFormat.longDate(date, locale: locale)
    }

    func amount(_ amount: Decimal, of account: AccountID) -> String {
        AmountFormat.amount(amount, currency: library.accounts[account]?.currency ?? library.settings.baseCurrency,
                            precision: .cents, locale: locale)
    }

    private func accountName(_ id: AccountID) -> String { library.accounts[id]?.name ?? id.rawValue }
}
