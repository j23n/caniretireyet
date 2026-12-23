import ArgumentParser
import Foundation
import Model
import Storage
import Tracker

/// `retire spending`: the money in and out recorded at check-ins on cash and
/// savings accounts, summed over a year (Tracker's
/// `Valuator.moneyInOut(from:through:accounts:)`), and the savings rate:
/// what came in, was saved and was spent (`Valuator.savingsRate(from:through:)`).
struct SpendingCommand: RetireSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "spending",
        abstract: "Sum up the money that came in and went out of cash and savings accounts.",
        discussion: """
            Adds up moneyIn and moneyOut, recorded at check-ins on cash and savings accounts, over \
            the twelve months to today, or a calendar year with --year, in the library's base \
            currency. Money out is roughly what you spent: money moved between your own accounts isn't \
            in either, but credit card, loan and mortgage payments are money out. Values without both \
            amounts, and an account's first value, aren't counted. Without --account, also the savings \
            rate: what you saved of what came in. Saved is what every account saved, worked out \
            from balances and trades, so money moved between your accounts cancels out and a loan's \
            principal repaid is saved. Came in is money in plus what was paid into pension funds and \
            TFR. A one-off, such as an inheritance, is saved but neither came in nor spent, so the rate \
            is what the pay saved, saved less the one-offs, over what came in. Spent is what came in \
            less what the pay saved. When statement lines are sorted into spending categories, also \
            what was spent in each group of categories, and in each category of a group; what they don't explain, such as card bills, \
            cash and accounts without lines, is not sorted.
            """)

    @OptionGroup var options: LibraryOptions

    @Option(help: "A calendar year. Default: the twelve months to today.")
    var year: Int?

    @Option(help: ArgumentHelp("Only this account.", valueName: "account"))
    var account: String?

    @Flag(help: "Print JSON.")
    var json = false

    func validate() throws {
        if let year, !(1...9999).contains(year) { throw ValidationError("--year must be between 1 and 9999.") }
    }

    func run(in context: CLIContext) async throws {
        let loaded = try options.load(in: context)
        var only: Set<AccountID>?
        if let id = account {
            let account = try loaded.account(id)
            guard account.kind.recordsMoneyInOut else {
                throw CLIError("\(account.id) is a \(account.kind.rawValue) account; only cash and savings accounts "
                    + "record money in and out.")
            }
            only = [account.id]
        }
        let valuator = Valuator(library: loaded.library)
        let from = year.map { CalendarDate.firstDay(ofYear: $0) } ?? context.today.adding(years: -1).adding(days: 1)
        let through = year.map { CalendarDate.lastDay(ofYear: $0) } ?? context.today
        let summary = valuator.moneyInOut(from: from, through: through, accounts: only ?? valuator.cameInAccounts)
        let savings = only == nil ? valuator.savingsRate(from: from, through: through) : nil
        let flow = savings.map { valuator.cashFlow(in: loaded.library, of: $0) }
        let names = Dictionary(loaded.library.settings.allCategories.map { ($0.id, $0.name) },
                               uniquingKeysWith: { first, _ in first })
        try context.console.print(Report(summary: summary, account: only?.first, savings: savings, flow: flow,
                                         categoryNames: names), json: json)
    }

    struct Report: CommandReport {
        let summary: MoneyInOutSummary
        let account: AccountID?
        /// The savings rate over the same values; `nil` for one account.
        var savings: SavingsRate? = nil
        /// Where the money went over the savings rate's days; `nil` for one account.
        var flow: CashFlow? = nil
        /// The categories' names, by ID.
        var categoryNames: [CategoryID: String] = [:]

        /// A category's name: its own, else ``Model/SpendingCategory/unlisted(_:)``'s.
        private func name(_ id: CategoryID) -> String {
            categoryNames[id] ?? SpendingCategory.unlisted(id).name
        }

        /// What a group's spending splits into; nothing when no line names
        /// one of its categories.
        private func parts(of group: CategoryID, in spending: CategorySpending) -> [CategorySpending.Entry] {
            let parts = spending.categories(in: group)
            return parts.contains { $0.category != group } ? parts : []
        }

        func lines() -> [String] {
            let whose = account.map { " of \($0)" } ?? ""
            var lines = ["Money in and out\(whose), \(Format.range(summary.from, summary.through)), "
                + "in \(summary.currency.rawValue)"]
            let unconverted = "Values without an exchange rate into \(summary.currency.rawValue), left out: "
                + summary.unconverted.map(\.rawValue).joined(separator: ", ") + "."
            guard let perYear = summary.moneyOutPerYear else {
                lines.append(summary.isComplete
                    ? "Nothing recorded. Check-ins record money in and out on cash and savings accounts, from "
                        + "their second value on."
                    : unconverted)
                return lines
            }
            var table = TextTable([.left(""), .right("")], showsHeader: false)
            table.add(["In", Format.amount(summary.moneyIn)])
            table.add(["Out", Format.amount(summary.moneyOut)])
            table.add(["Net", Format.signed(summary.net)])
            table.add(["Out a year", Format.amount(perYear)])
            lines += table.lines()
            let months = summary.months.count
            lines.append("\(Wording.count(months, "month")) recorded "
                + "(\(Format.range(summary.months[0], summary.months[months - 1]))); out a year scales each account's "
                + "money out to 365 days by the days its values cover.")
            if let savings, let rate = savings.rate {
                let pensions = savings.pensionContributions > 0
                    ? ", \(Format.amount(savings.pensionContributions)) of it paid into pension funds and TFR" : ""
                let tax = savings.tax > 0 ? " after \(Format.amount(savings.tax)) in tax" : ""
                let spent = savings.spent < 0 ? ""
                    : ", and spent \(Format.amount(savings.spent)) (\(Format.amount(savings.spentPerYear)) a year)"
                // A pay account whose value runs past the period covers no days in it.
                let days = savings.from < savings.payThrough
                    ? " from \(savings.from.adding(days: 1)) to \(savings.payThrough)"
                    : ", with no days of pay in the period"
                lines.append("Savings rate \(Format.percent(rate)): you saved "
                    + "\(Format.amount(savings.savedFromPay)) of the \(Format.amount(savings.income)) that came "
                    + "in\(days)\(tax)\(pensions)\(spent).")
                if savings.oneOffs > 0 {
                    lines.append("With one-offs of \(Format.amount(savings.oneOffs)), such as an inheritance, you "
                        + "saved \(Format.amount(savings.saved)) in all: they're saved, but neither came in nor spent.")
                }
                if savings.spent < 0 {
                    lines.append("More was saved than came in: some income may not be recorded.")
                }
                if let flow, !flow.categories.isEmpty {
                    lines.append("Spent by category:")
                    var categories = TextTable([.left(""), .right(""), .right("")], showsHeader: false)
                    for entry in flow.categories.entries {
                        categories.add([name(entry.category), Format.amount(entry.amount),
                                        Wording.count(entry.lines, "line")])
                        for part in parts(of: entry.category, in: flow.categories) {
                            let name = part.category == entry.category ? "No category" : name(part.category)
                            categories.add(["  " + name, Format.amount(part.amount), Wording.count(part.lines, "line")])
                        }
                    }
                    categories.add(["Not sorted", Format.signed(flow.notSorted), ""])
                    lines += categories.lines()
                    lines.append(flow.notSorted < 0
                        ? "The categories add up to more than was spent: some income or a move between your "
                            + "accounts may not be recorded."
                        : "Not sorted is what the categories don't explain: card bills paid in one go, cash, "
                            + "accounts without lines and lines without a category.")
                }
            }
            if !summary.isComplete { lines.append(unconverted) }
            return lines
        }

        var json: JSON {
            JSON(from: summary.from.description, through: summary.through.description,
                 currency: summary.currency.rawValue, account: account?.rawValue,
                 moneyIn: Format.json(summary.moneyIn), moneyOut: Format.json(summary.moneyOut),
                 net: Format.json(summary.net), moneyOutPerYear: summary.moneyOutPerYear.map { Format.json($0) },
                 months: summary.months.map(\.description), unconverted: summary.unconverted.map(\.rawValue),
                 savingsRate: savings?.rate.map { Format.json($0, places: 4) },
                 cameIn: savings.map { Format.json($0.income) },
                 pensionContributions: savings.map { Format.json($0.pensionContributions) },
                 tax: savings.map { Format.json($0.tax) },
                 savedFromPay: savings.map { Format.json($0.savedFromPay) },
                 saved: savings.map { Format.json($0.saved) },
                 spent: savings.map { Format.json($0.spent) },
                 spentPerYear: savings.map { Format.json($0.spentPerYear) },
                 oneOffs: savings.map { Format.json($0.oneOffs) },
                 categories: flow.map { flow in
                     flow.categories.entries.map { entry in
                         let parts = parts(of: entry.category, in: flow.categories).map { category($0) }
                         return category(entry, parts: parts.isEmpty ? nil : parts)
                     }
                 },
                 notSorted: flow.map { Format.json($0.notSorted) })
        }

        private func category(_ entry: CategorySpending.Entry, parts: [JSON.Category]? = nil) -> JSON.Category {
            JSON.Category(id: entry.category.rawValue, name: name(entry.category), amount: Format.json(entry.amount),
                          lines: entry.lines, categories: parts)
        }

        struct JSON: Encodable {
            var from: String
            var through: String
            var currency: String
            /// The account summed up; absent for every account.
            var account: String?
            var moneyIn: String
            var moneyOut: String
            var net: String
            /// Each account's money out × 365 / the days its values cover, added
            /// up; absent when nothing was recorded.
            var moneyOutPerYear: String?
            /// The months with a value counted.
            var months: [String]
            var unconverted: [String]
            /// What was saved of what came in, as a fraction; absent for one
            /// account, when no money in and out was counted, or when nothing
            /// came in.
            var savingsRate: String?
            /// Money in plus the pension contributions, less tax, over the days the pay covers; absent for one account or
            /// when no money in and out was counted. So are the ones below.
            var cameIn: String?
            /// What was paid into pension funds and TFR over those days.
            var pensionContributions: String?
            /// Tax over those days: tax money out recorded, less refunds,
            /// plus what moved into tax pots. Not in came in.
            var tax: String?
            /// What the pay saved over those days: saved, less the one-offs.
            /// The savings rate is it over came in.
            var savedFromPay: String?
            /// What every account saved over those days, the one-offs with it.
            var saved: String?
            /// What came in less what the pay saved.
            var spent: String?
            /// Spent, scaled to a year by the days.
            var spentPerYear: String?
            /// Money from outside that was neither income nor spending: in
            /// saved, not in came in or spent.
            var oneOffs: String?
            /// What was spent in each group of categories, the most first; absent for
            /// one account or when no money in and out was counted.
            var categories: [Category]?
            /// What was spent that no category explains: spent less the
            /// categories. Below zero when they add up to more than was spent.
            var notSorted: String?

            struct Category: Encodable {
                var id: String
                var name: String
                var amount: String
                var lines: Int
                /// What a group splits into, the most first: its categories,
                /// and the group's own ID for the lines that name only the
                /// group. Absent when no line names one of its categories.
                var categories: [Category]?
            }
        }
    }
}
