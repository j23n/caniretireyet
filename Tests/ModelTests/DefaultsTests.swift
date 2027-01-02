import Foundation
import Model
import Testing

struct AccountDefaultsTests {
    private func account(_ kind: AccountKind) -> Account {
        Account(id: "a", name: "A", kind: kind, currency: .eur, opened: "2024-01-01")
    }

    @Test func openBetweenOpenedAndClosedInclusive() {
        var bank = account(.cash)
        bank.closed = "2025-11-15"
        #expect(!bank.isOpen(on: "2023-12-31"))
        #expect(bank.isOpen(on: "2024-01-01"))
        #expect(bank.isOpen(on: "2025-11-15"))
        #expect(!bank.isOpen(on: "2025-11-16"))
        #expect(bank.isClosed)
    }

    /// Current accounts, credit cards and wallets are spending accounts unless the file says
    /// otherwise, and nothing else is.
    @Test func everydayAccountsAreSpendingAccounts() {
        for kind in AccountKind.knownValues {
            var account = account(kind)
            let expected = [.cash, .creditCard, .wallet].contains(kind)
            #expect(account.isSpendingAccount == expected, "\(kind)")
            account.includeIn = IncludeIn(netWorth: false, plan: false)
            #expect(account.isSpendingAccount == expected, "\(kind)")
            account.includeIn = IncludeIn(spending: !expected)
            #expect(account.isSpendingAccount == !expected, "\(kind)")
            #expect(account.includedInNetWorth == kind.isIncludedByDefault)
        }
    }

    /// The file says so only when it isn't the kind's default.
    @Test func switchingWhetherItsASpendingAccount() {
        var savings = account(.savings)
        savings.setSpendingAccount(true)
        #expect(savings.isSpendingAccount && savings.includeIn == IncludeIn(spending: true))
        savings.setSpendingAccount(false)
        #expect(!savings.isSpendingAccount && savings.includeIn == nil)
        var cash = account(.cash)
        cash.includeIn = IncludeIn(plan: false)
        cash.setSpendingAccount(false)
        #expect(cash.includeIn == IncludeIn(plan: false, spending: false))
        cash.setSpendingAccount(true)
        #expect(cash.includeIn == IncludeIn(plan: false))
    }

    /// Values come from imports unless the file says `typed`, and every
    /// balance account takes it but current accounts, credit cards and tax
    /// pots.
    @Test func typedValuesForBalanceAccountsButCurrentCardsAndTaxPots() {
        let importOnly: [AccountKind] = [.cash, .creditCard, .taxPot]
        for kind in AccountKind.knownValues {
            var typed = account(kind)
            typed.valuation = .balance
            typed.values = .typed
            #expect(account(kind).effectiveValues == .imported)
            #expect(!account(kind).acceptsTypedValues)
            #expect(typed.offersTypedValues == !importOnly.contains(kind), "\(kind)")
            #expect(typed.acceptsTypedValues == !importOnly.contains(kind), "\(kind)")
            let countsInTrends = kind == .savings || kind.isInvestment
            #expect(typed.typedValuesCountInTrends == countsInTrends, "\(kind)")
            var outOfNetWorth = typed
            outOfNetWorth.includeIn = IncludeIn(netWorth: false)
            #expect(!outOfNetWorth.typedValuesCountInTrends, "\(kind)")
        }
        // A kind this version doesn't know stays import-only.
        var unknown = account(AccountKind(rawValue: "boat"))
        unknown.values = .typed
        #expect(!unknown.acceptsTypedValues)
        // An eligible kind that records trades doesn't take them.
        var trades = account(.brokerage)
        trades.values = .typed
        #expect(!trades.offersTypedValues)
        #expect(!trades.acceptsTypedValues)
        // Switched back, the values are imported again.
        var pension = account(.pensionFund)
        pension.values = .imported
        #expect(!pension.acceptsTypedValues)
    }

