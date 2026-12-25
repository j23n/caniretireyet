import Glance
import Model
import Planner
import SwiftUI
import Tracker

/// *At a glance* (UI.md, "Today"): the other four places in a card each,
/// with the one thing each says now. A card opens its place.
struct TodayGlance: View {
    let plan: PlanDocument?
    let today: CalendarDate
    /// The page's width inside its margins.
    let pageWidth: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            SectionHeader("At a glance")
                .padding(.horizontal, Metrics.xs)
            if pageWidth >= TodayLatest.twoColumns {
                EqualColumns(spacing: Metrics.m, equalHeights: true) {
                    BudgetGlance(plan: plan)
                    SoFarGlance(plan: plan)
                }
                EqualColumns(spacing: Metrics.m, equalHeights: true) {
                    AheadGlance(plan: plan)
                    AccountsGlance(today: today)
                }
            } else {
                BudgetGlance(plan: plan)
                SoFarGlance(plan: plan)
                AheadGlance(plan: plan)
                AccountsGlance(today: today)
            }
        }
    }
}

/// A place's card: its icon and name in the accent, a chevron, and what it
/// says.
private struct GlanceCard<Content: View>: View {
    let title: LocalizedStringKey
    let systemImage: String
    let open: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        Button(action: open) {
            VStack(alignment: .leading, spacing: Metrics.s) {
                HStack(spacing: Metrics.s) {
                    Label(title, systemImage: systemImage)
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.accent)
                    Spacer(minLength: Metrics.s)
                    RowChevron()
                }
                content
            }
            .padding(Metrics.l)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .cardSurface()
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

/// A card's figure and the line under it.
private struct GlanceWords: View {
    let figure: AmountSentence
    let line: AmountSentence?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            AmountSentenceText(figure)
                .font(.figure)
                .foregroundStyle(Palette.ink)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            if let line {
                AmountSentenceText(line)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
    }
}

// MARK: - Budget

/// What's left over of the latest month, what went over, and a ring for
/// each category.
private struct BudgetGlance: View {
    let plan: PlanDocument?

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        let month = budgets.month(budgets.latestMonth)
        let plan = plan ?? library.sortedPlans.first
        GlanceCard(title: "Budget", systemImage: AppSymbol.budget) {
            navigation.showBudget(month.isEmpty ? BudgetPlace() : BudgetPlace(month: month.month))
        } content: {
            if month.isEmpty {
                GlanceWords(figure: "Where your money goes", line: "It starts with your bank's transactions.")
            } else {
                let words = BudgetWords(settings: library.settings, currency: library.baseCurrency, locale: locale,
                                        spending: plan?.spending)
                let result = budgets.result(month.month, plan: plan)
                GlanceWords(figure: figure(month, result, words: words), line: line(month, result, words: words))
                BudgetRings(rows: rows(month, result), words: words)
                    .padding(.top, Metrics.xs)
            }
        }
    }

    private func figure(_ month: BudgetMonth, _ result: BudgetResult?, words: BudgetWords) -> AmountSentence {
        result.map { words.leftOver($0.leftOver) } ?? "\(amount: words.amount(month.spent)) spent"
    }

    /// The month is named when its category isn't over, so the card always
    /// says which one it's about.
    private func line(_ month: BudgetMonth, _ result: BudgetResult?, words: BudgetWords) -> AmountSentence {
        let name = "in \(words.month(month.month))"
        guard let result else { return AmountSentence(name) }
        return AmountSentence(name) + (words.wentOver(result).map { ". " + $0 } ?? AmountSentence())
    }

    private func rows(_ month: BudgetMonth, _ result: BudgetResult?) -> [BudgetRow] {
        guard let result else { return BudgetRow.rows([month]) }
        return BudgetRow.rows(result, fullAt: library.settings.fullAt)
    }
}

/// A ring for each category with its emoji inside: how much of its budget
/// is spent, or how full it is, and red all around when it went over.
struct BudgetRings: View {
    let rows: [BudgetRow]
    let words: BudgetWords

