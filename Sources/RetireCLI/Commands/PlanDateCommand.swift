import ArgumentParser
import Foundation
import Model
import Planner

/// `retire plan date`: what it takes to stop at an age or on a day you pick
/// (PLANNER.md, "Picking a day").
struct PlanDateCommand: RetireSubcommand {
    static let configuration = CommandConfiguration(
        commandName: "date",
        abstract: "Show what it takes to stop at an age or on a day you pick.",
        discussion: """
            Prints how likely the plan is to last when you stop then and nothing else changes. When \
            that's less than the plan's confidence level, it prints how much less to spend, how much \
            more to earn until then, or how much more to have today: each is enough on its own. When \
            it's enough, it prints how much more you could spend.
            """)

    @OptionGroup var options: LibraryOptions

    @Argument(help: ArgumentHelp("An age, for the first Monday from that birthday, or a date.",
                                 valueName: "age|YYYY-MM-DD"))
    var day: String

    @Option(help: ArgumentHelp("The plan, plans/<id>.json. Default: the main plan.", valueName: "id"))
    var plan: String?

    @Flag(help: "Print JSON.")
    var json = false

    func run(in context: CLIContext) async throws {
        let loaded = try options.load(in: context)
        let document = try PlanCommand.plan(plan.map { PlanID($0) }, in: loaded.library)
        let start = document.startDate(in: loaded.library, today: context.today)
        let picked: CalendarDate
        if let age = Int(day) {
            guard let birthDate = loaded.library.settings.person?.birthDate else {
                throw CLIError("An age needs your birth date in library.json. Give a date instead.")
            }
            guard (0...150).contains(age) else { throw CLIError("\(age) isn't an age.") }
            picked = Planner.monday(atAge: age, birthDate: birthDate, start: start)
        } else if let date = CalendarDate(day) {
            picked = date
        } else {
            throw CLIError("\"\(day)\" is neither an age nor a date such as 2040-06-30.")
        }
        guard picked >= start else { throw CLIError("The plan starts on \(start), after \(picked).") }
        let last = loaded.library.settings.person?.birthDate.map { $0.year + document.effectiveEndAge }
        if let last, picked.year > last { throw CLIError("The plan ends in \(last), before \(picked).") }
        var plannerOptions = PlannerOptions()
        plannerOptions.today = context.today
        do {
            let ways = try await Planner.waysToStop(on: picked, plan: document, library: loaded.library,
                                                    options: plannerOptions)
            try context.console.print(Report(ways: ways, currency: loaded.library.settings.baseCurrency), json: json)
        } catch let error as PlannerError {
            throw CLIError(PlanCommand.message(for: error, plan: document))
        }
    }

    struct Report: CommandReport {
        let ways: WaysToStop
        let currency: CurrencyCode

        func lines() -> [String] {
            func amount(_ value: Decimal) -> String { "\(Format.amount(value, places: 0)) \(currency)" }
            var lines = ["Stopping on \(ways.day) works in \(PlanReport.percent(ways.chance)) of simulated futures."]
            if ways.works {
                lines.append(ways.spendMore.map {
                    $0 == 0 ? "There's nothing to spare." : "You could spend \(amount($0)) a month more, for good."
                } ?? "It works however much more you spend.")
                return lines
            }
            lines.append("Any one of these is enough:")
            lines.append(ways.spendLess.map { "  Spend \(amount($0)) a month less, for good" }
                ?? "  Spending less isn't enough")
            if let more = ways.earnMore { lines.append("  Bring in \(amount(more)) a month more until then") }
            if let more = ways.moreToday { lines.append("  Have \(amount(more)) more today") }
            return lines
        }

        struct JSON: Encodable {
            var day: CalendarDate
            var chance: Double
            var works: Bool
            /// Amounts a month.
            var spendMore, spendLess, earnMore: String?
            var moreToday: String?
        }

        var json: JSON {
            JSON(day: ways.day, chance: ways.chance, works: ways.works, spendMore: ways.spendMore?.fileString,
                 spendLess: ways.spendLess?.fileString, earnMore: ways.earnMore?.fileString,
                 moreToday: ways.moreToday?.fileString)
        }
    }
}
