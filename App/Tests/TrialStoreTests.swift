import Foundation
import Model
import Planner
import Testing
@testable import CanIRetireYet

/// The change being tried (UI.md, "Undo and Keep"): nothing is saved until
/// it's kept, and it follows the library.
@MainActor
struct TrialStoreTests {
    /// A store whose changes move the day by ten Mondays, at once.
    private func store() -> (TrialStore, LibraryStore) {
        let model = AppModel.preview()
        let trials = TrialStore(library: model.library, plans: model.plans, delay: .zero) { _, _, before, today in
            TrialEffect(before: before ?? .monday("2044-06-06"), after: .monday("2044-03-28"), start: today)
        }
        return (trials, model.library)
    }

    private func settle(_ trials: TrialStore) async throws {
        let deadline = Date().addingTimeInterval(5)
        while Date() < deadline {
            if case .found = trials.outcome { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("The effect wasn't found.")
    }

    @Test func aChangeIsntSavedUntilItsKept() async throws {
        let (trials, library) = store()
        let saved = try #require(library.library.plans["base"])
        trials.change("base") { $0.spending.add(-1_200) }
        try await settle(trials)
        #expect(trials.outcome.effect?.mondaysSooner == 10)
        #expect(library.library.plans["base"] == saved)
        #expect(trials.plan("base")?.spending.working == saved.spending.working - 1_200)
        #expect(trials.day(of: "base") != .monday("2044-03-28"))
        trials.keep()
        #expect(trials.trial == nil)
        // The day it showed stays until the plan is calculated again.
        #expect(trials.day(of: "base") == .monday("2044-03-28"))
        #expect(library.library.plans["base"]?.spending.working == saved.spending.working - 1_200)
    }

    @Test func undoAndChangingItBackEndIt() throws {
        let (trials, library) = store()
        let saved = try #require(library.library.plans["base"])
        trials.change("base") { $0.endAge = 90 }
        #expect(trials.trial != nil)
        trials.undo()
        #expect(trials.trial == nil && trials.plan("base") == saved)
        trials.change("base") { $0.endAge = 90 }
        trials.change("base") { $0.endAge = saved.endAge }
        #expect(trials.trial == nil)
        trials.change("nothing") { $0.endAge = 90 }
        #expect(trials.trial == nil)
    }

    @Test func itFollowsTheLibrary() throws {
        let (trials, library) = store()
        trials.change("base") { $0.endAge = 90 }
        var other = try #require(library.library.plans["base"])
        other.name = "Renamed"
        try library.save(other)
        trials.libraryChanged()
        #expect(trials.plan("base")?.name == "Renamed" && trials.plan("base")?.endAge == 90)
        #expect(trials.notice == nil)
        try library.deletePlan("base")
        trials.libraryChanged()
        #expect(trials.trial == nil && trials.notice != nil)
    }

    @Test func theLeversAndTheIdeasAddUp() throws {
        let (trials, library) = store()
        let saved = try #require(library.library.plans["base"])
        let spending = try #require(trials.levers("base")).value(.spending) + 100
        trials.move("base") { $0.setting(.spending, to: spending) }
        trials.move("base") { $0.toggling(.yearOff) }
        let levers = try #require(trials.levers("base"))
        #expect(levers.value(.spending) == spending)
        #expect(levers.triedIdeas.map(\.idea) == [.yearOff])
        #expect(levers.changes.count == 2)
        // Taking one back leaves the other.
        let first = try #require(levers.changes.first)
        trials.move("base") { $0.undoing(first) }
        #expect(trials.levers("base")?.changes == levers.changes.filter { $0 != first })
        let last = try #require(trials.levers("base")?.changes.first)
        trials.move("base") { $0.undoing(last) }
        #expect(trials.trial == nil && trials.plan("base") == saved)
    }

    @Test func keptAsANewPlanTheFirstStaysAsItWas() throws {
        let (trials, library) = store()
        let saved = try #require(library.library.plans["base"])
        #expect(try trials.keepAsNewPlan(named: "Nothing") == nil)
        trials.change("base") { $0.endAge = 90 }
        let id = try #require(try trials.keepAsNewPlan(named: "To 90"))
        #expect(trials.trial == nil && id != "base")
        #expect(library.library.plans["base"] == saved)
        #expect(library.library.plans[id]?.name == "To 90" && library.library.plans[id]?.endAge == 90)
    }

    /// The app's own store has the plan it tries run for Ahead's chart.
    @Test func thePlanStoreKnowsWhatsTried() throws {
        let model = AppModel.preview()
        model.trials.change("base") { $0.endAge = 90 }
        #expect(model.plans.tried("base")?.endAge == 90)
        model.trials.undo()
        #expect(model.plans.tried("base") == nil)
    }

    @Test func theBarsLinesInWords() {
        let english = Locale(identifier: "en_US")
        func lines(_ effect: TrialEffect) -> TrialWords.Lines {
            TrialWords.lines(effect, inMondays: false, birthDate: "1988-05-04", locale: english)
        }
        #expect(lines(TrialEffect(before: .monday("2040-02-13"), after: .monday("2040-11-12"), start: "2026-11-30"))
                == TrialWords.Lines(title: "9 months later", detail: "November 12, 2040, at 52"))
        #expect(lines(TrialEffect(before: .monday("2040-02-13"), after: .never, start: "2026-11-30"))
                == TrialWords.Lines(title: "No date works with this", detail: nil))
        let pick = StopChance(day: "2037-04-13", chance: 0.5, runsOutAt: nil)
        #expect(lines(TrialEffect(before: .monday("2040-02-13"), after: .monday("2040-02-13"), start: "2026-11-30",
                                  pick: pick))
                == TrialWords.Lines(title: "April 13, 2037, at 48", detail: "Works in 5 of 10 futures"))
        #expect(TrialWords.works(StopChance(day: "2037-04-13", chance: 0.379, runsOutAt: nil))
                == "Works in 37 of 100 futures")
    }

    @Test func theEffectInWords() {
        let english = Locale(identifier: "en_US")
        func words(_ before: StopDay, _ after: StopDay) -> String {
            TrialWords.text(TrialEffect(before: before, after: after, start: "2026-11-30"), locale: english)
        }
        #expect(words(.monday("2044-10-17"), .monday("2044-03-21")) == "30 Mondays sooner")
        #expect(words(.monday("2044-03-21"), .monday("2044-03-28")) == "1 Monday later")
        #expect(words(.monday("2044-03-21"), .monday("2044-03-21")) == "The date stays the same")
        #expect(words(.never, .monday("2044-03-21")) == "You could stop on Mar 21, 2044")
        #expect(words(.monday("2044-03-21"), .never) == "No date works with this")
        #expect(words(.never, .now) == "You could stop today")
    }
}
