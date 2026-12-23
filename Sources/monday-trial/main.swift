// A trial, not part of the product: measures an answer to the week on the example libraries.
import Foundation
import Model
import Planner
import Storage

func d(_ text: String) -> Decimal { Decimal(string: text)! }
func load(_ name: String) throws -> Library {
    try LibraryFolder(root: URL(fileURLWithPath: "Sources/TestSupport/Resources/\(name)")).load().library
}
func fmt(_ x: Double, _ n: Int = 2) -> String { String(format: "%.\(n)f", x) }
func stats(_ x: [Double]) -> (mean: Double, sd: Double, min: Double, max: Double) {
    let m = x.reduce(0, +) / Double(x.count)
    let v = x.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(max(1, x.count - 1))
    return (m, v.squareRoot(), x.min()!, x.max()!)
}

struct Case { var name: String; var plan: PlanDocument; var library: Library }

let eu = try load("ExampleLibrary"), us = try load("ExampleLibraryUS")
var cases: [Case] = []
for (tag, library) in [("eu", eu), ("us", us)] {
    for (id, plan) in library.plans.sorted(by: { $0.key < $1.key }) {
        cases.append(Case(name: "\(tag)/\(id.rawValue)", plan: plan, library: library))
    }
}
var flexible = us.plans["base"]!
flexible.spending.flexible = FlexibleSpending(enabled: true)
cases.append(Case(name: "us/base+flexible", plan: flexible, library: us))
var glide = us.plans["base"]!
glide.portfolio.targetMix = [.equity: d("0.8"), .bonds: d("0.2")]
glide.portfolio.targetMixByAge = [TargetMixStep(fromAge: .retirement, mix: [.equity: d("0.4"), .bonds: d("0.6")])]
cases.append(Case(name: "us/base+mix at retirement", plan: glide, library: us))

/// The wide search every measurement uses: halving over all Mondays from the start to age 75.
func wide(_ trial: MondayTrial) async throws -> CalendarDate? {
    let low = trial.startDate.mondayOnOrBefore
    let high = trial.birthday(75).mondayOnOrBefore
    return try await trial.search(after: low, upTo: high).date
}
func weeks(_ a: CalendarDate, _ b: CalendarDate) -> Double { Double(a.days(to: b)) / 7 }

/// Everyday changes, `euros` a month less spent while working and retired.
func spendLess(_ plan: PlanDocument, _ perMonth: Int) -> PlanDocument {
    var plan = plan
    plan.spending.working -= Decimal(perMonth * 12)
    plan.spending.retired -= Decimal(perMonth * 12)
    return plan
}

let arguments = CommandLine.arguments
let mode = arguments.count > 1 ? arguments[1] : "curve"
let only = arguments.count > 2 ? arguments[2] : ""
let chosen = cases.filter { only.isEmpty || $0.name == only }

