import Foundation
@testable import RetireCLI
import Testing
import TestSupport

/// `retire plan date`: what stopping on a picked day takes.
struct PlanDateTests {
    @Test func printsWhatADayTakes() async throws {
        let library = try TemporaryFolder.exampleLibrary()
        let run = await retire(["plan", "date", "50", "--library", library.path])
        #expect(run.status == 0, "\(run.all)")
        #expect(run.output.contains("Stopping on 2038-04-12 works in "))
        #expect(run.output.contains("  Spend ") && run.output.contains("EUR a month less, for good"))
        #expect(run.output.contains("  Bring in ") && run.output.contains("EUR more today"))

        let later = await retire(["plan", "date", "2060-01-05", "--library", library.path, "--json"])
        let json = try parseJSON(later.output)
        #expect(json["works"] as? Bool == true && json["spendMore"] is String && json["spendLess"] == nil)
    }

    @Test func refusesADayThePlanDoesNotHave() async throws {
        let library = try TemporaryFolder.exampleLibrary()
        for (day, words) in [("soon", "neither an age nor a date"), ("200", "isn't an age"),
                             ("2020-01-01", "The plan starts on"), ("2100-01-01", "The plan ends in")] {
            let run = await retire(["plan", "date", day, "--library", library.path])
            #expect(run.status != 0 && run.all.contains(words), "\(day): \(run.all)")
        }
    }
}
