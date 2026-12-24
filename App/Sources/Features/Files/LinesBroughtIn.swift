import Foundation
import Importer
import Model
import Tracker

/// What bank files bring in, line by line, as their month's budget counts
/// it: the mosaic and the rows of ``FilesScreen``.
struct LinesBroughtIn: Hashable, Sendable {
    /// In the order the page lists them.
    enum Kind: CaseIterable, Hashable, Sendable {
        /// Spending without a category, which waits to be sorted.
        case toSort
        case sorted
        case cameIn
        case moved
        /// Tax, a one-off, or what the budget leaves out.
        case other
        /// The library had it already.
        case here
    }

    struct Line: Hashable, Sendable, Identifiable {
        /// The line as the library has it once it's in.
        let line: BankLine
        let kind: Kind

        var id: BankLineKey { line.key }
    }

    /// By day, the oldest first.
    let lines: [Line]

    /// `lines` of the files, which turn the library `before` into `after`.
    init(_ lines: [BankLine], before: Library, after: Library) {
        let new = lines.filter { before.line($0.key) == nil }
        let months = Set(new.map(\.date.yearMonth)).sorted()
        let counted = Valuator(library: after).budgetMonths(months, in: after).flatMap(\.lines)
        let kinds = Dictionary(counted.map { ($0.id, $0.kind) }) { first, _ in first }
        var known: Set<BankLineKey> = []
        self.lines = lines.filter { known.insert($0.key).inserted }.map { line in
            guard before.line(line.key) == nil else { return Line(line: line, kind: .here) }
            return Line(line: after.line(line.key) ?? line, kind: Self.kind(line, counted: kinds[line.key]))
        }
        .sorted { ($0.line.date, $0.line.id) < ($1.line.date, $1.line.id) }
    }

    private static func kind(_ line: BankLine, counted: BudgetLine.Kind?) -> Kind {
        switch counted {
        case .spent(nil)?: line.statementClass == .spending ? .toSort : .other
        case .spent?: .sorted
        case .cameIn?: .cameIn
        case .moved?: .moved
        // An account off budget is in no month.
        case nil where line.statementClass == .transfer: .moved
        default: .other
        }
    }

    func lines(_ kind: Kind) -> [Line] { lines.filter { $0.kind == kind } }

    /// How many the library doesn't have yet.
    var newCount: Int { lines.count { $0.kind != .here } }

    /// The latest month with something to sort, which sorting opens on.
    var monthToSort: YearMonth? { lines(.toSort).map(\.line.date.yearMonth).max() }
}

/// The words of ``FilesScreen``.
struct FilesWords {
    let accounts: [AccountID: Account]
    var locale: Locale = .current

    // MARK: The title

    /// "33 lines, and 5 need you".
    static func title(_ brought: LinesBroughtIn) -> String {
        guard !brought.lines.isEmpty else { return "No lines yet" }
        let count = Wording.count(brought.lines.count, "line")
        guard brought.newCount > 0 else {
            return brought.lines.count == 1 ? "1 line, already here" : "\(count), all already here"
        }
        let waiting = brought.lines(.toSort).count
        if waiting == 0 { return "\(count), and nothing to sort" }
        return "\(count), and \(waiting) \(waiting == 1 ? "needs" : "need") you"
    }

    /// Once they're in: "29 lines are in", or that a file's balance is,
    /// when it had nothing else that's new.
    static func doneTitle(_ brought: LinesBroughtIn) -> String {
        guard brought.newCount > 0 else { return "The balance is in" }
        return brought.newCount == 1 ? "1 line is in" : "\(brought.newCount) lines are in"
    }

    /// The main button before they're in.
    static func bringIn(_ brought: LinesBroughtIn?) -> String {
        guard let count = brought?.newCount, count > 0 else { return "Bring It In" }
        return "Bring In \(Wording.count(count, "Line"))"
    }

    /// The main button after: "Sort the 5", or "Sort November’s 3" when an
    /// earlier month has some too. `nil` with nothing to sort.
    func sort(_ brought: LinesBroughtIn) -> String? {
        guard let month = brought.monthToSort else { return nil }
        let waiting = brought.lines(.toSort)
        let ofMonth = waiting.count { $0.line.date.yearMonth == month }
        if ofMonth == waiting.count { return ofMonth == 1 ? "Sort It" : "Sort the \(ofMonth)" }
        return "Sort \(AmountFormat.monthName(month.firstDay, locale: locale))’s \(ofMonth)"
    }

    // MARK: The rows

    /// "new shops" beside its count.
    static func title(_ kind: LinesBroughtIn.Kind) -> String {
        switch kind {
        case .toSort: "to sort"
        case .sorted: "sorted already"
        case .cameIn: "came in"
        case .moved: "moved between your accounts"
        case .other: "something else"
        case .here: "already here"
        }
    }

    /// What's behind the count: who they're from, or what becomes of them.
    func detail(_ kind: LinesBroughtIn.Kind, _ lines: [LinesBroughtIn.Line]) -> String {
        switch kind {
        case .toSort, .cameIn:
            Self.names(lines.reversed().map(\.line.suggestedPhrase)) ?? "Without a text"
        case .sorted: "Like the ones before, or by the shop’s name"
        case .moved: moved(lines)
        case .other: "Tax, one-offs and what your budget leaves out"
        case .here: "Left out"
        }
    }

    /// Whether ``detail(_:_:)`` names someone or an account of the person's.
    static func isPersonal(_ kind: LinesBroughtIn.Kind) -> Bool { [.toSort, .cameIn, .moved].contains(kind) }

    /// "Savings and Index funds, not spent": the other accounts, or what
    /// the bank says where one isn't known.
    private func moved(_ lines: [LinesBroughtIn.Line]) -> String {
        let others = lines.map { $0.line.otherAccount.flatMap { accounts[$0]?.name } ?? $0.line.suggestedPhrase }
        return Self.names(others).map { "\($0), not spent" } ?? "Not spent"
    }

    /// "Luca, Drogerie Linden and 3 more", each once; `nil` without any.
    static func names(_ all: [String], limit: Int = 3) -> String? {
        var known: Set<String> = []
        let names = all.filter { !$0.isEmpty && known.insert($0.lowercased()).inserted }
        guard !names.isEmpty else { return nil }
        guard names.count > limit else { return Wording.list(names) }
        return names.prefix(limit).joined(separator: ", ") + " and \(names.count - limit) more"
    }

    // MARK: Columns

    /// What a column of a bank's file holds: "Day", "Shop", "Skip".
    static func column(_ use: ColumnUse) -> String {
        switch use {
        case .date: "Day"
        case .ignore: "Skip"
        case .field(.counterparty): "Shop"
        case .field(.description): "Details"
        case .field(.amount): "Amount"
        case .field(.credit): "Money In"
        case .field(.debit): "Money Out"
        case .field(.balance): "Balance"
        default: use.title(in: .statement)
        }
    }

    /// Who else is read this way: "The app reads every Stadtbank file this way."
    static func remembered(bank: String?) -> String {
        bank.map { "The app reads every \($0) file this way." }
            ?? "The app reads the next file from this bank this way too."
    }
}