    /// The most that fit across an iPhone.
    private static let most = 9
    private static let size: CGFloat = 38

    var body: some View {
        let shown = Array(rows.prefix(Self.most))
        let largest = rows.map(\.amount).max() ?? 0
        HStack(spacing: 6) {
            ForEach(shown) { row in
                ring(row, bar: row.bar(largest: largest))
                    .frame(maxWidth: Self.size)
                    .aspectRatio(1, contentMode: .fit)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .dynamicTypeSize(...DynamicTypeSize.large)
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }

    private func ring(_ row: BudgetRow, bar: (within: Double, over: Double)) -> some View {
        ZStack {
            Circle()
                .stroke(Palette.gridline, lineWidth: 4)
            Circle()
                .trim(from: 0, to: bar.over > 0 ? 1 : bar.within)
                .stroke(bar.over > 0 ? Palette.negative : words.tint(row.category).accent,
                        style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(verbatim: words.emoji(row.category))
                .font(.system(size: 15))
        }
        .padding(2)
    }
}

// MARK: - So far

/// Where this year stands against what you planned in January, with a
/// small chart of the two.
private struct SoFarGlance: View {
    let plan: PlanDocument?

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        let chart = (plan ?? library.sortedPlans.first).flatMap { plan in
            plans.planProgress(of: plan.id, document: plan).charts.last
        }
        GlanceCard(title: "So far", systemImage: AppSymbol.soFar) {
            navigation.showSoFar()
        } content: {
            HStack(alignment: .center, spacing: Metrics.l) {
                GlanceWords(figure: SoFarWords.figure(chart?.year, currency: library.baseCurrency, locale: locale),
                            line: SoFarWords.line(chart?.year, locale: locale))
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let chart, chart.actual.count > 1 {
                    YearLines(chart: chart)
                        .frame(maxWidth: 180)
                        .frame(height: 56)
                }
            }
        }
    }
}

/// The words of *So far* at a glance.
enum SoFarWords {
    /// "3.456 € ahead", "On track", or what there is before a year is
    /// measured.
    static func figure(_ year: PlanProgressYear?, currency: CurrencyCode, locale: Locale = .current)
        -> AmountSentence {
        guard let year, let position = year.position else { return "Your year so far" }
        if position.gap.rounded(scale: 0) == 0 { return "Right on plan" }
        let gap = AmountFormat.amount(abs(position.gap), currency: currency, locale: locale)
        return position.gap > 0 ? "\(amount: gap) ahead" : "\(amount: gap) behind"
    }

    /// "of what you planned in January, with 51% of your pay saved".
    static func line(_ year: PlanProgressYear?, locale: Locale = .current) -> AmountSentence {
        guard let year else { return "It starts with your first check-in." }
        let rate = year.pay?.rate.map { "\(AmountFormat.percent($0.doubleValue, digits: 0, locale: locale)) of your pay saved" }
        guard let position = year.position else { return AmountSentence(rate ?? "Measured from your next check-in") }
        let isOn = position.gap.rounded(scale: 0) == 0
        let planned = "\(isOn ? "as" : position.gap > 0 ? "of what" : "what") you planned in \(year.plannedIn(locale: locale))"
        return AmountSentence([planned, rate].compactMap { $0 }.joined(separator: ", with "))
    }
}

/// The year's two lines, without axes: your money in ink with a dot at its
/// end, and what January expected, dashed.
private struct YearLines: View {
    let chart: PlanYearChart

    var body: some View {
        let actual = chart.actual, expected = chart.expected.filter { $0.date >= (actual.first?.date ?? $0.date) }
        let values = (actual + expected).map(\.value)
        let start = actual.first?.date ?? chart.start, end = max(expected.last?.date ?? chart.end, chart.end)
        Canvas { context, size in
            guard let low = values.min(), let high = values.max(), high > low, end > start else { return }
            let inset: CGFloat = 5
            func place(_ point: ChartPoint) -> CGPoint {
                CGPoint(x: inset + (size.width - 2 * inset)
                            * CGFloat(point.date.timeIntervalSince(start) / end.timeIntervalSince(start)),
                        y: inset + (size.height - 2 * inset) * CGFloat(1 - (point.value - low) / (high - low)))
            }
            var dashed = Path()
            dashed.addLines(expected.map(place))
            context.stroke(dashed, with: .color(Palette.accent),
                           style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 4]))
            var line = Path()
            line.addLines(actual.map(place))
            context.stroke(line, with: .color(Palette.ink), style: StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            if let last = actual.last.map(place) {
                context.fill(Path(ellipseIn: CGRect(x: last.x - 4.5, y: last.y - 4.5, width: 9, height: 9)),
                             with: .color(Palette.accent))
            }
        }
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }
}

// MARK: - Ahead

/// *Try a change*: three ideas and how far each moves the day you could
/// stop.
private struct AheadGlance: View {
    let plan: PlanDocument?

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(IdeaStore.self) private var ideas
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        let options = plan.map { TodayIdeas.shown(for: $0, library: library) } ?? []
        let basis = plan.map { IdeaStore.Basis(plan: $0, library: library, trials: trials, plans: plans) }
        GlanceCard(title: "Ahead", systemImage: AppSymbol.ahead) {
            navigation.showPlan()
        } content: {
            if options.isEmpty {
                GlanceWords(figure: "Your life ahead", line: "What your plan pays for, and when")
            } else {
                HStack(alignment: .top, spacing: Metrics.m) {
                    GlanceWords(figure: "Try a change", line: "See what moves your date")
                        .frame(maxWidth: .infinity, alignment: .leading)
                    VStack(spacing: 6) {
                        ForEach(options) { option in
                            chip(option, basis: basis)
                        }
                    }
                    .frame(maxWidth: 200)
                    .layoutPriority(1)
                }
            }
        }
    }

