import Foundation
import Model
import Planner
import Testing
import Tracker
@testable import CanIRetireYet

/// The new design's Budget (UI.md, "The Budget screen"): its words, and the
/// months, years and budgets ``BudgetStore`` gives it.
@MainActor
struct BudgetScreenTests {
    private let english = Locale(identifier: "en_US")

    private static func month(_ month: YearMonth, cameIn: Decimal = 0, spent: Decimal = 0) -> BudgetMonth {
        var empty = Valuator(library: Library()).budgetMonth(month, in: Library())
        empty.recordedIn = cameIn
        empty.recordedSpent = spent
        return empty
    }

    @Test func theDayYouCanStop() {
        #expect(BudgetScreenWords.stop(StopDayShown(day: .monday("2044-03-21")), locale: english)
            == "You can stop on Mar 21, 2044")
        #expect(BudgetScreenWords.stop(StopDayShown(day: .now), locale: english) == "You can stop today")
        #expect(BudgetScreenWords.stop(StopDayShown(day: .never), locale: english) == "No date yet")
        #expect(BudgetScreenWords.stop(StopDayShown(age: 55), locale: english) == "You can stop at 55")
        #expect(BudgetScreenWords.stop(StopDayShown(isWorking: true), locale: english) == nil)
    }

    @Test func aYearAndWhatWasKept() {
        let year = BudgetYear(year: 2026, months: [Self.month("2026-01", cameIn: 4000, spent: 3000),
                                                   Self.month("2026-02", cameIn: 4000, spent: 2920)])
        #expect(BudgetScreenWords.title(of: year) == "2026 so far")
        #expect(BudgetScreenWords.share(year, locale: english) == "26% of what came in")
        let short = BudgetYear(year: 2025, months: [Self.month("2025-12", cameIn: 1000, spent: 1100)])
        #expect(BudgetScreenWords.title(of: short) == "2025")
        #expect(BudgetScreenWords.share(short, locale: english) == "10% more went out than came in")
        let hardly = BudgetYear(year: 2025, months: [Self.month("2025-12", cameIn: 10_000, spent: 10_030)])
        #expect(BudgetScreenWords.share(hardly, locale: english) == "Less than 1% more went out than came in")
        let even = BudgetYear(year: 2025, months: [Self.month("2025-12", cameIn: 1000, spent: 1000)])
        #expect(BudgetScreenWords.share(even, locale: english) == "0% of what came in")
        #expect(BudgetScreenWords.keptLabel(short.kept) == "More out than in")
        #expect(BudgetScreenWords.keptLabel(year.kept) == "Kept")
        #expect(BudgetScreenWords.share(BudgetYear(year: 2025, months: []), locale: english) == nil)
        #expect(BudgetScreenWords.letter("2026-11", locale: english) == "N")
    }

    @Test func theBudgetsWords() {
        #expect(BudgetScreenWords.spoken(BudgetUse(spent: 565, budget: 520), currency: "USD", locale: english)
            == "of $520, $45 over")
        #expect(BudgetScreenWords.heading(keepsBudget: false, isLatest: false) == "Against today’s budget")
        #expect(BudgetScreenWords.heading(keepsBudget: true, isLatest: false) == "Against your budget")
        #expect(BudgetScreenWords.others([]) == nil)
        #expect(BudgetScreenWords.others(["Health"])
            == "Everything else has Health in it, which has no budget of its own.")
        #expect(BudgetScreenWords.others(["Health", "Gifts"])
            == "Everything else has Health and Gifts in it, which have no budgets of their own.")
    }

    @Test func whatAMonthLeavesOut() {
        var month = Self.month("2026-11", cameIn: 1)
        func notes() -> [String] {
            BudgetScreenWords.notes(month, locale: english) { $0.rawValue.capitalized }.map(\.text)
        }
        #expect(notes().isEmpty)
        #expect(BudgetScreenWords.note(BudgetYear(year: 2026, months: [month]), locale: english) == nil)
        month.cardsWaiting = ["visa"]
        month.unrecorded = ["conto", "joint"]
        month.oneOffs = 20_000
        month.currency = "USD"
        #expect(notes() == [
            "What you bought with Visa comes with the next statement, so it’s missing here.",
            "The balances of Conto and Joint changed, and nothing says why.",
            "$20,000 came in as a one-off. It isn’t counted as income or as kept.",
        ])
        #expect(BudgetScreenWords.note(BudgetYear(year: 2026, months: [month]), locale: english)?.text
            == "Something is missing in November. Open the month to see what.")
    }

    /// The example library: September 2026 was closed with a budget.
    @Test func theStoresYearsHaveTheirMonths() throws {
        let model = AppModel.preview(defaults: "budget-screen-tests")
        let budgets = model.budgets
        let latest = budgets.latestMonth
        #expect(budgets.monthRange.upperBound == latest)
        let year = try #require(budgets.years.last)
        #expect(year.year == latest.year && year.months.last == budgets.month(latest))
        #expect(budgets.months(3, through: latest).map(\.month)
            == [latest.adding(months: -2), latest.adding(months: -1), latest])
    }

    /// Rent is part of Home's lines. Once the plan's budget for Home isn't
    /// the one the month closed with, its categories show none.
    @Test func aClosedMonthsCategoriesHaveBudgetsWhileThePlanIsTheSame() throws {
        let model = AppModel.preview(defaults: "budget-screen-tests")
        let budgets = model.budgets
        var plan = try #require(model.library.mainPlan)
        #expect(budgets.keepsBudget("2026-09") && !budgets.keepsBudget("2026-08"))
        let month = budgets.month("2026-09")
        func rent() -> Decimal? {
            budgets.parts(of: "home", in: month, plan: plan).first { $0.category == "rent" }?.use.budget
        }
        #expect(rent() == 700)
        plan.spending.setAmount(12_000, of: "home", .working)
        #expect(rent() ?? 0 == 0)
        #expect(budgets.budget(for: "2026-09", plan: plan)?.amounts["home"] == 900)
    }
}
