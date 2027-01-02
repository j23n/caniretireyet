import Foundation
import Importer
import Model
import Tracker

/// The spending of some months that has no category.
enum SortQueue {
    /// What a month still has to sort, newest first: spending that no
    /// category explains. Money that left as a one-off or paid a debt off is
    /// what it says already.
    static func unsorted(_ month: SpendingMonth) -> [MonthLine] {
        month.lines(.notSorted).filter { $0.line.statementClass == .spending }
    }

    /// What several months have to sort, the latest first.
    static func unsorted(_ months: [SpendingMonth]) -> [MonthLine] {
        months.sorted { $0.month > $1.month }.flatMap { unsorted($0) }
    }

    /// The latest of `months` with something to sort, and how much; `nil`
    /// without one.
    static func waiting(in months: Set<YearMonth>, month: (YearMonth) -> SpendingMonth)
        -> (month: YearMonth, count: Int)? {
        for id in months.sorted(by: >) {
            let count = unsorted(month(id)).count
            if count > 0 { return (id, count) }
        }
        return nil
    }
}

/// The transactions ``SortScreen`` lists: those there were to sort when it
/// opened, which stay in the list once they're sorted.
struct SortList: Hashable, Sendable {
    /// One transaction of the list.
    struct Row: Hashable, Identifiable, Sendable {
        let line: BankLine
        /// The category to say yes to, while it isn't sorted.
        let suggestion: CategoryHistory.Suggestion?
        let isSorted: Bool

        var id: BankLineKey { line.key }
    }

    private var keys: Set<BankLineKey> = []

    /// Lists those of `unsorted` it doesn't have yet.
    mutating func add(_ unsorted: [MonthLine]) {
        keys.formUnion(unsorted.map(\.id))
    }

    /// The list, the newest first. What `unsorted` doesn't have anymore is
    /// sorted, and what `library` doesn't have is gone.
    func rows(unsorted: [MonthLine], library: Library, history: CategoryHistory?) -> [Row] {
        let left = Set(unsorted.map(\.id))
        return keys.union(left).compactMap { library.line($0) }
            .filter { !$0.isRemoved }
            .sorted { ($1.date, $0.key) < ($0.date, $1.key) }
            .map { line in
                let isSorted = !left.contains(line.key)
                return Row(line: line, suggestion: isSorted ? nil : history?.suggestion(for: line), isSorted: isSorted)
            }
    }
}

/// One step on ``SortScreen``, and taking it back: sorting a transaction
/// and those like it, saying yes to suggestions, splitting one, or saying
/// that it wasn't spending.
struct SortStep: Hashable, Sendable {
    /// What it did: "Sorted to Eating out".
    let words: String
    /// The lines it changes, as they were and as it leaves them.
    let before: [BankLine]
    let after: [BankLine]
    /// The account's import profile as it was, when the step remembers a rule.
    private let profile: ImportProfile?
    private let profileAfter: ImportProfile?

    /// Saves `edit` of `line`, and of those like it after `from` through
    /// `through` if it says so.
    init(_ line: BankLine, _ edit: MonthLineEdit, after from: CalendarDate, through: CalendarDate,
         library: inout Library) {
        let changed = edit.changedLines(line, after: from, through: through, library: library)
        words = SortWords.did(edit, count: changed.count, library: library)
        before = changed.compactMap { library.line($0.key) }
        profile = edit.remembers ? library.statementProfile(for: line.account) : nil
        edit.apply(to: line, after: from, through: through, library: &library)
        after = changed.compactMap { library.line($0.key) }
        profileAfter = profile.flatMap { library.importProfiles[$0.id] }
    }

    /// Says yes to the suggestions of `rows`, and remembers nothing.
    init(accepting rows: [SortList.Row], library: inout Library) {
        let accepted = rows.compactMap { row in
            row.suggestion.map { (line: row.line, edit: MonthLineEdit(row.line, sortedInto: $0.category)) }
        }
        let changed = accepted.flatMap {
            $0.edit.changedLines($0.line, after: nil, through: $0.line.date, library: library)
        }
        words = accepted.count == 1 ? SortWords.did(accepted[0].edit, count: 1, library: library)
            : SortWords.accepted(accepted.count)
        before = accepted.map(\.line)
        library.save(changed)
        after = changed.compactMap { library.line($0.key) }
        profile = nil
        profileAfter = nil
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

extension MonthLineEdit {
    /// All of `line` as spending in `category`.
    init(_ line: BankLine, sortedInto category: CategoryID?) {
        self.init(line)
        statementClass = .spending
        self.category = category
        parts = []
    }
}

/// How a transaction's sheet starts (UI.md, "Sorting").
enum SortDefaults {
    /// Whether it's remembered for the next import: unless one of the
    /// account's lines with the same words is something else, such as money
    /// moved to a person who was also paid.
    static func remembers(_ line: BankLine, in library: Library) -> Bool {
        library.lines(for: line.account).allSatisfy {
            $0.statementClass == .spending || $0.isRemoved || !$0.has(phrase: line.suggestedPhrase)
        }
    }

    /// Whether the others from the same sender go along with `category`:
    /// only where every earlier payment to it went.
    static func takesOthers(_ line: BankLine, into category: CategoryID?, suggestion: CategoryHistory.Suggestion?,
                            in library: Library) -> Bool {
        guard let suggestion, suggestion.category == category, suggestion.name == line.suggestedPhrase else {
            return false
        }
        return suggestion.sorted == suggestion.lines && remembers(line, in: library)
    }
}

/// The words of ``SortScreen``.
enum SortWords {
    /// "5 transactions to sort".
    static func title(left: Int) -> String {
        left == 0 ? "All sorted" : "\(Wording.count(left, "transaction")) to sort"
    }

    /// "Accept 4 Suggestions".
    static func accept(_ count: Int) -> String { "Accept \(Wording.count(count, "Suggestion"))" }

    /// Why a category is suggested for `line`. The sender is named only
    /// where it isn't the line's own, such as a card reader's brand.
    static func reason(_ suggestion: CategoryHistory.Suggestion, for line: BankLine) -> String {
        guard let name = suggestion.name else { return "Usual for a name like this" }
        let sender = name == line.suggestedPhrase ? "" : " from \(name)"
        guard suggestion.lines > 1 else { return "The last one\(sender) went here" }
        return suggestion.sorted == suggestion.lines ? "All \(suggestion.lines)\(sender) went here"
            : "\(suggestion.sorted) of \(suggestion.lines)\(sender) went here"
    }

    /// "The same for the 2 others from Luca".
    static func others(_ count: Int, from sender: String) -> String {
        "The same for \(count == 1 ? "the other one" : "the \(count) others") from \(sender)"
    }

    /// What `edit` did to `count` transactions: "3 sorted to Eating out",
    /// "Split 3 ways", "Moved to Savings", "Marked as income".
    static func did(_ edit: MonthLineEdit, count: Int, library: Library) -> String {
        if edit.isSplit { return "Split \(edit.parts.count) ways" }
        guard edit.statementClass == .spending else {
            let kind = LineText.kind(edit.statementClass, other: edit.other.flatMap { library.accounts[$0]?.name })
            return [.transfer, .ignore].contains(edit.statementClass) ? kind : "Marked as \(kind.lowercased())"
        }
        let category = edit.category.map { library.settings.category($0).name } ?? "nothing"
        return count == 1 ? "Sorted to \(category)" : "\(count) sorted to \(category)"
    }

    static func accepted(_ count: Int) -> String { "\(count) sorted" }
}