    /// `option` with what it does to the date, lighter while that's from
    /// before the plan's or the library's latest change.
    private func chip(_ option: PlanIdea.Option, basis: IdeaStore.Basis?) -> some View {
        let found = plan.flatMap { ideas.found(.idea(option.idea), in: $0.id) }
        return HStack(spacing: 6) {
            Text(verbatim: option.idea.emoji)
                .accessibilityHidden(true)
            Text(verbatim: option.idea.name)
                .foregroundStyle(Palette.ink)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let found, let sooner = found.effect?.mondaysSooner {
                IdeaMove(mondaysSooner: sooner)
                    .opacity(found.basis == basis ? 1 : 0.5)
            }
        }
        .font(.app(.footnote))
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(.horizontal, 10)
        .frame(minHeight: 28)
        .background(Palette.page, in: Capsule())
        .privacySensitiveInFeedback()
        .accessibilityElement(children: .combine)
    }
}

/// "← 13 mo": how much sooner in green, or later in orange.
struct IdeaMove: View {
    let mondaysSooner: Int

    @Environment(\.locale) private var locale

    var body: some View {
        if mondaysSooner == 0 {
            Text("same date").foregroundStyle(Palette.secondaryInk)
        } else {
            let isSooner = mondaysSooner > 0
            HStack(spacing: Metrics.xs) {
                Image(systemName: isSooner ? "arrow.left" : "arrow.right")
                    .imageScale(.small)
                Text(verbatim: StopWords.length(ofWeeks: abs(mondaysSooner), short: true, locale: locale))
            }
            .fontWeight(.semibold)
            .fixedSize()
            .foregroundStyle(isSooner ? Palette.positive : Palette.warning)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: StopWords.length(ofWeeks: abs(mondaysSooner), locale: locale)
                                     + (isSooner ? " sooner" : " later")))
        }
    }
}

/// The ideas Today shows on Ahead's card.
@MainActor
enum TodayIdeas {
    /// What most people wonder about first; the others follow.
    private static let order: [PlanIdea] = [.room, .betterPay, .yearOff, .shorterWeek, .child, .inheritance]

