import Foundation
import Model
import Testing
import TestSupport

/// What each month's pay is for, in `library.json` (``PayJobs``).
struct PayJobsTests {
    private static let jobs = PayJobs(
        since: "2026-11", start: JobAmounts([.group("groceries"): 450, .everythingElse: 200]),
        months: ["2026-11": JobAmounts([.group("groceries"): d("410.5"), .account("directa"): 800, .event("New car"): 200,
                                        .tax: 90, .cushion: 150]),
                 "2026-12": JobAmounts([.group("eating-out"): 29, .group("shopping"): -29])])

    @Test func itKeepsEveryAmount() throws {
        let settings = LibrarySettings(payJobs: Self.jobs)
        let read = try JSONDecoder().decode(LibrarySettings.self, from: JSONEncoder().encode(settings))
        #expect(read == settings)
        let json = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(settings))
        let months = json["payJobs"]?["months"]
        #expect(months?["2026-11"]?["groups"]?["groceries"] == .string("410.5"))
        #expect(months?["2026-11"]?["events"]?["New car"] == .string("200"))
        #expect(months?["2026-12"]?["groups"]?["shopping"] == .string("-29"))
        #expect(json["payJobs"]?["start"]?["rest"] == .string("200"))
    }

    @Test func aLibraryWithoutItHasItOff() throws {
        let json = Data(#"{"schemaVersion": 5, "baseCurrency": "EUR"}"#.utf8)
        #expect(try JSONDecoder().decode(LibrarySettings.self, from: json).payJobs == nil)
    }

    @Test func amountsOfZeroArentKept() {
        var amounts = JobAmounts([.tax: 0, .cushion: 5])
        #expect(amounts.amounts.count == 1)
        amounts[.cushion] = 0
        #expect(amounts.isEmpty)
        var jobs = PayJobs(since: "2026-11")
        jobs["2026-11"] = JobAmounts()
        #expect(jobs.months.isEmpty)
    }

    @Test func movingMoneyKeepsWhatAMonthGave() {
        var jobs = Self.jobs
        jobs.move(100, from: .cushion, to: .group("groceries"), in: "2026-11")
        #expect(jobs["2026-11"][.group("groceries")] == d("510.5"))
        #expect(jobs["2026-11"][.cushion] == 50)
        #expect(jobs["2026-11"].total == Self.jobs["2026-11"].total)
        // Back again, nothing is left of it.
        jobs.move(29, from: .group("eating-out"), to: .group("shopping"), in: "2026-12")
        #expect(jobs.months["2026-12"] == nil)
    }
}
