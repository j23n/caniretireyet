import ArgumentParser
import Foundation
import Model
import Storage
import Tracker

/// `retire budget`: one calendar month of the accounts on budget (Tracker's
/// `Valuator.budgetMonth(_:in:)`): what came in, what went out by group of
/// categories, and what was kept.
struct BudgetCommand: RetireSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "budget",
        abstract: "Show a month's money: what came in, what went out and what was kept.",
        discussion: """
            Counts one calendar month of the accounts on budget, current accounts unless an account's \
            includeIn.budget says otherwise, from their statement lines' own dates, in the library's \
            base currency. Payments to a loan, a mortgage or a card are spent. Kept is what came in \
            less what went out, wherever it is now. Not sorted is what no category explains: lines \
            without one, totals typed without lines, and what a balance changed by without a line.
            """)

    @OptionGroup var options: LibraryOptions

    @Option(help: ArgumentHelp("The month, YYYY-MM. Default: the current month.", valueName: "month"))
    var month: String?

    @Flag(help: "Print JSON.")
    var json = false

    func validate() throws {
        if let month, YearMonth(month) == nil { throw ValidationError("--month must be a month like 2026-11.") }
    }

    func run(in context: CLIContext) async throws {
        let library = try options.load(in: context).library
        let month = month.flatMap { YearMonth($0) } ?? context.today.yearMonth
        let names = Dictionary(library.settings.allCategories.map { ($0.id, $0.name) },
                               uniquingKeysWith: { first, _ in first })
        try context.console.print(Report(month: Valuator(library: library).budgetMonth(month, in: library),
                                         budget: library.closedBudget(for: month), categoryNames: names), json: json)
    }

    struct Report: CommandReport {
        let month: BudgetMonth
        /// The budget the month was closed with, if it was.
        let budget: MonthBudget?
        /// The categories' names, by ID.
        let categoryNames: [CategoryID: String]

        private func name(_ id: CategoryID) -> String {
            categoryNames[id] ?? SpendingCategory.unlisted(id).name
        }

        /// The groups with spending or a budget, the most spent first.
        private var groups: [CategorySpending.Entry] {
            let spent = month.spending.entries
            let unspent = (budget?.amounts.keys.sorted() ?? []).filter { id in !spent.contains { $0.category == id } }
            return spent + unspent.map { CategorySpending.Entry(category: $0, amount: 0, lines: 0) }
        }

        func lines() -> [String] {
            var lines = ["\(month.month), in \(month.currency.rawValue)"]
            let accounts = month.accounts.map(\.rawValue).joined(separator: ", ")
            guard !month.accounts.isEmpty else { return lines + ["No account is on budget."] }
            if month.isEmpty {
                lines.append("Nothing recorded on \(accounts).")
            } else {
                var table = TextTable([.left(""), .right("")], showsHeader: false)
                table.add(["Came in", Format.amount(month.cameIn)])
                table.add(["Went out", Format.amount(month.wentOut)])
                table.add(["Kept", Format.signed(month.kept)])
                lines += table.lines()
                lines.append("Went out:")
                var out = TextTable([.left(""), .right(""), .left("")], showsHeader: false)
                for group in groups {
                    out.add([name(group.category), Format.amount(group.amount),
                             budget?.amounts[group.category].map { "of \(Format.amount($0))" } ?? ""])
                }
                if month.notSorted != 0 { out.add(["Not sorted", Format.amount(month.notSorted), ""]) }
                if month.tax != 0 { out.add(["Tax", Format.amount(month.tax), ""]) }
                lines += out.lines()
                if let rest = budget?.rest {
                    lines.append("The budget had \(Format.amount(rest)) for everything else.")
                }
                if month.oneOffs != 0 {
                    lines.append("One-offs of \(Format.amount(month.oneOffs)), such as an inheritance, aren't in what "
                        + "came in.")
                }
                for move in month.moves {
                    let other = move.account.map(\.rawValue) ?? "accounts no line names"
                    lines.append(move.amount > 0 ? "Moved \(Format.amount(move.amount)) to \(other)."
                                                 : "Took \(Format.amount(-move.amount)) from \(other).")
                }
                if month.unexplained != 0 {
                    lines.append("Balances changed by \(Format.signed(month.unexplained)) that no line explains.")
                }
                lines.append("On budget: \(accounts).")
            }
            if !month.unrecorded.isEmpty {
                lines.append("The balance changed with nothing recorded: "
                    + month.unrecorded.map(\.rawValue).joined(separator: ", ") + ".")
            }
            if !month.unconverted.isEmpty {
                lines.append("Amounts without an exchange rate into \(month.currency.rawValue), left out: "
                    + month.unconverted.map(\.rawValue).joined(separator: ", ") + ".")
            }
            return lines
        }

        var json: JSON {
            JSON(month: month.month.description, currency: month.currency.rawValue,
                 accounts: month.accounts.map(\.rawValue), cameIn: Format.json(month.cameIn),
                 wentOut: Format.json(month.wentOut), spent: Format.json(month.spent), tax: Format.json(month.tax),
                 kept: Format.json(month.kept), oneOffs: Format.json(month.oneOffs),
                 groups: groups.map { group in
                     JSON.Group(id: group.category.rawValue, name: name(group.category),
                                spent: Format.json(group.amount),
                                budget: budget?.amounts[group.category].map { Format.json($0) })
                 },
                 notSorted: Format.json(month.notSorted), restBudget: budget?.rest.map { Format.json($0) },
                 unexplained: Format.json(month.unexplained),
                 moved: month.moves.map { JSON.Move(account: $0.account?.rawValue, amount: Format.json($0.amount)) },
                 unrecorded: month.unrecorded.map(\.rawValue), unconverted: month.unconverted.map(\.rawValue))
        }

        struct JSON: Encodable {
            var month: String
            var currency: String
            var accounts: [String]
            var cameIn: String
            var wentOut: String
            var spent: String
            var tax: String
            var kept: String
            var oneOffs: String
            var groups: [Group]
            var notSorted: String
            /// What the closed month's budget had for no group in particular.
            var restBudget: String?
            var unexplained: String
            var moved: [Move]
            var unrecorded: [String]
            var unconverted: [String]

            struct Group: Encodable {
                var id: String
                var name: String
                var spent: String
                var budget: String?
            }

            struct Move: Encodable {
                var account: String?
                var amount: String
            }
        }
    }
}
