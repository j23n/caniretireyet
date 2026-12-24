import Foundation
import Model
@testable import Planner
import Testing
import TestSupport

/// Cases worked out by hand: zero volatility and known returns. The start
/// date is a year-end unless a test says otherwise, so every simulated
/// year is whole.
struct DeterministicTests {
    /// A check-in on 31 January pays February's work at the raise the plan
    /// had for it, when the pay says its year; without one the raise waits.
    @Test func aPayWithItsYearKeepsItsRaiseAfterANewYear() async throws {
        func income(from start: CalendarDate, payYear: Int?) async throws -> [Double] {
            var work = Sample.work(from: "2020-01-01", net: "36500", growth: "0.1")
            work.netIncomeYear = payYear
            let library = Sample.library(birth: "1980-06-01", on: start, [SampleAccount(id: "broker", balance: 100_000)])
            let result = try await Sample.run(Sample.plan(retire: .age(60), endAge: 90, retired: "20000", work: [work]),
                                              library)
            return result.expectedPath.years.map { $0.income.reduce(0) { $0 + $1.amount } }
        }
        let before = try await income(from: "2025-12-31", payYear: 2025)
        let after = try await income(from: "2026-01-31", payYear: 2025)
        #expect(abs(before[0] - 40_150) < 1e-6)
        #expect(abs(after[0] - 40_150 * 334 / 365) < 1e-6)
        #expect(abs(after[1] - before[1]) < 1e-6)
        let without = try await income(from: "2026-01-31", payYear: nil)
        #expect(abs(without[1] - 40_150) < 1e-6)
    }

    /// Born 1966-01-01, 59 on the start date, retiring now, funding ages 60–64.
    let retiree = Sample.library(birth: "1966-01-01", on: "2025-12-31",
                                 [SampleAccount(id: "broker", balance: 100_000)])

    @Test func drawdownMatchesTheClosedForm() async throws {
        let plan = Sample.plan(retire: .age(59), endAge: 64, retired: "10000")
        let result = try await Sample.run(plan, retiree)

        // Spending is withdrawn in the middle of each year, between two halves of
        // its 5%, h = √1.05 each: V_k = (V_{k-1} × h − S) × h, so
        // V_n = 1.05^n V_0 − S × h × (1.05^n − 1) / 0.05.
        let half = 1.05.squareRoot()
        #expect(result.expectedPath.years.map(\.year) == Array(2026...2030))
        #expect(close(result.expectedValue(in: 2026), 105_000 - 10_000 * half))
        #expect(close(result.expectedValue(in: 2026), 94_753.049234))
        #expect(close(result.expectedValue(in: 2027), 89_243.750930))
        #expect(close(result.expectedValue(in: 2028), 83_458.987710))
        let growth: Double = pow(1.05, 5)
        let closedForm: Double = growth * 100_000 - 10_000 * half * (growth - 1) / 0.05
        #expect(close(result.expectedValue(in: 2030), closedForm))
        #expect(close(result.expectedValue(in: 2030), 71_007.284880))

        #expect(result.answer.currentAge == 59)
        #expect(result.answer.canRetireNow)
        #expect(result.answer.successIfRetiringNow == 1)
        #expect(result.answer.earliestAge == 59)
        #expect(result.expectedPath.failure == nil)
        let firstYear = try #require(result.expectedPath.years.first)
        #expect(firstYear.fraction == 1 && firstYear.workingShare == 0)
        #expect(close(firstYear.spending, 10_000))
        #expect(firstYear.income.map(\.kind) == [.withdrawal])
        #expect(firstYear.totalTax == 0)
        #expect(close(firstYear.savings, -10_000))
    }

