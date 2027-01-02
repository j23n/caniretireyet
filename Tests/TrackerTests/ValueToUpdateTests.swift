import Model
import Testing
import Tracker

struct ValueToUpdateTests {
    @Test func aNewValueIsBetweenCheckInsAfterTheFirst() {
        var library = Library(accounts: [Account(id: "savings", name: "Savings", kind: .savings, currency: .eur, opened: "2020-01-01")])
        // Without a check-in yet, it's the first.
        #expect(!library.valueToUpdate(of: "savings", on: "2026-11-30").betweenCheckIns)
        library.upsert(Valuation(account: "savings", date: "2026-11-30", balance: 3000, moneyIn: 0, moneyOut: 0))
        library.upsert(library.valueToUpdate(of: "savings", on: "2026-12-26"))
        #expect(library.valuations(for: "savings").last?.date == "2026-12-26")
        #expect(library.latestCheckInDate == "2026-11-30")
        // A check-in's value stays one.
        #expect(library.valueToUpdate(of: "savings", on: "2026-11-30").betweenCheckIns == false)
    }
}
