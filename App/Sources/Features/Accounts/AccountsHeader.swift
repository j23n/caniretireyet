import Glance
import Model
import SwiftUI
import Tracker

/// The top of the accounts list (UI.md, "Accounts"), one card: net worth
/// today with its changes, its chart, and how far back it goes. With an
/// inflation index that has a value for every month shown, the chart is in
/// today's money until you choose *As recorded* under it; the amounts over
/// it are as recorded. When the plan leaves something out, a line says what.
struct AccountsHeader: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @AppStorage("accounts.range") private var range: HistoryRange = .oneYear
    @AppStorage("overview.inTodaysMoney") private var inTodaysMoney = true
    @State private var fillsPastPrices = false

    var body: some View {
        let today = CalendarDate.today()
        let valuator = library.valuator
        let netWorth = NetWorthGlance(valuator: valuator, asOf: today)
        let index = PlanMoney.historyIndex(library.library)
        let history = HistoryChartData(valuator: valuator, through: today, range: range, inflation: index,
                                       adjustsForInflation: inTodaysMoney)
        Card {
            VStack(alignment: .leading, spacing: 2) {
                Text("Net worth")
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .accessibilityAddTraits(.isHeader)
                AmountText(netWorth.total, tabular: false, animatesChanges: true)
                    .font(.app(.title).bold())
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .dynamicTypeSize(...DynamicTypeSize.accessibility2)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Metrics.m) { changes(netWorth, today: today) }
                    VStack(alignment: .leading, spacing: 2) { changes(netWorth, today: today) }
                }
                .font(.app(.subheadline))
            }
            .accessibilityElement(children: .combine)
            NetWorthChart(history: history.points,
                          title: history.isInflationAdjusted
                              ? "Net worth in today's \(library.baseCurrency.rawValue)" : "Net worth",
                          height: layout.isWide ? 170 : 130)
            HistoryRangePicker(range: $range)
            if index != nil { moneyMenu(history) }
            if inTodaysMoney, let note = PlanMoney.missingInflationNote(history.missingInflationDates, locale: locale) {
                OldPriceNoteView(text: note, systemImage: "info.circle") { fillsPastPrices = true }
            }
            leftOut(InPlan(library: library.library, valuator: valuator, on: today))
        }
        .pastPricesSheet(isPresented: $fillsPastPrices)
    }

    /// "Your plan counts 141.455 €. Casa and Mutuo stay out of it.", when
    /// there's a plan and it doesn't count everything.
    @ViewBuilder
    private func leftOut(_ inPlan: InPlan) -> some View {
        if library.mainPlan != nil, !inPlan.isAll {
            AmountSentenceText(AccountsWords(currency: library.baseCurrency, locale: locale).inPlan(inPlan))
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback()
        }
    }

    /// The chart's money, "Chart in today's EUR" or "Chart as recorded", a
    /// quiet menu; showing *As recorded*, and off, while the index misses a
    /// month shown.
    private func moneyMenu(_ history: HistoryChartData) -> some View {
        let shown = Binding(get: { history.isInflationAdjusted }, set: { inTodaysMoney = $0 })
        let todays = "in today’s \(library.baseCurrency.rawValue)"
        return Menu {
            Picker("Money", selection: shown) {
                Text(verbatim: todays.capitalizedFirst).tag(true)
                Text("As recorded").tag(false)
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: Metrics.xs) {
                Text(verbatim: "Chart \(history.isInflationAdjusted ? todays : "as recorded")")
                Image(systemName: "chevron.up.chevron.down")
                    .imageScale(.small)
                    .accessibilityHidden(true)
            }
            .font(.app(.footnote))
            .foregroundStyle(Palette.secondaryInk)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .disabled(!history.canAdjustForInflation)
    }

    /// "+1.665 € in October", "+14% this year".
    @ViewBuilder
    private func changes(_ netWorth: NetWorthGlance, today: CalendarDate) -> some View {
        if let change = netWorth.sinceLastCheckIn {
            HStack(spacing: Metrics.xs) {
                DeltaText(change.change, showsArrow: false)
                    .fontWeight(.semibold)
                Text(GlanceText.period(from: change.from, to: change.to, relativeTo: today, locale: locale))
                    .foregroundStyle(Palette.secondaryInk)
                    .lineLimit(1)
                    .privacySensitiveInFeedback()
            }
            .fixedSize()
        }
        if let year = netWorth.thisYear {
            HStack(spacing: Metrics.xs) {
                DeltaText(percent: year, showsArrow: false)
                    .fontWeight(.semibold)
                Text("this year")
                    .foregroundStyle(Palette.secondaryInk)
                    .lineLimit(1)
            }
            .fixedSize()
        }
    }
}
