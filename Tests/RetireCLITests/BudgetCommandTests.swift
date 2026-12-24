import Foundation
@testable import RetireCLI
import Testing
import TestSupport

/// `retire budget` against the example library, whose current account's
/// lines of September 2026 are sorted into categories (`BudgetMonthTests`
/// checks the counting).
struct BudgetCommandTests {
    @Test func printsTheMonth() async throws {
        let library = try TemporaryFolder.exampleLibrary()
        let run = await retire(["budget", "--month", "2026-09", "--library", library.path])
        #expect(run.status == 0, "\(run.all)")
        #expect(run.output.hasPrefix("2026-09, in EUR\n"))
        #expect(run.output.contains("Groceries"))
        #expect(run.output.contains("Moved 500.00 to conto-deposito."), "\(run.output)")
        #expect(!run.output.contains("Not sorted"))
        // The budget kept with the check-in that closed the month.
        #expect(run.output.contains("of 500.00"))
        #expect(run.output.contains("The budget had 1,000.00 for everything else."), "\(run.output)")

        let json = try parseJSON(await retire(["budget", "--month", "2026-09", "--library", library.path,
                                               "--json"]).output)
        #expect(json["cameIn"] as? String == "3400")
        #expect(json["wentOut"] as? String == "3204.65")
        #expect(json["kept"] as? String == "195.35")
        #expect(json["restBudget"] as? String == "1000")
        let groups = try #require(json["groups"] as? [[String: Any]])
        #expect(groups.first?["id"] as? String == "children")
    }

    @Test func refusesWhatIsntAMonth() async throws {
        let library = try TemporaryFolder.exampleLibrary()
        let run = await retire(["budget", "--month", "September", "--library", library.path])
        #expect(run.status != 0)
        #expect(run.all.contains("--month must be a month like 2026-11."))
    }
}
