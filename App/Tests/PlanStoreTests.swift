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

    /// The spinner on Ahead goes once the run of what's tried ends.
    @Test func theEndOfATriedPlansRunRedrawsItsViews() async throws {
        let (gate, opening) = AsyncStream<Void>.makeStream()
        let model = AppModel.preview(planEngine: GatedEngine(gate: gate))
        let plans = model.plans
        var tried = try #require(model.library.library.plans["base"])
        tried.retirement.age = .age(57)
        plans.setTried(tried)
        let run = Task { await plans.run("base", .tried) }
        let deadline = Date().addingTimeInterval(5)
        while !plans.isRunning("base", .tried), Date() < deadline { try await Task.sleep(for: .milliseconds(10)) }
        try #require(plans.isRunning("base", .tried))

        let isTold = Mutex(false)
        withObservationTracking {
            _ = plans.isRunning("base", .tried)
        } onChange: {
            isTold.withLock { $0 = true }
        }
        opening.finish()
        _ = await run.value
        #expect(!plans.isRunning("base", .tried))
        #expect(isTold.withLock { $0 })
    }
}