    /// A starting estimate takes typed values, whatever its kind, until it's
    /// closed.
    @Test func openStartingEstimatesTakeTypedValues() {
        var estimate = account(.savings)
        estimate.tags = [Account.startingEstimateTag]
        #expect(estimate.isStartingEstimate)
        #expect(estimate.acceptsTypedValues)
        var typed = estimate
        typed.values = .typed
        #expect(!typed.typedValuesCountInTrends)
        estimate.closed = "2025-01-31"
        #expect(!estimate.acceptsTypedValues)
    }

    @Test func valuesRoundTripAndStayOutWhenUnset() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = #"{"currency":"EUR","id":"a","kind":"property","name":"A","opened":"2024-01-01","values":"typed"}"#
        let decoded = try JSONDecoder().decode(Account.self, from: Data(json.utf8))
        #expect(decoded.values == .typed)
        #expect(String(decoding: try encoder.encode(decoded), as: UTF8.self) == json)
        let plain = String(decoding: try encoder.encode(account(.property)), as: UTF8.self)
        #expect(!plain.contains("values"))
        let newer = #"{"currency":"EUR","id":"a","kind":"property","name":"A","opened":"2024-01-01","values":"synced"}"#
        let unknown = try JSONDecoder().decode(Account.self, from: Data(newer.utf8))
        #expect(unknown.values?.rawValue == "synced")
        #expect(!unknown.acceptsTypedValues)
    }

    /// A withdrawal tax rate is read from a string or a number, written as a
    /// string, and left out when it isn't set.
    @Test func withdrawalTaxRateRoundTrips() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let json = #"{"currency":"USD","id":"a","kind":"pensionFund","name":"A","opened":"2024-01-01","withdrawalTaxRate":"0.25"}"#
        let decoded = try JSONDecoder().decode(Account.self, from: Data(json.utf8))
        #expect(decoded.withdrawalTaxRate == Decimal(string: "0.25"))
        #expect(String(decoding: try encoder.encode(decoded), as: UTF8.self) == json)
        let number = #"{"currency":"USD","id":"a","kind":"pensionFund","name":"A","opened":"2024-01-01","withdrawalTaxRate":0}"#
        #expect(try JSONDecoder().decode(Account.self, from: Data(number.utf8)).withdrawalTaxRate == 0)
        let plain = String(decoding: try encoder.encode(account(.pensionFund)), as: UTF8.self)
        #expect(!plain.contains("withdrawalTaxRate"))
        #expect(account(.pensionFund).withdrawalTaxRate == nil)
    }

    /// What a value typed by hand records besides its balance, after an
    /// account's first: savings what came in, went out and the interest,
    /// investments and pensions what was added, belongings and debts
    /// nothing. An imported value lacks nothing.
    @Test func whatATypedValueRecordsBesidesItsBalance() {
        var savings = account(.savings)
        savings.values = .typed
        #expect(savings.typedValuesRecordMoneyInOut)
        #expect(!savings.typedValuesRecordSaved)
        var value = Valuation(account: "a", date: "2026-10-31", balance: 1000, source: .manual)
        #expect(savings.typedValueLacksWhatMoved(value))
        value.moneyIn = 0
        value.moneyOut = 0
        #expect(savings.typedValueLacksWhatMoved(value))
        value.interest = 0
        #expect(!savings.typedValueLacksWhatMoved(value))
        #expect(!savings.typedValueLacksWhatMoved(Valuation(account: "a", date: "2026-10-31", balance: 1,
                                                            source: .import)))

        var brokerage = account(.brokerage)
        brokerage.valuation = .balance
        #expect(!brokerage.typedValuesRecordMoneyInOut)
        #expect(brokerage.typedValueLacksWhatMoved(Valuation(account: "a", date: "2026-10-31", balance: 1,
                                                             source: .manual)))
        #expect(!brokerage.typedValueLacksWhatMoved(Valuation(account: "a", date: "2026-10-31", balance: 1,
                                                              saved: 0, source: .manual)))
        for kind in [AccountKind.belongings, .loan, .mortgage] {
            #expect(!account(kind).typedValueLacksWhatMoved(Valuation(account: "a", date: "2026-10-31",
                                                                       balance: 1, source: .manual)), "\(kind)")
        }
    }

    /// Typed savings turn Trends off only while a value after their first
    /// lacks what moved; the first value records a balance only.
    @Test func aTypedValueWithoutWhatMovedTurnsTrendsOff() {
        var savings = account(.savings)
        savings.values = .typed
        var library = Library(accounts: [savings])
        library.upsert(Valuation(account: "a", date: "2026-09-30", balance: 1000, source: .manual))
        #expect(library.accountsTurningOffTrends.isEmpty)
        library.upsert(Valuation(account: "a", date: "2026-10-31", balance: 1100, moneyIn: 100, moneyOut: 0,
                                 interest: 0, source: .manual))
        #expect(library.accountsTurningOffTrends.isEmpty)
        library.upsert(Valuation(account: "a", date: "2026-11-30", balance: 1200, source: .manual))
        #expect(library.accountsTurningOffTrends.map(\.id) == ["a"])
        // Out of net worth, it isn't counted there.
        library.accounts["a"]?.includeIn = IncludeIn(netWorth: false)
        #expect(library.accountsTurningOffTrends.isEmpty)
    }
}

