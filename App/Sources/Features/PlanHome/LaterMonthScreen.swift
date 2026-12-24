import Foundation
import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// A month once you've stopped (UI.md, "A month once you stop"): at an age
/// you pick, what goes out, who pays, and what's left by then.
struct LaterMonthScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    /// The age picked, once it has been.
    @State private var age: Int?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let saved = library.mainPlan ?? library.sortedPlans.first, let plan = trials.plan(saved.id) {
                    let shown = StopDayShown.of(saved.id, trials: trials, plans: plans)
                    StopDayBadge(shown: shown)
                    if let birthDate = library.settings.person?.birthDate {
                        let start = plan.startDate(in: library.library, today: library.asOfDate)
                        if let stop = shown.day?.date(orNow: start) {
                            content(plan, stop: stop, birthDate: birthDate)
                        } else {
                            NoDayNote(shown: shown)
                        }
                    } else {
                        BirthDateNote()
                    }
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("A Month Once You Stop")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }

    @ViewBuilder
    private func content(_ plan: PlanDocument, stop: CalendarDate, birthDate: CalendarDate) -> some View {
        let ages = LaterMonthWords.ages(stop: stop, birthDate: birthDate, endAge: plan.effectiveEndAge)
        let picked = min(max(age ?? 60, ages.lowerBound), ages.upperBound)
        let date = max(stop, birthDate.adding(years: picked))
        let month = plan.lifeMonth(on: date, stop: stop,
                                   start: plan.startDate(in: library.library, today: library.asOfDate),
                                   birthDate: birthDate)
        let currency = library.settings.baseCurrency
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "A month at \(picked)")
                .font(.app(.largeTitle).bold())
                .foregroundStyle(Palette.ink)
                .contentTransition(.numericText())
            AmountSentenceText(LaterMonthWords.goesOut(month, currency: currency, locale: locale))
                .font(.app(.title3))
                .foregroundStyle(Palette.secondaryInk)
        }
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
        if ages.lowerBound < ages.upperBound {
            CalmSlider(title: "Your age", value: AmountSentence("\(picked)"), position: Double(picked),
                       range: Double(ages.lowerBound)...Double(ages.upperBound), step: 1) { age = Int($0) }
                .privacySensitiveInFeedback()
                .calmCard()
        }
        if !month.paidBy.isEmpty {
            WhoPaysCard(month: month)
        }
        let blocks = blocks(month, plan: plan)
        if !blocks.isEmpty {
            BlockMap(blocks: blocks, height: 300) { block in
                navigation.planPath.append(block.id == Self.rest ? PlanPage.whole(plan.id)
                    : .group(CategoryID(rawValue: block.id)))
            }
        }
        if let results = plans.latestResults(of: plan.id),
           let point = LaterMonthWords.point(on: date, in: results.portfolio) {
            whatsLeft(point, currency: results.currency, isTrying: trials.trial?.saved.id == plan.id)
        }
    }

    private static let rest = "everything-else"

    /// The groups, and what no line of the plan is for. A plan with totals
    /// alone has none.
    private func blocks(_ month: LifeMonth, plan: PlanDocument) -> [Block] {
        guard !month.groups.isEmpty else { return [] }
        var blocks = month.groups.map { part in
            Block(library.settings.category(part.group, in: plan.spending), area: part.amount.doubleValue,
                  value: .amount(part.amount))
        }
        if month.rest > 0 {
            blocks.append(Block(id: Self.rest, name: "Everything else", emoji: "🧺", tint: .neutral,
                                area: month.rest.doubleValue, value: .amount(month.rest)))
        }
        return blocks
    }

    private func whatsLeft(_ point: FanPoint, currency: CurrencyCode, isTrying: Bool) -> some View {
        func text(_ amount: Double) -> String {
            ShortAmount.text(Decimal(max(0, amount)), currency: currency, locale: locale, thousands: true)
        }
        return VStack(alignment: .leading, spacing: Metrics.m) {
            Text("What’s left by then")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
            left("🌤️", text(point.p50), "in a middling future")
            left("🌧️", text(point.p10), "if markets go badly. In 10 of 100 futures it’s less")
            if isTrying {
                Text("Without the change you’re trying.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
        .calmCard()
    }

    private func left(_ emoji: String, _ amount: String, _ words: String) -> some View {
        HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: emoji)
            VStack(alignment: .leading, spacing: 2) {
                AmountSentenceText(.amount(amount))
                    .font(.app(.title2).bold())
                    .foregroundStyle(Palette.ink)
                Text(verbatim: words)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Who pays for a month, as a bar and a line for each.
private struct WhoPaysCard: View {
    let month: LifeMonth

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.hidesPersonalData) private var hidesPersonalData

    var body: some View {
        let parts = month.paidBy
        // Its widths give the amounts away.
        let isEven = redactionReasons.hidesAmounts || hidesPersonalData
        let areas = parts.map { isEven ? 1 : CGFloat($0.amount.doubleValue) }
        VStack(alignment: .leading, spacing: Metrics.m) {
            Text("Who pays")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
            GeometryReader { proxy in
                let spacing: CGFloat = 4
                let width = max(0, proxy.size.width - spacing * CGFloat(parts.count - 1))
                HStack(spacing: spacing) {
                    ForEach(Array(zip(parts, areas)), id: \.0.source) { part, area in
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(part.source.tint.solid)
                            .frame(width: width * area / areas.reduce(0, +))
                    }
                }
            }
            .frame(height: 28)
            .accessibilityHidden(true)
            ForEach(parts, id: \.source) { part in
                HStack(spacing: Metrics.s) {
                    Circle()
                        .fill(part.source.tint.solid)
                        .frame(width: 10, height: 10)
                        .accessibilityHidden(true)
                    Text(verbatim: part.source.name)
                        .font(.app(.body))
                    Spacer(minLength: Metrics.s)
                    AmountText(part.amount, currency: library.settings.baseCurrency)
                        .font(.app(.body).weight(.semibold))
                }
                .foregroundStyle(Palette.ink)
                .accessibilityElement(children: .combine)
            }
        }
        .calmCard()
    }
}

extension LifeMonth.Source {
    var name: String {
        switch self {
        case .pay: "Your pay"
        case .pensions: "Pensions"
        case .income: "Other income"
        case .savings: "Your money"
        }
    }

    var tint: BlockTint {
        switch self {
        case .pay: .neutral
        case .pensions: BlockTint(.teal)
        case .income: BlockTint(.green)
        case .savings: .kept
        }
    }
}

/// The words of ``LaterMonthScreen``, and what it picks.
enum LaterMonthWords {
    /// The ages to pick from: when you stop to the plan's last whole year.
    static func ages(stop: CalendarDate, birthDate: CalendarDate, endAge: Int) -> ClosedRange<Int> {
        let first = birthDate.wholeYears(to: stop)
        return first...max(first, endAge - 1)
    }

    /// "In 2048, 2.030 € goes out."
    static func goesOut(_ month: LifeMonth, currency: CurrencyCode, locale: Locale = .current) -> AmountSentence {
        let spending = AmountFormat.amount(month.spending, currency: currency, locale: locale)
        return "In \(month.date.year), \(amount: spending) goes out."
    }

    /// What you'd have on `date`: the results' point nearest to it.
    static func point(on date: CalendarDate, in portfolio: [FanPoint]) -> FanPoint? {
        let day = date.dateValue
        return portfolio.min { abs($0.date.timeIntervalSince(day)) < abs($1.date.timeIntervalSince(day)) }
    }
}

#Preview("A month once you stop") {
    NavigationStack { LaterMonthScreen() }.previewEnvironment()
}