    /// The three ideas for `plan`, without those it has. None once you've
    /// stopped, or without a birth date.
    static func shown(for plan: PlanDocument, library: LibraryStore) -> [PlanIdea.Option] {
        guard let birthDate = library.settings.person?.birthDate,
              !plan.hasStoppedWork(by: library.asOfDate, birthDate: birthDate) else { return [] }
        let ideas = plan.ideas(start: plan.startDate(in: library.library, today: library.asOfDate), birthDate: birthDate)
        return Array(order.compactMap { idea in ideas.first { $0.idea == idea && !$0.isIn } }.prefix(3))
    }
}

// MARK: - Accounts

/// Net worth, how it changed in a year, how much of it your plan counts,
/// and a strip of the groups.
private struct AccountsGlance: View {
    let today: CalendarDate

    @Environment(LibraryStore.self) private var library
    @Environment(AppPreferences.self) private var preferences
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    var body: some View {
        let valuator = library.valuator
        let netWorth = NetWorthGlance(valuator: valuator, asOf: today, historyFrom: today.adding(years: -1))
        let inPlan = InPlan(library: library.library, valuator: valuator, on: today)
        let sections = AccountList(library: library.library, valuator: valuator, today: today,
                                   stalenessThreshold: preferences.stalenessThreshold,
                                   includesSparklines: false).sections
        GlanceCard(title: "Accounts", systemImage: AppSymbol.accounts) {
            navigation.showAccounts()
        } content: {
            GlanceWords(figure: "\(amount: AmountFormat.amount(netWorth.total, currency: library.baseCurrency, locale: locale))",
                        line: AccountsWords(currency: library.baseCurrency, locale: locale)
                            .glance(netWorth, inPlan: inPlan, today: today))
            Spacer(minLength: 0)
            GroupStrip(sections: sections)
        }
    }
}

extension AccountsWords {
    /// "+67.905 € in a year, all of it in your plan", or "141.455 € of it
    /// in your plan".
    func glance(_ netWorth: NetWorthGlance, inPlan: InPlan, today: CalendarDate) -> AmountSentence {
        var sentence = AmountSentence()
        if let first = netWorth.history.first, first.date < netWorth.date {
            let change = AmountFormat.signedAmount(netWorth.total - first.value, currency: currency, locale: locale)
            let when = first.date <= today.adding(months: -11) ? "in a year"
                : "since \(GlanceText.shortMonth(first.date, relativeTo: today, locale: locale))"
            sentence = "\(amount: change) \(when), "
        }
        return sentence + (inPlan.isAll ? "all of it in your plan"
            : "\(amount: AmountFormat.amount(inPlan.value, currency: currency, locale: locale)) of it in your plan")
    }
}

/// What the groups of accounts make up, as one strip in their colors, and
/// each with its amount under it. A debt has its amount but no slice.
private struct GroupStrip: View {
    let sections: [AccountListSection]

    var body: some View {
        let owned = sections.filter { $0.subtotal > 0 }
        let total = owned.reduce(0) { $0 + $1.subtotal }
        VStack(alignment: .leading, spacing: Metrics.s) {
            BudgetStrip(pieces: owned.map {
                BudgetStrip.Piece(id: $0.group.rawValue, amount: $0.subtotal, color: $0.group.color)
            }, whole: total, height: 10)
            .accessibilityHidden(true)
            FlowRows {
                ForEach(sections) { section in
                    HStack(spacing: Metrics.xs) {
                        Circle()
                            .fill(section.group.color)
                            .frame(width: 8, height: 8)
                            .accessibilityHidden(true)
                        Text(section.group.description)
                        AmountText(section.subtotal, short: true)
                    }
                    .lineLimit(1)
                    .accessibilityElement(children: .combine)
                }
            }
            .font(.app(.caption))
            .foregroundStyle(Palette.secondaryInk)
        }
    }
}

#Preview("At a glance") {
    NavigationStack {
        ScrollView {
            TodayGlance(plan: PreviewLibrary.us.settings.mainPlan.flatMap { PreviewLibrary.us.plans[$0] }, today: .today(),
                        pageWidth: 820)
                .padding()
        }
        .background(Palette.page)
    }
    .previewEnvironment(PreviewLibrary.us)
}
