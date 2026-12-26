import Foundation
import Model
import Testing

/// The fields that bringing an account up to date writes (docs/schema,
/// "Staleness" and "Check-ins"): read from JSON, and written back the same.
struct AccountUpdateFieldsTests {
    private func written(_ value: some Encodable) throws -> NSDictionary {
        try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(value)) as? NSDictionary)
    }

    private func object(_ json: String) throws -> NSDictionary {
        try #require(try JSONSerialization.jsonObject(with: Data(json.utf8)) as? NSDictionary)
    }

    @Test func anAccountKeepsWhatWasSaidOfIt() throws {
        let json = """
            { "id": "broker", "name": "Broker", "kind": "brokerage", "currency": "EUR", "opened": "2020-01-01",
              "valuation": "trades", "noTradesThrough": "2026-12-26", "asksAgain": "2027-01-26" }
            """
        let account = try JSONDecoder().decode(Account.self, from: Data(json.utf8))
        #expect(account.noTradesThrough == "2026-12-26")
        #expect(account.asksAgain == "2027-01-26")
        #expect(try written(account) == object(json))
    }

    @Test func aValueBetweenCheckInsSaysSo() throws {
        let json = """
            { "account": "savings", "date": "2026-12-26", "balance": "3000", "betweenCheckIns": true }
            """
        let value = try JSONDecoder().decode(Valuation.self, from: Data(json.utf8))
        #expect(value.betweenCheckIns)
        #expect(try written(value) == object(json))
    }

    @Test(arguments: ["", #", "betweenCheckIns": false"#])
    func aCheckInsValueWritesNoKey(_ key: String) throws {
        let json = #"{ "account": "savings", "date": "2026-12-31", "balance": "3000"\#(key) }"#
        let value = try JSONDecoder().decode(Valuation.self, from: Data(json.utf8))
        #expect(!value.betweenCheckIns)
        #expect(try written(value)["betweenCheckIns"] == nil)
    }
}