    @Test func runningOutIsAFailure() async throws {
        let library = Sample.library(birth: "1966-01-01", on: "2025-12-31",
                                     [SampleAccount(id: "broker", balance: 30_000)])
        let plan = Sample.plan(retire: .age(59), endAge: 64, retired: "10000", equityReturn: "0")
        let result = try await Sample.run(plan, library)

        // 30,000 covers 2026–2028; 2029 (age 63) has nothing left.
        #expect(result.expectedPath.failure == RunFailure(year: 2029, age: 63, reason: .depleted))
        #expect(result.answer.successIfRetiringNow == 0)
        #expect(!result.answer.canRetireNow)
        #expect(zip(result.fan.map(\.p50), [20_000.0, 10_000, 0, 0, 0]).allSatisfy { close($0, $1, 1e-9) })
        #expect(result.failures.failed == result.failures.runs)
        #expect(result.failures.medianFailureAge == 63)
        #expect(result.failures.bridges.isEmpty)
    }

    @Test func savingThenDrawingDown() async throws {
        // Born 1986-01-01: works 2026–2030, retires on 1 January 2031 at 45.
        let library = Sample.library(birth: "1986-01-01", on: "2025-12-31",
                                     [SampleAccount(id: "broker", balance: 50_000)])
        let plan = Sample.plan(retire: .age(45), endAge: 50, working: "40000", retired: "30000",
                               work: [Sample.work(from: "2026-01-01", net: "60000")])
        let result = try await Sample.run(plan, library)

        // Savings of 20,000 go in in the middle of each working year, and earn
        // half its 5%, h = √1.05, by its end.
        let half = 1.05.squareRoot()
        let growth: Double = pow(1.05, 5)
        let saved: Double = growth * 50_000 + 20_000 * half * (growth - 1) / 0.05
        #expect(close(result.expectedValue(in: 2030), saved))
        #expect(close(result.expectedValue(in: 2031), (saved * half - 30_000) * half))
        let first = try #require(result.expectedPath.years.first)
        #expect(first.workingShare == 1)
        #expect(close(first.savings, 20_000))
        #expect(first.income == [IncomeItem(kind: .work, id: "work-0", label: "Work", amount: 60_000)])
        #expect(first.totalTax == 0)
        #expect(result.expectedPath.years.first { $0.year == 2031 }?.workingShare == 0)
        #expect(result.markers.contains(TimelineMarker(kind: .retirement, year: 2031, age: 45, label: "Retirement")))
    }

    @Test func incomeFromWorkGrowsInRealTerms() async throws {
        let library = Sample.library(birth: "1986-01-01", on: "2025-12-31",
                                     [SampleAccount(id: "broker", balance: 0)])
        let plan = Sample.plan(retire: .age(45), endAge: 50, retired: "0", equityReturn: "0",
                               work: [Sample.work(from: "2026-01-01", net: "40000", growth: "0.1")])
        let result = try await Sample.run(plan, library)

        // 40,000, then 44,000, then 48,400, all saved.
        #expect(close(result.expectedValue(in: 2026), 40_000))
        #expect(close(result.expectedValue(in: 2027), 84_000))
        #expect(close(result.expectedValue(in: 2028), 132_400))
    }

    @Test func salesPayTaxOnTheirGainShare() async throws {
        let plan = Sample.plan(retire: .age(59), endAge: 64, retired: "10000", equityReturn: "0.21",
                               inflation: "0", investmentRate: "0.25", unrealizedGainShare: "0.5")
        let result = try await Sample.run(plan, retiree)

        // A year of 21% is two halves of 10%. By the middle of 2026 the 100,000,
        // bought for 50,000, is worth 110,000: 6/11 of a sale is gain. Sell
        // 10,000 / (1 − 0.25 × 6/11) = 11,578.95; the tax is paid out of the sale.
        // The 98,421.05 left grows by the other 10%.
        let sold = 10_000 / (1 - 0.25 * 6 / 11)
        #expect(close(sold, 11_578.947368))
        #expect(close(result.expectedValue(in: 2026), (110_000 - sold) * 1.1))
        let first = try #require(result.expectedPath.years.first)
        #expect(first.wealthTax == 0)
        #expect(close(first.investmentTax, sold * 0.25 * 6 / 11))
        #expect(close(first.income.first { $0.kind == .withdrawal }?.amount, sold))
        #expect(close(first.savings, -sold))
    }

