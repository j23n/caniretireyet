import Foundation
import Glance
import Model
import Tracker

/// The words of a transaction in a list, and the search for one
/// (``AccountTransactionsScreen``, ``MonthLineRow``).
struct TransactionWords {
    let settings: LibrarySettings
    let accounts: [AccountID: Account]
    var locale: Locale = .current

    /// The bank's text, on one line. Something paid from a wallet has none.
    static func title(of line: BankLine, in accounts: [AccountID: Account]) -> String {
        guard line.text.isEmpty else { return line.text }
        guard accounts[line.account]?.kind == .wallet else { return "No text" }
        return line.amount < 0 ? "Paid in cash" : "Cash"
    }

    /// Under the text: its category, or what else it is. A split one names
    /// each, and says so where only a part of it is listed.
    func detail(_ line: MonthLine) -> String {
        let what = line.parts.isEmpty ? detail(line.kind, of: line.line) : names(line.parts)
        return line.isPart ? what + ", part of it" : what
    }

    /// "Shopping and Toys", the largest part first.
    func names(_ parts: [LinePart]) -> String {
        Wording.list(parts.sorted { abs($1.amount) < abs($0.amount) }.map { settings.category($0.category).name })
    }

    /// What a transaction is once it's sorted: its category, or what else it
    /// is, with its emoji and the group whose color it has.
    func what(_ line: BankLine) -> (emoji: String, words: String, group: SpendingCategory?) {
        let parts = line.countedParts
        if parts.count > 1 { return ("✂️", names(parts), nil) }
        let kind: MonthLine.Kind = switch line.statementClass {
        case .spending: .spent(line.category)
        case .income, .interest: .cameIn
        case .tax: .tax
        case .transfer: .moved(line.otherAccount)
        case .oneOff: .oneOff
        default: .notCounted
        }
        return (emoji(kind), detail(kind, of: line), group(kind))
    }

    func detail(_ kind: MonthLine.Kind, of line: BankLine) -> String {
        switch kind {
        case .spent(let category?): settings.category(category).name
        case .spent(nil): SpendingWords.noCategory
        case .cameIn: line.statementClass == .interest ? "Interest" : "Income"
        case .tax: "Tax"
        case .moved(let other): moved(to: other, isIn: line.amount > 0)
        case .oneOff: "One-off"
        case .notCounted: "Not counted"
        case .removed: "Removed"
        }
    }

    private func moved(to other: AccountID?, isIn: Bool) -> String {
        guard let name = other.flatMap({ accounts[$0]?.name }) else { return "Moved" }
        return "Moved \(isIn ? "from" : "to") \(name)"
    }

    func emoji(_ kind: MonthLine.Kind) -> String {
        switch kind {
        case .spent(let category?): settings.category(category).effectiveEmoji
        case .spent(nil): "❔"
        case .cameIn: "💰"
        case .tax: "🏛️"
        case .moved: "🔁"
        case .oneOff: "🎁"
        case .notCounted: "➖"
        case .removed: "🗑️"
        }
    }

    /// The group whose color a transaction has; `nil` for one that isn't
    /// spending, or isn't sorted.
    func group(_ kind: MonthLine.Kind) -> SpendingCategory? {
        guard case .spent(let category?) = kind else { return nil }
        return settings.category(settings.group(of: category))
    }

    /// Those of `lines` with `search` in the bank's text, the note, the
    /// category or its group, whatever the case and accents.
    func found(_ search: String, in lines: [MonthLine]) -> [MonthLine] {
        let search = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !search.isEmpty else { return lines }
        return lines.filter { line in
            let groups = line.parts.map { settings.category(settings.group(of: $0.category)).name }
            let words = [line.line.text, line.line.note ?? "", detail(line), group(line.kind)?.name ?? ""] + groups
            return words.contains {
                $0.range(of: search, options: [.caseInsensitive, .diacriticInsensitive], locale: locale) != nil
            }
        }
    }

    /// Under the first `shown` of `lines`, newest first: "and 43 more, back to
    /// November 2025". `nil` without more.
    func more(_ lines: [MonthLine], after shown: Int) -> String? {
        guard lines.count > shown, let oldest = lines.last?.line.date else { return nil }
        return "and \(lines.count - shown) more, back to \(GlanceText.monthAndYear(oldest, locale: locale))"
    }
}
