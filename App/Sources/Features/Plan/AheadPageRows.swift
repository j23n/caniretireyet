import Model
import Planner
import SwiftUI

/// The pages behind Ahead (UI.md, "The pages behind Ahead"), a row each:
/// *Pick your own date*, *How sure it is*, *A month once you stop* and
/// *Stocks and cash*. On one card on iPhone; on the Mac and iPad
/// (`columns`) on a card each, two beside each other.
struct AheadPageRows: View {
    let session: PlanSession
    var columns = false

    @Environment(AppNavigation.self) private var navigation
    @Environment(LibraryStore.self) private var library
    @Environment(PlusStore.self) private var plus
    @Environment(\.locale) private var locale
    @State private var stocks = Memo<StocksKey, Double?>()

    /// What the stocks you hold today are worked out from.
    private struct StocksKey: Equatable {
        var plan: PlanDocument
        var revision: Int
        var today: CalendarDate
    }

    private struct Row: Identifiable {
        var page: PlanPage
        var emoji: String
        var color: CategoryColor
        var title: String
        var detail: AmountSentence

        var id: PlanPage { page }
    }

    var body: some View {
        let rows = rows
        if columns {
            let pairs = stride(from: 0, to: rows.count, by: 2).map { Array(rows[$0..<min($0 + 2, rows.count)]) }
            VStack(spacing: Metrics.m) {
                ForEach(pairs, id: \.first?.id) { pair in
                    EqualColumns(spacing: Metrics.m, equalHeights: true) {
                        ForEach(pair) { row in
                            link(row)
                                .padding(.horizontal, Metrics.l)
                                .padding(.vertical, Metrics.xs)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .cardSurface()
                        }
                    }
                }
            }
        } else {
            CardRows {
                ForEach(rows) { link($0) }
            }
        }
    }

    /// Without Plus, *Pick your own date* opens the paywall first.
    @ViewBuilder
    private func link(_ row: Row) -> some View {
        let label = EmojiRow(row.title, emoji: row.emoji, tint: CategoryTint(row.color), detail: row.detail)
        if case .pickDay(let id) = row.page, !plus.has(.pickDay) {
            Button { plus.unlock(.pickDay) { navigation.showPlanPage(row.page, of: id) } } label: { label }
                .buttonStyle(.plain)
        } else {
            NavigationLink(value: row.page) { label }
                .buttonStyle(.plain)
        }
    }

    private var rows: [Row] {
        guard let plan = session.plan else { return [] }
        return [
            Row(page: .pickDay(plan.id), emoji: "🎯", color: .orange, title: "Pick your own date",
                detail: "What stopping at an age you choose takes"),
            Row(page: .howSure(plan.id), emoji: "🎲", color: .blue, title: "How sure it is",
                detail: works.map { AmountSentence("It works in \($0) of 100 futures") }
                    ?? "How many futures it works in"),
            Row(page: .laterMonth(plan.id), emoji: "🌅", color: .yellow, title: "A month once you stop",
                detail: "What goes out, and who pays for it"),
            Row(page: .mix(plan.id), emoji: "⚖️", color: .violet, title: "Stocks and cash",
                detail: stocksToday(plan).map {
                    AmountSentence("\(AmountFormat.percent($0, digits: 0, locale: locale)) in stocks today")
                } ?? "What you hold until you stop and after"),
        ]
    }

    /// How many of 100 futures the plan's own day works in.
    private var works: Int? {
        guard let plan = session.plan, let results = session.baseResults else { return nil }
        let share = plan.planRetiresEarliest ? results.headline.confidence : results.details.focus.success
        return share.map { Int(($0 * 100 + 1e-9).rounded(.down)) }
    }

    /// The stocks among the money you can draw today; `nil` without any money.
    private func stocksToday(_ plan: PlanDocument) -> Double? {
        let today = library.asOfDate
        return stocks.value(for: StocksKey(plan: plan, revision: library.revision, today: today)) {
            let shares = Planner.startingMix(plan: plan, library: library.library, valuator: library.valuator,
                                             today: today).accessibleShares
            return shares.isEmpty ? nil : shares[.equity] ?? 0
        }
    }
}