    /// A debt the plan counts is paid off at the start. The investments
    /// sold for it realise their share of the gains, and the tax on them is
    /// paid with the first year's taxes.
    @Test func payingOffADebtFromInvestmentsPaysTaxOnTheirGains() async throws {
        let library = Sample.library(birth: "1966-01-01", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 100_000),
            SampleAccount(id: "loan", kind: .loan, mix: nil, balance: -20_000),
        ])
        let plan = Sample.plan(retire: .age(59), endAge: 64, retired: "0", equityReturn: "0", inflation: "0",
                               investmentRate: "0.25", unrealizedGainShare: "0.5")
        let result = try await Sample.run(plan, library)

        // 20,000 sold, half of it gain: 2,500 of tax, due in 2026. Paying it
        // sells 2,500 / (1 − 0.25 × 0.5) = 2,857.14, with its own tax.
        #expect(result.start.planAssets == 80_000)
        let first = try #require(result.expectedPath.years.first)
        #expect(close(first.investmentTax, 2_500 / 0.875))
        #expect(close(first.income.first { $0.kind == .withdrawal }?.amount, 2_500 / 0.875))
        #expect(close(result.expectedValue(in: 2026), 80_000 - 2_500 / 0.875))
        #expect(result.expectedYear(2027)?.totalTax == 0)
        let warning = try #require(result.issues.first { $0.code == "planner.debtIncluded" })
        #expect(warning.message.contains("the 2500 of tax on those is paid with the first year's taxes"))

        // Cash pays a debt first, without tax.
        let withCash = Sample.library(birth: "1966-01-01", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 100_000),
            SampleAccount(id: "cash", kind: .cash, mix: nil, balance: 20_000),
            SampleAccount(id: "loan", kind: .loan, mix: nil, balance: -20_000),
        ])
        let untaxed = try await Sample.run(plan, withCash)
        #expect(untaxed.expectedPath.years.first?.totalTax == 0)
        #expect(close(untaxed.expectedValue(in: 2026), 100_000))
    }

    /// A year that sells taxable and pre-tax money together sells the same
    /// share s of both: the taxable money pays the investment rate on its
    /// gain share, the pre-tax money its own rate on the whole amount.
    @Test func aSaleTakesTheSameShareOfTaxableAndPreTaxMoney() async throws {
        let library = Sample.library(birth: "1966-01-01", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 100_000),
            SampleAccount(id: "ira", kind: .pensionFund, balance: 50_000, withdrawalTaxRate: d("0.25")),
        ])
        let plan = Sample.plan(retire: .age(59), endAge: 64, retired: "10000", equityReturn: "0",
                               inflation: "0", investmentRate: "0.25", unrealizedGainShare: "0.5")
        let result = try await Sample.run(plan, library)

        // Taxable: t = 0.25 × 0.5 = 0.125; pre-tax: t = 0.25. A sale of the share s
        // brings in s × (100,000 × 0.875 + 50,000 × 0.75) = s × 125,000, so
        // s = 10,000 / 125,000 = 0.08: 8,000 sold from the broker, 1,000 of it tax
        // on its gain, and 4,000 from the IRA, a quarter of it tax.
        #expect(result.start.buckets.map(\.withdrawalTaxRate) == [nil, 0.25])
        let first = try #require(result.expectedYear(2026))
        #expect(close(first.income.first { $0.kind == .withdrawal }?.amount, 12_000))
        #expect(close(first.investmentTax, 1_000))
        #expect(close(first.withdrawalTax, 1_000))
        #expect(close(first.withdrawalTax, 0.25 * 4_000))
        #expect(close(first.totalTax, 2_000))
        #expect(close(first.savings, -12_000))
        #expect(close(first.endAssets, 92_000 + 46_000))

        // 2027: the same of what's left, s = 10,000 / (92,000 × 0.875 + 46,000 × 0.75).
        let share = 10_000 / (92_000 * 0.875 + 46_000 * 0.75)
        let second = try #require(result.expectedYear(2027))
        #expect(close(second.investmentTax, share * 92_000 * 0.125))
        #expect(close(second.withdrawalTax, share * 46_000 * 0.25))
        #expect(close(second.endAssets, (1 - share) * 138_000))
    }

    /// Purchase costs stay in the money of the day they were paid, so the
    /// part of a value that's only inflation counts as gain.
    @Test func inflationCountsAsGain() async throws {
        let plan = Sample.plan(retire: .age(59), endAge: 64, retired: "10000", equityReturn: "0",
                               inflation: "0.21", investmentRate: "0.5", unrealizedGainShare: "0")
        let result = try await Sample.run(plan, retiree)

        // Inflation of 21% a year is 10% each half. By the middle of 2026 the cost
        // of 100,000 is 100,000 / 1.1 in today's money: 1/11 of the sale is gain,
        // so 10,000 / (1 − 0.5 / 11) is sold. By the middle of 2027 the cost of
        // what's left has lost 10% three times: its gain share is 1 − 1 / 1.1³.
        let first = 10_000 / (1 - 0.5 / 11)
        #expect(close(result.expectedValue(in: 2026), 100_000 - first))
        #expect(close(result.expectedYear(2026)?.totalTax, first - 10_000))
        let sold = 10_000 / (1 - 0.5 * (1 - 1 / 1.331))
        #expect(close(result.expectedYear(2027)?.income.first { $0.kind == .withdrawal }?.amount, sold))
        #expect(close(result.expectedValue(in: 2027), 100_000 - first - sold))
        #expect(close(result.expectedYear(2027)?.totalTax, sold - 10_000))
    }

    @Test func noCostRecordedMeansEverySaleIsGain() async throws {
        let plan = Sample.plan(retire: .age(59), endAge: 64, retired: "10000", equityReturn: "0",
                               investmentRate: "0.2")
        let result = try await Sample.run(plan, retiree)

        // A balance with no purchase cost and no estimate: 10,000 / 0.8 sold.
        #expect(close(result.expectedValue(in: 2026), 87_500))
        let issue = try #require(result.issues.first { $0.code == "planner.unknownCostBasis" })
        #expect(!issue.isError)
        // The app puts its own words in place of these (PlanIssueText).
        #expect(issue.message.contains("in the plan (portfolio.unrealizedGainShare)"))
    }

    @Test func investmentIncomeIsTaxedTheFollowingYear() async throws {
        let plan = Sample.plan(retire: .age(59), endAge: 64, retired: "0", equityReturn: "0", equityYield: "0.02",
                               inflation: "0", investmentRate: "0.25", unrealizedGainShare: "0")
        let result = try await Sample.run(plan, retiree)

        // 2026 pays out 2,000 of income, reinvested; its 500 of tax is paid in
        // 2027 by selling at cost (the reinvested income raised the cost).
        #expect(close(result.expectedValue(in: 2026), 100_000))
        #expect(result.expectedYear(2026)?.totalTax == 0)
        #expect(close(result.expectedValue(in: 2027), 99_500))
        #expect(result.expectedYear(2027)?.wealthTax == 0)
        #expect(close(result.expectedYear(2027)?.investmentTax, 500))
        #expect(close(result.expectedValue(in: 2028), 99_500 - 0.25 * 0.02 * 99_500))
    }

    @Test func wealthTaxOnWhatIsAboveTheAllowance() async throws {
        let plan = Sample.plan(retire: .age(59), endAge: 64, retired: "0", equityReturn: "0", wealthRate: "0.01")
        let result = try await Sample.run(plan, retiree)

        // 1% of the value at the start of each year: V_k = 100,000 × 0.99^k.
        for (k, year) in (2026...2030).enumerated() {
            #expect(close(result.expectedValue(in: year), 100_000 * pow(0.99, Double(k + 1))))
        }
        #expect(result.expectedYear(2027)?.investmentTax == 0)
        #expect(close(result.expectedYear(2027)?.wealthTax, 990))

        // With 50,000 untaxed: 500, then 1% of 49,500.
        let allowance = try await Sample.run(
            Sample.plan(retire: .age(59), endAge: 64, retired: "0", equityReturn: "0", wealthRate: "0.01",
                        wealthAllowance: "50000"), retiree)
        #expect(close(allowance.expectedValue(in: 2026), 99_500))
        #expect(close(allowance.expectedValue(in: 2027), 99_005))
    }

    @Test func lockedMoneyIsNotWealthTaxed() async throws {
        let library = Sample.library(birth: "1966-01-01", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 100_000),
            SampleAccount(id: "fund", kind: .pensionFund, balance: 100_000, availableFromAge: 63),
        ])
        let plan = Sample.plan(retire: .age(59), endAge: 64, retired: "0", equityReturn: "0", wealthRate: "0.01")
        let result = try await Sample.run(plan, library)

        // 2026–2028 tax only the broker; from 2029 (63 on 1 January) the fund too.
        #expect(close(result.expectedYear(2026)?.totalTax, 1_000))
        #expect(close(result.expectedYear(2029)?.totalTax, 0.01 * (100_000 * pow(0.99, 3) + 100_000)))
    }

    @Test func aPartYearPaysPartOfTheWealthTax() async throws {
        let library = Sample.library(birth: "1966-01-01", on: "2026-09-30",
                                     [SampleAccount(id: "broker", balance: 100_000)])
        let plan = Sample.plan(retire: .age(60), endAge: 64, retired: "0", equityReturn: "0", wealthRate: "0.01")
        let result = try await Sample.run(plan, library)
        #expect(close(result.expectedYear(2026)?.totalTax, 1_000 * 92 / 365))
    }

    @Test func theFirstYearStartsAfterTheCheckIn() async throws {
        let library = Sample.library(birth: "1966-01-01", on: "2026-09-30",
                                     [SampleAccount(id: "broker", balance: 100_000)])
        let plan = Sample.plan(retire: .age(60), endAge: 64, retired: "36500", equityReturn: "0")
        let result = try await Sample.run(plan, library)

        // October to December is 92 days of spending.
        let first = try #require(result.expectedPath.years.first)
        #expect(first.year == 2026 && close(first.fraction, 92.0 / 365))
        #expect(close(first.spending, 9_200))
        #expect(close(result.expectedValue(in: 2026), 90_800))
        #expect(close(result.expectedValue(in: 2027), 54_300))
        #expect(result.start.date == "2026-09-30" && result.answer.currentAge == 60)
    }

    /// Prices move by the time simulated: a first year of 92 days has 92/365
    /// of a year's inflation.
    @Test func inflationCoversTheSimulatedPart() throws {
        let library = Sample.library(birth: "1966-01-01", on: "2026-09-30",
                                     [SampleAccount(id: "broker", balance: 100_000)])
        let plan = Sample.plan(retire: .age(60), endAge: 64, retired: "10000")
        let model = try #require(PlanInterpreter.interpret(plan: plan, library: library, options: PlannerOptions()).0)
        #expect(close(model.frames[0].inflationStep, pow(1.02, 92.0 / 365), 1e-12))
        #expect(close(model.frames[1].inflationStep, 1.02, 1e-12))
    }

    @Test func lockedMoneyMakesABridgeFailure() async throws {
        // Born 1976, retiring at 49 with 50,000 to draw and 500,000 available from 60.
        let library = Sample.library(birth: "1976-01-01", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 50_000),
            SampleAccount(id: "fund", kind: .pensionFund, balance: 500_000, availableFromAge: 60),
        ])
        let plan = Sample.plan(retire: .age(49), endAge: 70, retired: "30000", equityReturn: "0")
        let result = try await Sample.run(plan, library)

        let failure = try #require(result.expectedPath.failure)
        #expect(failure.year == 2027 && failure.age == 51)
        #expect(failure.reason == .locked(LockedMoney(name: "fund", accessibleFromAge: 60)))
        #expect(result.failures.bridges.map(\.count) == [result.failures.runs])
        #expect(result.failures.bridges.first?.accessibleFromAge == 60)
        #expect(result.markers.contains { $0.kind == .accessible && $0.age == 60 && $0.label == "fund" })
        let bucket = try #require(result.start.buckets.first { $0.availableFromAge == 60 })
        #expect(bucket.accounts == ["fund"] && bucket.value == 500_000)

        // Retiring at 59, the fund opens in the second retirement year and carries the rest.
        let later = try await Sample.run(
            Sample.plan(retire: .age(59), endAge: 70, retired: "30000", equityReturn: "0"), library)
        #expect(later.expectedPath.failure == nil)
        #expect(close(later.expectedValue(in: 2036), 20_000 + 500_000 - 30_000))
    }

    /// Locked money is a bridge failure only if it could have covered what's
    /// missing until it opens: here 10,000 in 2027 and 30,000 a year from 52
    /// to 59, 250,000 in all.
    @Test func lockedMoneyTooSmallToBridgeIsNotABridgeFailure() async throws {
        func failure(fund: Decimal) async throws -> RunFailure? {
            let library = Sample.library(birth: "1976-01-01", on: "2025-12-31", [
                SampleAccount(id: "broker", balance: 50_000),
                SampleAccount(id: "fund", kind: .pensionFund, balance: fund, availableFromAge: 60),
            ])
            let plan = Sample.plan(retire: .age(49), endAge: 70, retired: "30000", equityReturn: "0")
            return try await Sample.run(plan, library).expectedPath.failure
        }
        #expect(try await failure(fund: 240_000) == RunFailure(year: 2027, age: 51, reason: .depleted))
        let bridged = try #require(try await failure(fund: 250_000))
        #expect(bridged.reason == .locked(LockedMoney(name: "fund", accessibleFromAge: 60)))
    }

    /// Locked money opens on the birthday at its age, as a pension starts
    /// on one: what the year needs before it, by its days, has to come
    /// from the money open until then.
    @Test func lockedMoneyOpensOnTheBirthdayAtItsAge() async throws {
        // Born on 2 July 1976: 60 on 2 July 2036, with half of 2036 (183 of 366 days) still to come.
        let library = Sample.library(birth: "1976-07-02", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 100_000),
            SampleAccount(id: "fund", kind: .pensionFund, balance: 50_000, availableFromAge: 60),
        ])
        func run(spending: String) async throws -> PlanResult {
            try await Sample.run(Sample.plan(retire: .age(49), endAge: 70, retired: spending, equityReturn: "0"),
                                 library)
        }
        // 9,500 a year leaves 5,000 after 2035: the 4,750 before the birthday comes from it, the 4,750
        // after it from the 250 left and the fund.
        let bridged = try await run(spending: "9500")
        #expect(bridged.markers.first { $0.kind == .accessible }?.year == 2036)
        #expect(close(bridged.expectedValue(in: 2035), 5_000 + 50_000))
        #expect(close(bridged.expectedValue(in: 2036), 45_500))
        #expect(bridged.expectedPath.failure == RunFailure(year: 2041, age: 65, reason: .depleted))

        // 9,600 a year leaves 4,000, 800 short of the 4,800 before the birthday: the fund is still locked.
        let short = try await run(spending: "9600")
        #expect(short.expectedPath.failure
            == RunFailure(year: 2036, age: 60, reason: .locked(LockedMoney(name: "fund", accessibleFromAge: 60))))
    }

    /// The wealth tax counts money that opens during a year for the part
    /// of the year after its birthday.
    @Test func moneyOpeningDuringAYearIsWealthTaxedForItsPart() async throws {
        let library = Sample.library(birth: "1976-07-02", on: "2035-12-31", [
            SampleAccount(id: "broker", balance: 100_000),
            SampleAccount(id: "fund", kind: .pensionFund, balance: 50_000, availableFromAge: 60),
        ])
        let plan = Sample.plan(retire: .age(59), endAge: 70, retired: "0", equityReturn: "0", wealthRate: "0.01")
        let result = try await Sample.run(plan, library)
        // 2036: 1% of 100,000 and of half the fund. 2037: 1% of all that's left.
        #expect(close(result.expectedYear(2036)?.wealthTax, 1_250))
        #expect(close(result.expectedYear(2037)?.wealthTax, 1_487.5))
    }

    /// A spending phase starts on the birthday at its age: the year it
    /// starts in spends at the old factor before it and the new one after.
    @Test func aSpendingPhaseStartsOnTheBirthday() async throws {
        let library = Sample.library(birth: "1976-07-02", on: "2034-12-31",
                                     [SampleAccount(id: "broker", balance: 100_000)])
        var plan = Sample.plan(retire: .age(58), endAge: 70, retired: "10000", equityReturn: "0")
        plan.spending.phases = [SpendingPhase(fromAge: 60, factor: d("0.5"))]
        let result = try await Sample.run(plan, library)
        #expect(close(result.expectedYear(2035)?.spending, 10_000))
        // 2036: 183 of its 366 days at 10,000 a year, 183 at 5,000.
        #expect(close(result.expectedYear(2036)?.spending, 7_500))
        #expect(close(result.expectedYear(2037)?.spending, 5_000))
    }

    @Test func pensionsReplaceWithdrawals() async throws {
        let plan = Sample.plan(
            retire: .age(59), endAge: 70, retired: "20000", equityReturn: "0",
            pensions: [PlanPension(name: "Old job", fromAge: 62, perYear: d("12000")),
                       PlanPension(name: "State pension", fromAge: 67, perYear: d("15400"))])
        let library = Sample.library(birth: "1966-01-01", on: "2025-12-31",
                                     [SampleAccount(id: "broker", balance: 1_000_000)])
        let result = try await Sample.run(plan, library)

        // 2026–2027: 20,000 a year; from 2028 (62) the first pension pays 12,000.
        #expect(close(result.expectedValue(in: 2027), 960_000))
        #expect(close(result.expectedValue(in: 2028), 952_000))
        let year2028 = try #require(result.expectedYear(2028))
        #expect(year2028.income.contains(IncomeItem(kind: .pension, id: "pension-0", label: "Old job", amount: 12_000)))
        let starts = result.markers.filter { $0.kind == .pensionStart }
        #expect(starts.map(\.label) == ["Old job", "State pension"])
        #expect(starts.map(\.age) == [62, 67])
        // From 67 the pensions (27,400) exceed spending, and the surplus is invested.
        #expect(close(result.expectedYear(2033)?.savings, 7_400))
    }

    @Test func aPensionPaysFromTheBirthday() async throws {
        let library = Sample.library(birth: "1966-07-01", on: "2025-12-31",
                                     [SampleAccount(id: "broker", balance: 1_000_000)])
        let plan = Sample.plan(retire: .age(59), endAge: 70, retired: "20000", equityReturn: "0",
                               pensions: [PlanPension(fromAge: 62, perYear: d("12000"))])
        let result = try await Sample.run(plan, library)

        // 62 on 1 July 2028: 184 of 366 days.
        let paid = try #require(result.expectedYear(2028)?.income.first { $0.kind == .pension })
        #expect(close(paid.amount, 12_000 * 184 / 366))
        #expect(paid.label == "Pension")
    }

    /// Other income pays from its age, or from retirement, to the day before
    /// the age it stops at, retired or not.
    @Test func otherIncomePaysOverItsAges() async throws {
        let plan = Sample.plan(
            retire: .age(59), endAge: 70, retired: "20000", equityReturn: "0",
            income: [PlanIncome(name: "Rent", from: .age(61), untilAge: 63, perYear: d("6000")),
                     PlanIncome(name: "Part-time", from: .retirement, untilAge: 61, perYear: d("10000"))])
        // 59 on 1 January 2025: retired from the start, 31 December 2025.
        let library = Sample.library(birth: "1966-01-01", on: "2025-12-31",
                                     [SampleAccount(id: "broker", balance: 1_000_000)])
        let result = try await Sample.run(plan, library)

        // 2026 (60): part-time only. 2027–2028 (61, 62): rent only. 2029: neither.
        let other = { (year: Int) in result.expectedYear(year)?.income.filter { $0.kind == .other } ?? [] }
        #expect(other(2026) == [IncomeItem(kind: .other, id: "income-1", label: "Part-time", amount: 10_000)])
        #expect(other(2027) == [IncomeItem(kind: .other, id: "income-0", label: "Rent", amount: 6_000)])
        #expect(other(2028).map(\.label) == ["Rent"])
        #expect(other(2029).isEmpty)
        #expect(close(result.expectedValue(in: 2026), 990_000))
        #expect(close(result.expectedValue(in: 2027), 976_000))
    }

    @Test func eventsHappenInTheirYear() async throws {
        let plan = Sample.plan(
            retire: .age(59), endAge: 64, retired: "10000", equityReturn: "0",
            events: [
                PlanEvent(name: "Gift", timing: .age(61), amount: d("50000")),
                PlanEvent(name: "Roof", timing: .year(2029), amount: d("-20000")),
                PlanEvent(name: "Maybe", timing: .year(2030), amount: d("1000"), probability: d("0.8")),
                PlanEvent(name: "Unlikely", timing: .year(2030), amount: d("5000"), probability: d("0.2")),
            ])
        let result = try await Sample.run(plan, retiree)

        // 2027: +50,000. 2029: −20,000. 2030: +1,000 (the 20% event is left out of the deterministic run).
        #expect(close(result.expectedValue(in: 2026), 90_000))
        #expect(close(result.expectedValue(in: 2027), 130_000))
        #expect(close(result.expectedValue(in: 2028), 120_000))
        #expect(close(result.expectedValue(in: 2029), 90_000))
        #expect(close(result.expectedValue(in: 2030), 81_000))
        let year2027 = try #require(result.expectedYear(2027))
        #expect(year2027.income.contains { $0.kind == .windfall && $0.label == "Gift" && $0.amount == 50_000 })
        #expect(year2027.totalTax == 0)
        #expect(close(result.expectedYear(2029)?.expenses, 20_000))
        #expect(result.markers.filter { $0.kind == .windfall }.map(\.label) == ["Gift", "Maybe", "Unlikely"])
        #expect(result.markers.filter { $0.kind == .expense }.map(\.label) == ["Roof"])

        // Each run draws the uncertain events: about 80% and 20% of runs get them.
        let ends = try #require(result.fan.last)
        #expect(ends.p10 < ends.p90)
    }

    @Test func contributionsGoIntoTheirAccount() async throws {
        let library = Sample.library(birth: "1986-01-01", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 0),
            SampleAccount(id: "fund", kind: .pensionFund, balance: 10_000, availableFromAge: 60),
        ])
        let plan = Sample.plan(retire: .age(45), endAge: 55, working: "40000", retired: "10000", equityReturn: "0",
                               work: [Sample.work(from: "2026-01-01", net: "60000")],
                               contributions: [PlanContribution(account: "fund", perYear: d("5000"))])
        let result = try await Sample.run(plan, library)

        // Five years of 5,000 into the fund, 15,000 a year into the money you can draw.
        #expect(close(result.expectedValue(in: 2030), 10_000 + 5 * 20_000))
        #expect(close(result.expectedPath.years[0].savings, 20_000))
        // Retired at 45 with the fund locked past the plan's end, the 75,000 runs out at 52.
        #expect(result.expectedPath.failure == RunFailure(year: 2038, age: 52, reason: .depleted))
    }

    @Test func aOneOffContributionIsPaidInItsYear() async throws {
        let library = Sample.library(birth: "1986-01-01", on: "2025-12-31", [
            SampleAccount(id: "broker", balance: 100_000),
            SampleAccount(id: "fund", kind: .pensionFund, balance: 0, availableFromAge: 60),
        ])
        let plan = Sample.plan(retire: .age(45), endAge: 55, retired: "0", equityReturn: "0",
                               contributions: [PlanContribution(account: "fund", amount: d("20000"), year: 2027)])
        let result = try await Sample.run(plan, library)

        // The total doesn't change: 20,000 moves from the broker into the fund in 2027.
        #expect(close(result.expectedValue(in: 2027), 100_000))
        #expect(close(result.expectedYear(2027)?.savings, 0))

        // Without a year, it's paid in the plan's first year: 2026, after a check-in on 31 December.
        var first = plan
        first.contributions[0].year = nil
        let sold = try await Sample.run(first, library).expectedYear(2026)?.income.first { $0.kind == .withdrawal }
        #expect(close(sold?.amount, 20_000))
    }
}
