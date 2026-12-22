import CoreGraphics
import Foundation
import Model
import Testing
import Tracker
@testable import CanIRetireYet

/// So far's *Where your money went* (UI.md, "Where your money went"): which
/// nodes the chart has, and that it's placed to add up. A made-up year:
/// 50,000 came in and 5,000 into pensions; 10,000 tax, 30,000 spent, of it
/// 6,000 on groceries and 2,000 eating out, and 15,000 saved, 10,000 in
/// cash and 5,000 in investments.
struct CashFlowLayoutTests {
    private static let pay = WhatMoved.Pay(moneyIn: 50_000, pension: 5_000, tax: 10_000, saved: 15_000)

    private static func line(_ id: BankLineID, _ amount: Decimal, _ category: CategoryID?) -> CategorySpending.Line {
        CategorySpending.Line(
            line: BankLine(account: "conto", date: "2026-05-10", id: id, amount: -amount, statementClass: .spending,
                           category: category),
            spent: amount)
    }

    private static func flow(_ pay: WhatMoved.Pay = pay) -> CashFlow {
        CashFlow(pay: pay,
                 categories: CategorySpending(lines: [line("a", 6_000, "groceries"), line("b", 2_000, "eating-out"),
                                                      line("c", 500, nil)]),
                 savedByGroup: [CashFlow.GroupSaved(group: .investments, amount: 5_000),
                                CashFlow.GroupSaved(group: .cash, amount: 10_000)])
    }

    @Test func theChartHasEachColumn() throws {
        let chart = try #require(CashFlowLayout(Self.flow()))
        #expect(chart.columns == 4)
        #expect(chart.nodes(in: 0).map(\.role) == [.moneyIn, .pension])
        #expect(chart.nodes(in: 1).map(\.role) == [.cameIn])
        #expect(chart.nodes(in: 2).map(\.role) == [.saved, .spent, .tax])
        #expect(chart.nodes(in: 3).map(\.role) == [.group(.cash), .group(.investments), .category("groceries"),
                                                   .category("eating-out"), .notSorted])
        #expect(chart.node(.notSorted)?.amount == 22_000)

        let narrow = try #require(CashFlowLayout(Self.flow(), splitsPay: false))
        #expect(narrow.columns == 3)
        #expect(narrow.nodes(in: 0).map(\.role) == [.cameIn])
    }

    /// One-offs are in what was saved but didn't come in, so the groups,
    /// which count them, aren't drawn; nor is a flow where more went out
    /// than came in.
    @Test func oneOffsKeepSavedWhole() throws {
        let withOneOff = WhatMoved.Pay(moneyIn: 50_000, pension: 5_000, tax: 10_000, saved: 25_000, oneOffs: 10_000)
        let chart = try #require(CashFlowLayout(Self.flow(withOneOff)))
        #expect(chart.node(.saved)?.amount == 15_000)
        #expect(chart.node(.group(.cash)) == nil)
        #expect(CashFlowLayout(Self.flow(WhatMoved.Pay(moneyIn: 1_000, pension: 0, tax: 0, saved: -500))) == nil)
    }

    /// Placed, each column fits the height, the ribbons leaving a node add
    /// up to it, and the labels are apart.
    @Test func thePlacedChartAddsUp() throws {
        var chart = try #require(CashFlowLayout(Self.flow()))
        chart.place(height: 300, gap: 8, labelHeight: 30)
        for column in 0..<chart.columns {
            let nodes = chart.nodes(in: column)
            #expect(nodes.allSatisfy { $0.y >= 0 && $0.y + $0.height <= 300.5 })
            for (above, below) in zip(nodes, nodes.dropFirst()) {
                #expect(above.y + above.height <= below.y + 0.5)
                #expect(below.labelY - above.labelY >= 29.5)
            }
        }
        let cameIn = try #require(chart.node(.cameIn))
        let leaving = chart.links.filter { $0.from == .cameIn }.reduce(CGFloat(0)) { $0 + $1.thickness }
        #expect(abs(leaving - cameIn.height) < 0.5)
        let spent = try #require(chart.node(.spent))
        let first = try #require(chart.links.first { $0.from == .spent })
        #expect(abs(first.fromY - spent.y) < 0.01)
    }

    @Test func longCategoryNamesAreCut() {
        #expect(CategoryBadge.shortName("Groceries") == "Groceries")
        #expect(CategoryBadge.shortName("Everything for the dog") == "Everything for…")
        #expect(CategoryBadge.shortName("Everything for…").count <= CategoryBadge.longestName)
    }

    @Test func theSentenceSaysWhereItWent() {
        let sentence = CashFlowWords.sentence(Self.pay) { "\($0)" }
        #expect(sentence.spoken(hidesAmounts: false)
            == "55000 came in. You saved 15000 of it, spent 30000 and paid 10000 in tax.")
    }
}
