import Foundation
import Model
import Observation
import Planner
import Synchronization
import Testing
@testable import CanIRetireYet

/// What the plan's runs tell the views.
@MainActor
struct PlanStoreTests {
    /// An engine whose runs report nothing and end when ``gate`` opens.
    private struct GatedEngine: PlanEngine {
        var version: String { "gated" }
        let gate: AsyncStream<Void>

        func run(_ request: PlanRunRequest, progress: PlanProgressHandler?) async throws -> PlanResults {
            for await _ in gate {}
            return try await PreviewPlanEngine(delay: .zero).run(request, progress: nil)
        }
    }

    /// The spinner beside *What if* goes once the levers' run ends.
    @Test func theEndOfAWhatIfsRunRedrawsItsViews() async throws {
        let (gate, opening) = AsyncStream<Void>.makeStream()
        let plans = AppModel.preview(planEngine: GatedEngine(gate: gate)).plans
        plans.setWhatIf(PlanWhatIf(retirementAge: 57), for: "base")
        let run = Task { await plans.run("base", .whatIf) }
        let deadline = Date().addingTimeInterval(5)
        while !plans.isRunning("base", .whatIf), Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(plans.isRunning("base", .whatIf))

        let isTold = Mutex(false)
        withObservationTracking {
            _ = plans.isRunning("base", .whatIf)
        } onChange: {
            isTold.withLock { $0 = true }
        }
        opening.finish()
        _ = await run.value
        #expect(!plans.isRunning("base", .whatIf))
        #expect(isTold.withLock { $0 })
    }
}
