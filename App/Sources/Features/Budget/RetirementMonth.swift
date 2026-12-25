import Foundation
import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// Budget's *Retirement* (UI.md, "A month in retirement"): a month at an
/// age you pick once you've stopped: who pays, what goes out, and what's
/// left by then. With the budget being tried, as Budget's other views.
struct RetirementMonth: View {
    /// The plan, with the change being tried.
    let plan: PlanDocument

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(\.locale) private var locale
    /// The age picked, once it has been.
    @State private var age: Int?

    var body: some View {
        let shown = StopDayShown.of(plan.id, trials: trials, plans: plans)
        if let birthDate = library.settings.person?.birthDate {
            let start = plan.startDate(in: library.library, today: library.asOfDate)
            if let stop = plan.stop(earliest: shown.day, start: start, birthDate: birthDate) {
                content(plan, stop: stop, start: start, birthDate: birthDate)
            } else {
                NoDayNote(shown: shown)
            }
        } else {
            BirthDateNote()
        }
    }

    @ViewBuilder
    private func content(_ plan: PlanDocument, stop: CalendarDate, start: CalendarDate, birthDate: CalendarDate)
        -> some View {
        let ages = RetirementMonthWords.ages(stop: stop, birthDate: birthDate, endAge: plan.effectiveEndAge)
        let picked = min(max(age ?? RetirementMonthWords.first(plan, ages: ages), ages.lowerBound), ages.upperBound)
        let date = max(stop, birthDate.adding(years: picked))
        let month = plan.lifeMonth(on: date, stop: stop, start: start, birthDate: birthDate)
        Card {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: "A month at \(picked)")
                    .font(.app(.title).bold())
                    .foregroundStyle(Palette.ink)
                    .contentTransition(.numericText())
                AmountSentenceText(RetirementMonthWords.goesOut(month, currency: library.settings.baseCurrency,
                                                           locale: locale))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
            }
            .privacySensitiveInFeedback()
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            AgeSlider(title: "Your age", age: picked, ages: ages) { age = $0 }
        }
        if !month.paidBy.isEmpty {
            WhoPaysCard(month: month, pension: plan.pensions.count == 1 ? plan.pensionName(0) : nil)
        }
        if !month.groups.isEmpty {
            WhatGoesOutCard(month: month, plan: plan)
        }
        if let results = plans.latestResults(of: plan.id),
           let point = RetirementMonthWords.point(on: date, in: results.portfolio) {
            // The plan's own futures, which a budget being tried isn't in yet.
            whatsLeft(point, currency: results.currency)
                .opacity(trials.trial == nil ? 1 : Metrics.dimmedOpacity)
        }
    }

    private func whatsLeft(_ point: FanPoint, currency: CurrencyCode) -> some View {
        func text(_ amount: Double) -> String {
            ShortAmount.text(Decimal(max(0, amount)), currency: currency, locale: locale, thousands: true)
        }
        return Card("What’s left by then") {
            EqualColumns(spacing: Metrics.m) {
                left(text(point.p50), "typically")
                left(text(point.p10), "if markets go badly")
            }
        }
    }

    private func left(_ amount: String, _ words: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            AmountSentenceText(.amount(amount))
                .font(.figure)
                .foregroundStyle(Palette.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(verbatim: words)
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// Who pays for a month, as a bar and a line for each.
private struct WhoPaysCard: View {
    let month: LifeMonth
    /// The plan's only pension, by its name.
    let pension: String?

    @Environment(LibraryStore.self) private var library
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.hidesPersonalData) private var hidesPersonalData

    var body: some View {
        let parts = month.paidBy
        // Its widths give the amounts away.
        let isEven = redactionReasons.hidesAmounts || hidesPersonalData
        let areas = parts.map { isEven ? 1 : CGFloat($0.amount.doubleValue) }
        Card("Who pays") {
            GeometryReader { proxy in
                let width = max(0, proxy.size.width - 2 * CGFloat(parts.count - 1))
                HStack(spacing: 2) {
                    ForEach(Array(zip(parts, areas)), id: \.0.source) { part, area in
                        Rectangle()
                            .fill(part.source.color)
                            .frame(width: width * area / areas.reduce(0, +))
                    }
                }
            }
            .frame(height: 14)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .accessibilityHidden(true)
            ForEach(parts, id: \.source) { part in
                HStack(spacing: Metrics.s) {
                    Circle()
                        .fill(part.source.color)
                        .frame(width: 8, height: 8)
                        .accessibilityHidden(true)
                    Text(verbatim: part.source == .pensions ? pension ?? part.source.name : part.source.name)
                        .privacySensitiveInFeedback(part.source == .pensions && pension != nil)
                    Spacer(minLength: Metrics.s)
                    AmountText(part.amount, currency: library.settings.baseCurrency)
                        .fontWeight(.semibold)
                }
                .font(.app(.subheadline))
                .foregroundStyle(Palette.ink)
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// What a month goes out on, the largest first, each with a bar.
private struct WhatGoesOutCard: View {
    let month: LifeMonth
    let plan: PlanDocument

    @Environment(LibraryStore.self) private var library

    private struct Row: Identifiable {
        /// `nil` is what no line of the plan is for.
        var category: SpendingCategory?
        var amount: Decimal

        var id: String { category?.id.rawValue ?? "" }
    }

    var body: some View {
        let rows = rows
        let largest = max(1, rows.map(\.amount).max() ?? 1)
        Card {
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { row in
                    if row.id != rows.first?.id { Divider() }
                    self.row(row, share: (row.amount / largest).doubleValue)
                }
            }
        } header: {
            SectionHeader("What goes out") {
                Text("a month").foregroundStyle(Palette.secondaryInk)
            }
        }
    }

    private var rows: [Row] {
        var rows = month.groups.map { part in
            Row(category: library.settings.category(part.group, in: plan.spending), amount: part.amount)
        }
        if month.rest > 0 { rows.append(Row(category: nil, amount: month.rest)) }
        return rows
    }

    private func row(_ row: Row, share: Double) -> some View {
        let tint = row.category.map { CategoryTint($0) } ?? .neutral
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: row.category?.emoji ?? "🧺", tint: tint)
            VStack(alignment: .leading, spacing: Metrics.xs) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                    Text(verbatim: row.category?.name ?? "Everything else")
                        .privacySensitiveInFeedback(row.category.map { !$0.isBuiltIn } ?? false)
                    Spacer(minLength: Metrics.s)
                    AmountText(row.amount, currency: library.settings.baseCurrency)
                }
                .font(.app(.subheadline))
                .foregroundStyle(Palette.ink)
                BudgetRowBar(bar: (within: share, over: 0), color: tint.accent)
            }
        }
        .padding(.vertical, Metrics.s)
        .accessibilityElement(children: .combine)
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

    /// The color of its part.
    var color: Color {
        switch self {
        case .pay: CategoryTint.neutral.accent
        case .pensions: CategoryTint(.violet).accent
        case .income: CategoryTint(.green).accent
        case .savings: Palette.accent
        }
    }
}

/// The words of ``RetirementMonth``, and what it picks.
enum RetirementMonthWords {
    /// The ages to pick from: when you stop to the plan's last whole year.
    static func ages(stop: CalendarDate, birthDate: CalendarDate, endAge: Int) -> ClosedRange<Int> {
        let first = birthDate.wholeYears(to: stop)
        return first...max(first, endAge - 1)
    }

    /// The age it opens with: once every pension is paid, or some
    /// years after you stop.
    static func first(_ plan: PlanDocument, ages: ClosedRange<Int>) -> Int {
        let pension = plan.pensions.filter { ($0.perYear ?? 0) > 0 }.compactMap(\.fromAge).max()
        return min(ages.upperBound, max(ages.lowerBound, pension.map { $0 + 1 } ?? ages.lowerBound + 10))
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

#Preview("Budget, retirement") {
    NavigationStack { BudgetScreen() }
        .previewEnvironment()
}