/// What an instrument of each kind usually is: what the importer proposes
/// and the instrument form starts with.
struct InstrumentKindDefaultsTests {
    /// A precious metal is gold unless its name says another metal; an
    /// exchange-traded commodity only when its name says gold.
    @Test func metalsAndCommoditiesByName() {
        #expect(InstrumentKind.metal.usualAssetClass(name: "") == .gold)
        #expect(InstrumentKind.metal.usualAssetClass(name: "Lingotto 100g") == .gold)
        #expect(InstrumentKind.metal.usualAssetClass(name: "Krugerrand (gold)") == .gold)
        #expect(InstrumentKind.metal.usualAssetClass(name: "Argento 1kg") == .other)
        #expect(InstrumentKind.metal.usualAssetClass(name: "Silver-Philharmoniker") == .other)
        #expect(InstrumentKind.etc.usualAssetClass(name: "Xetra-Gold") == .gold)
        #expect(InstrumentKind.etc.usualAssetClass(name: "WisdomTree Brent Crude Oil") == .other)
        #expect(InstrumentKind.etc.usualAssetClass(name: "") == .other)
    }
}

struct PlanDefaultsTests {
    private let minimal = #"{"id":"p","name":"P","retirement":{"age":"earliest"},"spending":{"retired":"30000","working":"35000"}}"#

    @Test func correlationsOfAMinimalPlan() throws {
        let plan = try JSONDecoder().decode(PlanDocument.self, from: Data(minimal.utf8))
        #expect(plan.assumptions.returnAssumption(for: .realEstate) == nil)
        #expect(plan.assumptions.correlation(.bonds, .equity) == plan.assumptions.correlation(.equity, .bonds))
        #expect(plan.assumptions.correlation(.gold, .gold) == 1)
        #expect(plan.assumptions.correlation(.gold, .cash) == 0)
    }

    @Test func minimalPlanStaysMinimal() throws {
        let plan = try JSONDecoder().decode(PlanDocument.self, from: Data(minimal.utf8))
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        #expect(String(decoding: try encoder.encode(plan), as: UTF8.self) == minimal)
    }

