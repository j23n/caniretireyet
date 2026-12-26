import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// Giving pay a job (UI.md, "Giving pay a job"), on the US example library.
@MainActor
struct PayJobsTests {
    private static let locale = Locale(identifier: "en_US")

    private func model(started: Bool = true) throws -> AppModel {
        let model = AppModel.preview(PreviewLibrary.us, defaults: "pay-jobs-tests")
        if started { try model.budgets.startPayJobs() }
        return model
    }

    private func words(_ model: AppModel) -> PayJobWords {
        PayJobWords(library: model.library, budgets: model.budgets, locale: Self.locale)
    }

    private func toDo(_ model: AppModel) -> [TodayAttentionItem] {
        ToDo(on: .today(), library: model.library, checkIn: model.checkIn, plans: model.plans, budgets: model.budgets,
             sync: model.encryptedSync, preferences: model.preferences, locale: Self.locale).items
    }

    @Test func itsOffUntilItsTurnedOn() throws {
        let model = try model(started: false)
        #expect(model.budgets.payPlan == nil)
        #expect(!toDo(model).contains { $0.target == .giveJobs })
        #expect(model.budgets.payJobsStart?.jobs.since == "2026-11")
        #expect(model.library.settings.payJobs == nil)
    }

    @Test func novembersPayWaitsAndThenDoesnt() throws {
        let model = try model()
        let plan = try #require(model.budgets.payPlan)
        #expect(plan.payMonth == "2026-11" && plan.isWaiting)
        let item = try #require(toDo(model).first { $0.target == .giveJobs })
        #expect(item.title == "November’s pay is in" || item.title == "November 2026’s pay is in")
        #expect(item.amounts?.text == "$6,100 to give a job")
        let draft = try #require(JobsDraft(plan))
        #expect(words(model).amount(draft.open) == "$638")
        try model.budgets.give(draft.amounts, in: draft.month)
        #expect(!toDo(model).contains { $0.target == .giveJobs })
        // The budget and the plan are as they were.
        #expect(model.library.library.plans == PreviewLibrary.us.plans)
        try model.budgets.stopPayJobs()
        #expect(model.library.library == PreviewLibrary.us)
    }

    @Test func theRestGoesToOnePlace() throws {
        let model = try model()
        var draft = try #require(model.budgets.payPlan.flatMap(JobsDraft.init))
        #expect(draft.places == [.group("travel"), .account("brokerage"), .event("New car"), .cushion])
        draft.putRest(on: .event("New car"))
        #expect(draft.open == 0)
        draft.putRest(on: .cushion)
        #expect(draft.amounts[.cushion] == 0)
    }

    @Test func stepsGoToTheNextTen() throws {
        let model = try model()
        var draft = try #require(model.budgets.payPlan.flatMap(JobsDraft.init))
        draft.amounts[.group("groceries")] = 578
        draft.step(.group("groceries"), up: true, by: 10)
        #expect(draft.amounts[.group("groceries")] == 580)
        draft.step(.group("groceries"), up: true, by: 10)
        #expect(draft.amounts[.group("groceries")] == 590)
        draft.amounts[.group("groceries")] = 578
        draft.step(.group("groceries"), up: false, by: 10)
        #expect(draft.amounts[.group("groceries")] == 570)
        draft.amounts[.group("groceries")] = 4
        draft.step(.group("groceries"), up: false, by: 10)
        #expect(draft.amounts[.group("groceries")] == 0)
    }

    /// What was moved from a job before the pay is given stays moved.
    @Test func stepsGoDownToWhatWasMoved() throws {
        let model = try model()
        try model.budgets.move(42, from: .cushion, to: .group("bills"))
        var draft = try #require(model.budgets.payPlan.flatMap(JobsDraft.init))
        #expect(draft.amounts[.cushion] == -42)
        draft.step(.cushion, up: true, by: 50)
        #expect(draft.amounts[.cushion] == 0)
        draft.step(.cushion, up: false, by: 50)
        #expect(draft.amounts[.cushion] == -42)
    }

    @Test func coveringTakesItFromWhatHasEnough() throws {
        let model = try model()
        let before = try #require(model.budgets.payPlan)
        let over = try #require(before.overspent.first)
        #expect(over.target == .group("bills"))
        let choices = MoneyMoveChoices.of(.cover(over.target), in: before)
        #expect(!choices.contains(over.target) && choices.last == .cushion)
        #expect(choices.allSatisfy { before.left($0) >= over.over })
        try model.budgets.move(over.over, from: .cushion, to: over.target)
        let after = try #require(model.budgets.payPlan)
        #expect(after.left(over.target) == 0)
        #expect(after.cushion == before.cushion - over.over)
        #expect(after.withoutJob == before.withoutJob)
        #expect(!MoneyMoveChoices.of(.take(.cushion), in: after).contains(.cushion))
    }

    /// Moving what's kept offers what's over first, and never all of it.
    @Test func movingStartsWithWhatsOver() throws {
        let model = try model()
        let plan = try #require(model.budgets.payPlan)
        let words = words(model)
        let move = MoneyMove.take(.cushion)
        #expect(MoneyMoveChoices.first(move, in: plan) == .group("bills"))
        #expect(words.amount(MoneyMoveChoices.amount(move, in: plan)) == "$42")
        // Pay that waits covers it before another category does.
        #expect(MoneyMoveChoices.first(.cover(.group("bills")), in: plan) == nil)
        #expect(words.standing(.group("bills"), in: plan).text == "$42 over")
        #expect(words.standing(.group("travel"), in: plan).text == "$1,250 saved up")
        #expect(words.standing(.account("brokerage"), in: plan).text == "Nothing yet")
        #expect(words.standing(.cushion, in: plan).text.hasSuffix(" kept"))
    }

    @Test func itsWords() throws {
        let model = try model()
        let words = words(model)
        let plan = try #require(model.budgets.payPlan)
        #expect(words.place(plan.balance) == "in Checking")
        #expect(words.asOf(plan.balance) == "as of Nov 30")
        let month = model.budgets.month("2026-11")
        #expect(words.cameIn(plan, month: month).text == "$6,100 came in, Nov 15 and Nov 30")
        func detail(_ target: JobTarget, giving: Decimal = 0) throws -> String? {
            words.detail(try #require(plan.jobs.first { $0.target == target }), giving: giving)?.text
        }
        #expect(try detail(.group("travel")) == "$1,250 of $2,000")
        #expect(try detail(.group("bills")) == "$42 over")
        #expect(try detail(.account("brokerage"), giving: 1_000) == "As every month")
        #expect(try detail(.account("brokerage"), giving: 900) == "Usually $1,000")
        #expect(try detail(.event("New car")) == "$32,000 in 2031")
    }
}
