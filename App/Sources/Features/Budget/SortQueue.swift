import Foundation
import Importer
import Model
import Tracker

/// The spending of some months that has no category, one at a time, as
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

    /// What several months have to sort, the latest first.
    static func unsorted(_ months: [BudgetMonth]) -> [BudgetLine] {
        months.sorted { $0.month > $1.month }.flatMap { unsorted($0) }
    }

    /// The latest of `months` with something to sort, and how much; `nil`
    /// without one.
    static func waiting(in months: Set<YearMonth>, month: (YearMonth) -> BudgetMonth)
        -> (month: YearMonth, count: Int)? {
        for id in months.sorted(by: >) {
            let count = unsorted(month(id)).count
            if count > 0 { return (id, count) }
        }
        return nil
    }

    /// The one to sort now; `nil` once only those put off are left.
    func current(in months: [BudgetMonth]) -> BudgetLine? {
        Self.unsorted(months).first { !later.contains($0.id) }
    }

    /// How many were put off and still aren't sorted.
    func putOff(in months: [BudgetMonth]) -> Int {
        Self.unsorted(months).filter { later.contains($0.id) }.count
    }

    mutating func putOff(_ key: BankLineKey) {
        if !later.contains(key) { later.append(key) }
    }

    /// Goes through those put off again.
    mutating func startAgain() { later = [] }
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

    /// Sorts `line` into `category`; with `similar`, the others with the same
    /// words after `from` through `through` that nobody checked too, and with
    /// `remembers` the next ones.
    init(_ line: BankLine, into category: CategoryID, similar: Bool, remembers: Bool, after from: CalendarDate,
         through: CalendarDate, library: inout Library) {
        var edit = MonthLineEdit(line)
        edit.statementClass = .spending
        edit.category = category
        edit.appliesToSimilar = similar
        edit.remembers = remembers
        let changed = edit.changedLines(line, after: from, through: through, library: library)
        self.category = category
        before = changed.compactMap { library.line($0.key) }
        profile = remembers ? library.statementProfile(for: line.account) : nil
        edit.apply(to: line, after: from, through: through, library: &library)
        after = changed.compactMap { library.line($0.key) }
        profileAfter = profile.flatMap { library.importProfiles[$0.id] }
    }

    /// Whether the others like `line` go along at first: unless one of the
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

    /// "1 of 16": where the one shown is, with `left` not sorted or skipped.
    static func position(left: Int, of total: Int) -> String { "\(max(1, total - left + 1)) of \(total)" }

    /// Once there's nothing to show: whether all of them are sorted.
    static func done(putOff: Int) -> String {
        putOff == 0 ? "All sorted" : "\(putOff) skipped"
    }
}