    @Test func eitherOrFields() throws {
        let decoder = JSONDecoder()
        #expect(try decoder.decode(AgeChoice.self, from: Data("55".utf8)) == .age(55))
        #expect(try decoder.decode(AgeChoice.self, from: Data(#""earliest""#.utf8)) == .earliest)
        #expect(try decoder.decode(AgeChoice.self, from: Data(#""67""#.utf8)) == .age(67))
        #expect(throws: DecodingError.self) { try decoder.decode(AgeChoice.self, from: Data(#""soon""#.utf8)) }

        #expect(try decoder.decode(PhaseEnd.self, from: Data(#""retirement""#.utf8)) == .retirement)
        #expect(try decoder.decode(PhaseEnd.self, from: Data(#""2028-12-31""#.utf8)) == .date("2028-12-31"))
        #expect(throws: DecodingError.self) { try decoder.decode(PhaseEnd.self, from: Data(#""later""#.utf8)) }

        #expect(try decoder.decode(PortfolioStart.self, from: Data(#""latest-check-in""#.utf8)) == .latestCheckIn)
        #expect(try decoder.decode(PortfolioStart.self, from: Data(#""2026-06-30""#.utf8)) == .date("2026-06-30"))

        let byAge = try decoder.decode(PlanEvent.self, from: Data(#"{"age":62,"amount":"150000","name":"I","probability":"0.8"}"#.utf8))
        #expect(byAge.timing == .age(62))
        #expect(byAge.isInDeterministicRun)
        let byYear = try decoder.decode(PlanEvent.self, from: Data(#"{"amount":"-25000","name":"Car","year":2031}"#.utf8))
        #expect(byYear.timing == .year(2031))
        #expect(byYear.effectiveProbability == 1)
        #expect(byYear.month == nil)
        let inMarch = try decoder.decode(PlanEvent.self,
                                         from: Data(#"{"amount":"-25000","month":3,"name":"Car","year":2031}"#.utf8))
        #expect(inMarch.month == 3)
        #expect(try JSONValue(encoding: inMarch)["month"] == 3)
        #expect(throws: DecodingError.self) {
            try decoder.decode(PlanEvent.self, from: Data(#"{"age":1,"amount":"1","name":"x","year":2030}"#.utf8))
        }
        #expect(throws: DecodingError.self) {
            try decoder.decode(PlanEvent.self, from: Data(#"{"amount":"1","name":"x"}"#.utf8))
        }
    }

    @Test func spendingLookups() {
        let spending = PlanSpending(working: 1, retired: 1, phases: [
            SpendingPhase(fromAge: 85, factor: Decimal(fileString: "0.8")!),
            SpendingPhase(fromAge: 75, factor: Decimal(fileString: "0.9")!),
        ])
        #expect(spending.factor(atAge: 74) == 1)
        #expect(spending.factor(atAge: 75) == Decimal(fileString: "0.9"))
        #expect(spending.factor(atAge: 90) == Decimal(fileString: "0.8"))
    }
}

struct ImportFileSettingsTests {
    private func decode(_ json: String) throws -> ImportFileSettings {
        try JSONDecoder().decode(ImportFileSettings.self, from: Data(json.utf8))
    }

    private func encode(_ settings: ImportFileSettings) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        return String(decoding: try encoder.encode(settings), as: UTF8.self)
    }

    /// Left out, the importer's default footer rule applies; an empty list
    /// excludes no rows, and is written back as one.
    @Test func excludeRowsLeftOutOrEmpty() throws {
        let absent = try decode(#"{ "headerRow": 1 }"#)
        #expect(absent.excludeRows == nil)
        #expect(try encode(absent) == #"{"headerRow":1}"#)

        let none = try decode(#"{ "excludeRows": [], "headerRow": 1 }"#)
        #expect(none.excludeRows == [])
        #expect(try encode(none) == #"{"excludeRows":[],"headerRow":1}"#)
        #expect(none == ImportFileSettings(headerRow: 1, excludeRows: []))
        #expect(none != ImportFileSettings(headerRow: 1))

        let listed = try decode(#"{ "excludeRows": ["Totale"] }"#)
        #expect(listed.excludeRows == ["Totale"])
        #expect(try encode(listed) == #"{"excludeRows":["Totale"]}"#)

        // A profile whose only setting is "exclude nothing" keeps its `file` section.
        let profile = ImportProfile(id: "p", name: "P", file: ImportFileSettings(excludeRows: []), layout: .wide)
        let data = try JSONEncoder().encode(profile)
        #expect(try JSONDecoder().decode(ImportProfile.self, from: data) == profile)
        #expect(String(decoding: data, as: UTF8.self).contains(#""excludeRows":[]"#))
    }
}
