import Foundation
import Importer
import Model
import Tracker

/// The spending of a month that has no category, one at a time, as
/// ``SortScreen`` goes through it.
struct SortQueue: Hashable, Sendable {
    /// What was put off, in the order it was.
    private(set) var later: [BankLineKey] = []

    /// What a month still has to sort, newest first: spending that no
    /// category explains. Money that left as a one-off or paid a debt off is
    /// what it says already.
    static func unsorted(_ month: BudgetMonth) -> [BudgetLine] {
        month.lines(.notSorted).filter { $0.line.statementClass == .spending }
    }

    /// The one to sort now; `nil` once only those put off are left.
    func current(in month: BudgetMonth) -> BudgetLine? {
        Self.unsorted(month).first { !later.contains($0.id) }
    }

    /// How many were put off and still aren't sorted.
    func putOff(in month: BudgetMonth) -> Int {
        Self.unsorted(month).filter { later.contains($0.id) }.count
    }

    mutating func putOff(_ key: BankLineKey) {
        if !later.contains(key) { later.append(key) }
    }

    /// Goes through those put off again.
    mutating func startAgain() { later = [] }

    /// The latest month before `month` with something to sort, among `months`.
    static func earlier(than month: YearMonth, in months: [BudgetMonth]) -> BudgetMonth? {
        months.filter { $0.month < month && !unsorted($0).isEmpty }.max { $0.month < $1.month }
    }
}

/// Sorting one transaction, and taking it back.
struct SortStep: Hashable, Sendable {
    let category: CategoryID
    /// The lines it changes, as they were and as it leaves them.
    let before: [BankLine]
    let after: [BankLine]
    /// The account's import profile as it was, when the step remembers a rule.
    let profile: ImportProfile?
    private let profileAfter: ImportProfile?

    /// Sorts `line` into `category`; with `always`, its month's others with
    /// the same words that nobody checked too, and the next ones.
    init(_ line: BankLine, into category: CategoryID, always: Bool, library: inout Library) {
        var edit = MonthLineEdit(line)
        edit.statementClass = .spending
        edit.category = category
        edit.isForAll = always
        let month = line.date.yearMonth
        let days = (after: month.previous.lastDay, through: month.lastDay)
        let changed = edit.changedLines(line, after: days.after, through: days.through, library: library)
        self.category = category
        before = changed.compactMap { library.line($0.key) }
        profile = always ? library.statementProfile(for: line.account) : nil
        edit.apply(to: line, after: days.after, through: days.through, library: &library)
        after = changed.compactMap { library.line($0.key) }
        profileAfter = profile.flatMap { library.importProfiles[$0.id] }
    }

    /// Whether *Always do this* starts on for `line`: unless one of the
    /// account's lines with the same words is something else, such as money
    /// moved to a person who was also paid.
    static func startsWithAlways(_ line: BankLine, in library: Library) -> Bool {
        library.lines(for: line.account).allSatisfy {
            $0.statementClass == .spending || $0.isRemoved || !$0.has(phrase: line.suggestedPhrase)
        }
    }

    /// Whether nothing else has changed the lines or the profile since.
    func canUndo(in library: Library) -> Bool {
        after.allSatisfy { library.line($0.key) == $0 }
            && (profile == nil || profile.flatMap { library.importProfiles[$0.id] } == profileAfter)
    }

    func undo(in library: inout Library) {
        library.save(before)
        if let profile { library.importProfiles[profile.id] = profile }
    }
}

/// The words of ``SortScreen``.
enum SortWords {
    /// Why a category is suggested.
    static func reason(_ suggestion: CategoryHistory.Suggestion) -> String {
        guard let name = suggestion.name else { return "It’s the usual one for a name like this" }
        guard suggestion.lines > 1 else { return "Where the last one from \(name) went" }
        return suggestion.sorted == suggestion.lines ? "All \(suggestion.lines) from \(name) went here"
            : "\(suggestion.sorted) of \(suggestion.lines) from \(name) went here"
    }

    /// "5 to sort".
    static func title(_ left: Int) -> String { left == 0 ? "Sort" : "\(left) to sort" }

    /// Once there's nothing to show: whether all of them are sorted.
    static func done(putOff: Int) -> String {
        putOff == 0 ? "All sorted" : "\(putOff) left for later"
    }

    /// "October has 4 more".
    static func more(_ month: BudgetMonth, today: CalendarDate, locale: Locale) -> String {
        let first = month.month.firstDay
        let name = month.month.year == today.year ? AmountFormat.monthName(first, locale: locale)
            : first.dateValue.formatted(.dateTime.month(.wide).year().locale(locale))
        return "\(name) has \(SortQueue.unsorted(month).count) more"
    }
}
