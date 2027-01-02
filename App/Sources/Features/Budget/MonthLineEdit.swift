import Importer
import Model
import Tracker

/// What a line is, in words.
enum LineText {
    /// A line's class as its chip says it: "Spending", "Moved to Directa",
    /// "Not counted". `other` is the other account's name.
    static func kind(_ statementClass: StatementClass, other: String?) -> String {
        switch statementClass {
        case .income: "Income"
        case .spending: "Spending"
        case .oneOff: "One-off"
        case .tax: "Tax"
        case .transfer: other.map { "Moved to \($0)" } ?? "Moved"
        case .interest: "Interest"
        case .ignore: "Not counted"
        default: statementClass.rawValue
        }
    }

    /// The classes a line can be given, in the order the line's editor
    /// shows them; interest only for an account that records it.
    static func classes(recordsInterest: Bool) -> [StatementClass] {
        var classes: [StatementClass] = [.income, .spending, .tax, .transfer, .oneOff]
        if recordsInterest { classes.append(.interest) }
        classes.append(.ignore)
        return classes
    }
}

/// Changing a month's lines (``MonthLineEdit``): what the line's editor
/// saves.
struct MonthLineEdit: Hashable, Sendable {
    var statementClass: StatementClass
    /// For money moved: the other account.
    var other: AccountID?
    /// For spending: its category, if any. Choosing another puts all of a
    /// split line there.
    var category: CategoryID? {
        didSet { if category != oldValue { parts = [] } }
    }
    /// For spending split over categories: how much goes to each.
    var parts: [LinePart]
    var note: String
    /// Give the same to the month's other lines with ``phrase``.
    var appliesToSimilar = false
    /// Remember it for the next statement, in the account's profile.
    var remembers = false
    /// The words that find the similar lines.
    var phrase: String

    init(_ line: BankLine) {
        statementClass = line.statementClass
        other = line.otherAccount
        category = line.category
        parts = line.countedParts
        note = line.note ?? ""
        // No other line is like a correction.
        phrase = line.isCorrection ? "" : line.suggestedPhrase
    }

    /// Whether it's saved split over ``parts``. Something that isn't
    /// spending has none, though they're kept until then.
    var isSplit: Bool { statementClass == .spending && !parts.isEmpty }

    /// The groups of categories the editor offers, as `settings` lists them,
    /// without the hidden ones but with `kept`, the line's own, wherever it's
    /// from.
    static func categories(_ settings: LibrarySettings, keeping kept: CategoryID?) -> [SpendingCategory] {
        var categories = settings.visibleGroups
        if let kept, !categories.contains(where: { $0.id == kept }) {
            categories.append(settings.category(kept))
        }
        return categories
    }

    /// Whether the editor offers *The same for the other lines* and
    /// *Remember it*: not for a split line, which says nothing about others.
    var offersSimilar: Bool { !isSplit }

    /// The lines it changes in `library`: `line`, and with
    /// ``appliesToSimilar`` the month's other lines with ``phrase`` that
    /// aren't confirmed, each confirmed with the class chosen, and for
    /// spending the category chosen.
    func changedLines(_ line: BankLine, in month: AccountMonth, library: Library) -> [BankLine] {
        changedLines(line, after: month.from, through: month.through, library: library)
    }

    /// The same, with the similar lines after `from` through `through`.
    func changedLines(_ line: BankLine, after from: CalendarDate?, through: CalendarDate, library: Library)
        -> [BankLine] {
        var lines = [line]
        // How one was split says nothing about the others.
        if appliesToSimilar, offersSimilar {
            lines += library.lines(of: line.account, matching: phrase, after: from, through: through)
                .filter { $0.key != line.key && !$0.isConfirmed }
        }
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return lines.map { similar in
            var changed = similar
            changed.statementClass = statementClass
            changed.otherAccount = otherAccount(of: similar, in: library)
            // A payment to a mortgage can name a category too, which stays with it.
            changed.category = statementClass == .spending ? category
                : similar.statementClass == statementClass ? similar.category : nil
            if statementClass != similar.statementClass || changed.category != similar.category { changed.parts = nil }
            if similar.key == line.key, statementClass == .spending {
                if isSplit { changed.split(into: parts) } else { changed.parts = nil }
            }
            changed.confirmed = true
            if similar.key == line.key { changed.note = trimmed.isEmpty ? nil : trimmed }
            return changed
        }
    }

    /// The other account `line` keeps: the one chosen for money moved, and
    /// for spending the debt the line pays, such as a card, which a budget
    /// month needs to count the payment or the purchases, not both.
    private func otherAccount(of line: BankLine, in library: Library) -> AccountID? {
        if statementClass == .transfer { return other }
        guard statementClass == .spending, line.statementClass == .spending, let paid = line.otherAccount,
              library.accounts[paid]?.kind.isLiability == true else { return nil }
        return paid
    }

    /// Saves it to `library`: the lines it changes, and with ``remembers``
    /// a rule in the account's profile.
    func apply(to line: BankLine, in month: AccountMonth, library: inout Library) {
        apply(to: line, after: month.from, through: month.through, library: &library)
    }

    /// The same, with the similar lines after `from` through `through`.
    func apply(to line: BankLine, after from: CalendarDate?, through: CalendarDate, library: inout Library) {
        let lines = changedLines(line, after: from, through: through, library: library)
        library.save(lines)
        if remembers, offersSimilar, !phrase.trimmingCharacters(in: .whitespaces).isEmpty {
            library.rememberStatementRule(statementClass, other: other, category: category, for: phrase,
                                          account: line.account)
        }
    }
}
