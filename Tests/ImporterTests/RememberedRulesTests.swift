import Model
import Testing
@testable import Importer

/// The rules a library remembers, listed and changed across its accounts'
/// statement profiles.
struct RememberedRulesTests {
    static func library() -> Library {
        func profile(_ id: ImportProfileID, _ account: AccountID, _ rules: [StatementRule]) -> ImportProfile {
            ImportProfile(id: id, name: id.rawValue, layout: .statement, constants: ImportConstants(account: account),
                          rules: rules)
        }
        var library = Library()
        for profile in [
            profile("bank", "conto", [
                StatementRule(match: "Esselunga", statementClass: .spending, category: "groceries"),
                StatementRule(match: "Broker SIM", statementClass: .transfer, account: "broker"),
            ]),
            profile("card", "card", [
                StatementRule(match: "ESSELUNGA", statementClass: .spending, category: "groceries"),
                StatementRule(match: "Broker SIM", statementClass: .ignore),
            ]),
        ] { library.importProfiles[profile.id] = profile }
        return library
    }

    @Test func theSameRuleOfTwoAccountsIsOne() throws {
        let rules = Self.library().rememberedRules
        #expect(rules.map(\.phrase) == ["Broker SIM", "Broker SIM", "Esselunga"])
        #expect(rules.map(\.statementClass) == [.ignore, .transfer, .spending])
        #expect(rules.last?.profiles == ["bank", "card"])
        #expect(Library().rememberedRules.isEmpty)
    }

    @Test func sortingIntoAnotherCategoryChangesItForEachAccount() throws {
        var library = Self.library()
        let rule = try #require(library.rememberedRules.last)
        library.sort(rule, into: "bakery")
        let changed = try #require(library.rememberedRules.last)
        #expect(changed.category == "bakery")
        #expect(changed.profiles == rule.profiles)
        // Its row in a list stays the same one.
        #expect(changed.id == rule.id)
        #expect(Set(library.rememberedRules.map(\.id)).count == 3)
        #expect(library.rememberedRules.count == 3)
    }

    @Test func forgettingOneLeavesTheOthers() throws {
        var library = Self.library()
        let rule = try #require(library.rememberedRules.first)
        library.forget(rule)
        #expect(library.rememberedRules.map(\.statementClass) == [.transfer, .spending])
        #expect(library.importProfiles["card"]?.rules.count == 1)
    }
}