for item in chosen {
    guard let trial = try await MondayTrial(plan: item.plan, library: item.library, runs: 2000) else {
        print(item.name, "can't run"); continue
    }
    guard let found = try await wide(trial) else { print(item.name, "no date by 75"); continue }
    switch mode {
    case "curve":
        // Every Monday for 78 weeks either side.
        let dates = (-78...78).map { found.adding(days: 7 * $0) }.filter { $0 > trial.startDate }
        var hits: [[Bool]] = []
        for date in dates { hits.append(try await trial.successes(on: date)) }
        let rates = hits.map { Double($0.filter { $0 }.count) / 2000 }
        let steps = zip(rates.dropFirst(), rates).map { $0 - $1 }
        let falls = steps.filter { $0 < 0 }
        let flat = steps.filter { $0 == 0 }.count
        let first = rates.firstIndex { $0 >= trial.confidence }, last = rates.lastIndex { $0 < trial.confidence }
        let biggest = steps.indices.sorted { abs(steps[$0]) > abs(steps[$1]) }.prefix(3)
            .map { "\(dates[$0 + 1]) \(fmt(steps[$0] * 100))" }.joined(separator: ", ")
        print("""
        \(item.name): \(found), confidence \(trial.confidence)
          points a year \(fmt((rates.last! - rates.first!) * 100 / Double(dates.count - 1) * 52)); \
        weeks up \(steps.count - falls.count - flat), flat \(flat), down \(falls.count), largest fall \(fmt((falls.min() ?? 0) * 100))
          first Monday at the level \(first.map { "\(dates[$0])" } ?? "-"), last below it \(last.map { "\(dates[$0])" } ?? "-")
          largest steps (points): \(biggest)
        """)
        if arguments.count > 3 { for (date, rate) in zip(dates, rates) { print("   ", date, fmt(rate * 100)) } }
    case "seeds":
        // How far the date depends on the luck of the draw, and how far a change's effect does.
        for runs in [250, 2000, 10_000] {
            let seeds = runs == 10_000 ? 1...12 : 1...30
            var at: [Double] = [], small: [Double] = [], large: [Double] = []
            for seed in seeds {
                guard let base = try await MondayTrial(plan: item.plan, library: item.library, runs: runs, seed: seed),
                      let a = try await MondayTrial(plan: spendLess(item.plan, 35), library: item.library, runs: runs, seed: seed),
                      let b = try await MondayTrial(plan: spendLess(item.plan, 150), library: item.library, runs: runs, seed: seed),
                      let date = try await wide(base), let da = try await wide(a), let db = try await wide(b) else { continue }
                at.append(weeks(found, date)); small.append(weeks(da, date)); large.append(weeks(db, date))
            }
            let s = stats(at), p = stats(small), q = stats(large)
            print("""
            \(item.name) runs \(runs), \(at.count) seeds: date sd \(fmt(s.sd, 1)) weeks (\(fmt(s.min, 0))…\(fmt(s.max, 0))); \
            35 a month less: \(fmt(p.mean, 1)) sooner, sd \(fmt(p.sd, 1)) (\(fmt(p.min, 0))…\(fmt(p.max, 0))); \
            150 less: \(fmt(q.mean, 1)), sd \(fmt(q.sd, 1)) (\(fmt(q.min, 0))…\(fmt(q.max, 0)))
            """)
        }
    case "ladder":
        // A slider moved in steps of 10 a month: does each step move the date the right way?
        var line: [Int] = []
        for step in 0...30 {
            let changed = try await MondayTrial(plan: spendLess(item.plan, step * 10), library: item.library, runs: 2000)!
            line.append(try await wide(changed).map { Int(weeks($0, found)) } ?? 9999)
        }
        print("\(item.name): weeks sooner per 10 a month less:", line.map(String.init).joined(separator: " "),
              "| wrong-way steps:", zip(line.dropFirst(), line).filter { $0 < $1 }.count)
    case "roll", "roll-by-year":
        // The same money, the plan started from later and later days: what a new check-in alone does.
        for seed in 1...4 {
            var line: [String] = []
            for day in ["2026-10-31", "2026-11-30", "2026-12-31", "2027-01-31", "2027-02-28"] {
                let start: String = day
                var plan = item.plan
                if arguments.last == "no-growth" { for i in plan.work.indices { plan.work[i].realGrowth = nil } }
                plan.portfolio.start = .date(CalendarDate(start)!)
                guard let t = try await MondayTrial(plan: plan, library: item.library, runs: 2000, seed: seed,
                                                      drawsByCalendarYear: mode == "roll-by-year"),
                      let date = try await wide(t) else { line.append("\(day): -"); continue }
                line.append("\(t.startDate): \(fmt(weeks(found, date), 0))")
            }
            print("\(item.name) seed \(seed), weeks from \(found):", line.joined(separator: "  "))
        }
    case "time":
        let clock = ContinuousClock()
        var results: [String] = []
        for (label, options) in [("full", PlannerOptions()), ("headline", PlannerOptions(ageScan: .headline)),
                                 ("fast 250", PlannerOptions.fast())] {
            var best = Duration.seconds(999)
            for _ in 0..<3 {
                best = min(best, try await clock.measure {
                    _ = try await Planner.run(plan: item.plan, library: item.library, options: options)
                })
            }
            results.append("\(label) \(best)")
        }
        for runs in [250, 2000, 10_000] {
            var make = Duration.seconds(999), search = make, all = make, steps = 0
            for _ in 0..<3 {
                var t: MondayTrial?
                make = min(make, try await clock.measure { t = try await MondayTrial(plan: item.plan, library: item.library, runs: runs) })
                let age = (t!.currentAge...75).first { t!.birthday($0) >= found }!
                search = min(search, try await clock.measure {
                    steps = try await t!.search(after: t!.birthday(age - 1).mondayOnOrBefore,
                                               upTo: t!.birthday(age).mondayOnOrBefore.adding(days: 7)).steps
                })
                all = min(all, try await clock.measure { _ = try await wide(t!) })
            }
            results.append("\(runs) runs: draws \(make), one year's Mondays \(search) in \(steps) steps, from scratch \(all)")
        }
        print(item.name, "\n  " + results.joined(separator: "\n  "))
    case "settled":
        // The search that skips settled runs against the plain one: same date, how much less work, how long.
        let clock = ContinuousClock()
        var same = 0, off: [Double] = [], shares: [Double] = [], backwards = 0
        for seed in 1...8 {
            let t = try await MondayTrial(plan: item.plan, library: item.library, runs: 2000, seed: seed)!
            guard let date = try await wide(t) else { continue }
            let age = (t.currentAge...80).first { t.birthday($0) >= date }!
            let low = t.birthday(age - 1).mondayOnOrBefore, high = t.birthday(age).mondayOnOrBefore.adding(days: 7)
            let plain = try await t.search(after: low, upTo: high)
            let quick = try await t.settledSearch(after: low, upTo: high)
            if let a = plain.date, let b = quick.date {
                if a == b { same += 1 }
                off.append(weeks(a, b)); shares.append(Double(quick.simulated) / Double(plain.steps * 2000))
            }
            if seed == 1 {
                let early = try await t.successes(on: low), late = try await t.successes(on: high)
                backwards = zip(early, late).filter { $0 && !$1 }.count
            }
        }
        var times: [String] = []
        for runs in [2000, 5000, 10_000] {
            var t: MondayTrial?
            let draws = try await clock.measure { t = try await MondayTrial(plan: item.plan, library: item.library, runs: runs) }
            guard let date = try await wide(t!) else { continue }
            let age = (t!.currentAge...80).first { t!.birthday($0) >= date }!
            let low = t!.birthday(age - 1).mondayOnOrBefore, high = t!.birthday(age).mondayOnOrBefore.adding(days: 7)
            let took = try await clock.measure { _ = try await t!.settledSearch(after: low, upTo: high) }
            times.append("\(runs): draws \(draws), search \(took)")
        }
        print("\(item.name): same date \(same) of \(off.count), weeks apart \(off), work \(fmt(stats(shares).mean * 100, 0))%, "
              + "runs that fail by working a year longer \(backwards) of 2000\n  \(times.joined(separator: "; "))")
    default: break
    }
    fflush(nil)
}
