import Model
import Planner
import SwiftUI
import Tracker

/// Changing the main plan's budgets a step at a time (UI.md, "Changing the
/// budget"): what there is to spend and what's kept, each group and its
/// categories, and the costs ahead. A step tries the change
/// (``TrialStore``). Once work has stopped it's the spending in retirement,
/// which no categories divide.
struct ChangeBudgetScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    /// The groups whose categories show.
    @State private var opened: Set<CategoryID> = []

    private var currency: CurrencyCode { library.settings.baseCurrency }
    private var birthDate: CalendarDate? { library.settings.person?.birthDate }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                if let saved = library.mainPlan ?? library.sortedPlans.first, let plan = trials.plan(saved.id) {
                    StopDayBadge(shown: .of(saved.id, trials: trials, plans: plans))
                    tiles(plan)
                    content(Change(plan: plan, saved: saved, stage: stage(of: plan)))
                    ahead(plan)
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("Your Budget")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }

    /// The plan with the change being tried, next to the one saved.
    private struct Change {
        let plan: PlanDocument
        let saved: PlanDocument
        /// The spending the budgets are: until you stop, or after.
        let stage: PlanSpending.Stage

        func amount(of group: CategoryID) -> Decimal { plan.spending.amount(of: group, stage) }
        func savedAmount(of group: CategoryID) -> Decimal { saved.spending.amount(of: group, stage) }
        func hasBudget(_ group: CategoryID) -> Bool {
            plan.spending.lines.contains { $0.effectiveGroup == group && !$0.isDated }
        }
    }

    private func stage(of plan: PlanDocument) -> PlanSpending.Stage {
        plan.hasStoppedWork(by: library.asOfDate, birthDate: birthDate) ? .retired : .working
    }

    // MARK: What there is

    /// What's spent of what comes in, and what's kept, in a month from now.
    @ViewBuilder
    private func tiles(_ plan: PlanDocument) -> some View {
        if let birthDate {
            let today = library.asOfDate
            let month = plan.lifeMonth(on: today,
                                       stop: stage(of: plan) == .retired ? today : today.adding(days: 1),
                                       start: plan.startDate(in: library.library, today: today), birthDate: birthDate)
            let tint = month.kept < 0 ? BlockTint(.orange) : .kept
            EqualColumns(spacing: 6, equalHeights: true) {
                BudgetTile(title: ChangeBudgetWords.toSpend(of: month.comesIn, currency: currency, locale: locale),
                           amount: month.spending, surface: Palette.card, ink: Palette.ink,
                           label: Palette.secondaryInk)
                BudgetTile(title: AmountSentence(ChangeBudgetWords.keptLabel(month.kept)), amount: abs(month.kept),
                           surface: tint.surface, ink: tint.ink, label: tint.ink)
            }
        }
    }

    // MARK: The budgets

    @ViewBuilder
    private func content(_ change: Change) -> some View {
        if change.plan.spending.lines.isEmpty, budgets.spendingHabits != nil {
            DivideBudgetCard(plan: change.plan, title: "Give each group a budget")
        } else {
            VStack(alignment: .leading, spacing: Metrics.m) {
                ForEach(change.plan.spending.groups, id: \.self) { group in
                    self.group(group, change)
                }
                rest(change)
            }
            .calmCard()
            Text("A change counts from this month on. The months you’ve closed keep the budget they had.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            withoutBudget(change)
        }
    }

    private func category(_ id: CategoryID, _ change: Change) -> SpendingCategory {
        library.settings.category(id, in: change.plan.spending)
    }

    /// A group with its budget, the lines on top of it that start or end,
    /// and once it's opened its categories.
    private func group(_ group: CategoryID, _ change: Change) -> some View {
        let category = self.category(group, change)
        let parts = self.parts(of: group, change)
        let isOpen = opened.contains(group)
        return VStack(alignment: .leading, spacing: Metrics.s) {
            if change.hasBudget(group) {
                BudgetStepRow(name: category.name, emoji: category.effectiveEmoji, tint: BlockTint(category),
                              isPersonal: !category.isBuiltIn, amount: change.amount(of: group) / 12,
                              detail: detail(change.amount(of: group), saved: change.savedAmount(of: group),
                                             average: budgets.spendingHabits?.groups[group]),
                              isOpen: parts.isEmpty ? nil : isOpen, toggle: {
                    if isOpen { opened.remove(group) } else { opened.insert(group) }
                }, step: { up in
                    step(group, change, up: up)
                })
            } else {
                HStack(spacing: Metrics.m) {
                    EmojiDisc(emoji: category.effectiveEmoji, tint: BlockTint(category))
                    Text(verbatim: category.name)
                        .font(.app(.body).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback(!category.isBuiltIn)
                }
            }
            ForEach(change.plan.spending.lines.filter { $0.effectiveGroup == group && $0.isDated }) { line in
                AmountSentenceText(BudgetWords.dated(line, change.stage, name: category.name, currency: currency,
                                                     locale: locale))
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.leading, 44 + Metrics.m)
            }
            if isOpen {
                ForEach(parts, id: \.self) { part in
                    self.part(part, of: group, change)
                }
            }
        }
    }

    /// What a group's budget can be divided between: its categories, those
    /// the plan has for it, and what isn't divided (`nil`).
    private func parts(of group: CategoryID, _ change: Change) -> [CategoryID?] {
        guard change.stage == .working, change.hasBudget(group) else { return [] }
        let lines = change.plan.spending.lines.filter { $0.effectiveGroup == group && !$0.isDated }
        let planned = Set(lines.flatMap(\.categories.keys))
        let known = library.settings.categories(in: group)
            .filter { !$0.isHidden || planned.contains($0.id) }.map(\.id)
        let all = known + planned.subtracting(known).sorted()
        return all.isEmpty ? [] : all.map(Optional.some) + [nil]
    }

    private func part(_ part: CategoryID?, of group: CategoryID, _ change: Change) -> some View {
        let category = part.map { library.settings.category($0) }
        let amount = change.plan.spending.budget(of: part, in: group)
        let saved = change.saved.spending.budget(of: part, in: group)
        return BudgetStepRow(name: category?.name ?? "Not divided", emoji: category?.effectiveEmoji ?? "➗", tint: nil,
                             isPersonal: category.map { !$0.isBuiltIn } ?? false, amount: amount / 12,
                             detail: detail(amount, saved: saved,
                                            average: part.flatMap { budgets.spendingHabits?.categories[$0] }),
                             step: { up in
            trials.change(change.saved.id) { plan in
                let now = plan.spending.budget(of: part, in: group)
                plan.spending.setBudget(PlanSpending.step(now, up: up, saved: saved), of: part, in: group,
                                        from: change.saved.spending)
            }
        })
    }

    private func rest(_ change: Change) -> some View {
        let amount = change.plan.spending.rest(change.stage), saved = change.saved.spending.rest(change.stage)
        return BudgetStepRow(name: "Everything else", emoji: "🧺", tint: .neutral, amount: amount / 12,
                             detail: detail(amount, saved: saved, average: nil), step: { up in
            trials.change(change.saved.id) { plan in
                let now = plan.spending.rest(change.stage)
                plan.spending.setRest(PlanSpending.step(now, up: up, saved: saved), change.stage,
                                      from: change.saved.spending)
            }
        })
    }

    /// Amounts a year, but for the average.
    private func detail(_ amount: Decimal, saved: Decimal, average: Decimal?)
        -> (text: AmountSentence, isChange: Bool)? {
        ChangeBudgetWords.detail(amount / 12, saved: saved / 12, average: average, currency: currency, locale: locale)
    }

    private func step(_ group: CategoryID, _ change: Change, up: Bool) {
        trials.change(change.saved.id) { plan in
            let next = PlanSpending.step(plan.spending.amount(of: group, change.stage), up: up,
                                         saved: change.savedAmount(of: group))
            switch change.stage {
            case .working: plan.spending.setBudget(next, of: group, from: change.saved.spending)
            case .retired: plan.spending.setAmount(next, of: group, .retired, from: change.saved.spending)
            }
        }
    }

    // MARK: No budget yet

    /// The groups in *Everything else*, to give one of their own.
    @ViewBuilder
    private func withoutBudget(_ change: Change) -> some View {
        let groups = library.settings.visibleGroups.filter { !change.hasBudget($0.id) }
        if !groups.isEmpty {
            VStack(alignment: .leading, spacing: Metrics.m) {
                VStack(alignment: .leading, spacing: 2) {
                    heading("No budget yet")
                    Text("These are in Everything else. A budget of their own comes out of it.")
                        .font(.app(.callout))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(groups) { group in
                    withoutBudget(group, change)
                }
            }
            .calmCard()
        }
    }

    private func withoutBudget(_ group: SpendingCategory, _ change: Change) -> some View {
        let habits = budgets.spendingHabits
        let average = habits?.groups[group.id]
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: group.effectiveEmoji, tint: BlockTint(group))
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: group.name)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .privacySensitiveInFeedback(!group.isBuiltIn)
                if let detail = ChangeBudgetWords.detail(0, saved: 0, average: average, currency: currency,
                                                         locale: locale) {
                    AmountSentenceText(detail.text)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            Button("Add") {
                let ids = Set(library.settings.categories(in: group.id).map(\.id))
                let categories = habits?.categories.filter { ids.contains($0.key) } ?? [:]
                trials.change(change.saved.id) {
                    $0.spending.addBudget(of: group.id, usual: average ?? 10, categories: categories, change.stage)
                }
            }
            .buttonStyle(.calm(.quiet))
            .disabled(!library.canEdit)
            .accessibilityLabel(Text(verbatim: "Add a budget for \(group.name)"))
        }
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.app(.title3).bold())
            .foregroundStyle(Palette.ink)
            .accessibilityAddTraits(.isHeader)
    }

    // MARK: Big things ahead

    /// What the plan pays for once, later. It's no part of a month's budget.
    @ViewBuilder
    private func ahead(_ plan: PlanDocument) -> some View {
        if let birthDate {
            let expenses = plan.expensesAhead(in: library.library, birthDate: birthDate, today: library.asOfDate)
            VStack(alignment: .leading, spacing: Metrics.s) {
                heading("Big things ahead")
                if expenses.isEmpty {
                    Text("A car, a wedding, a new roof: what you’ll pay for once, on top of the budget.")
                        .font(.app(.callout))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(expenses) { expense in
                    CalmRow(expense.event.name, emoji: expense.event.emoji ?? "📌",
                            detail: ChangeBudgetWords.ahead(expense, currency: currency, locale: locale)) {
                        navigation.budgetPath.append(PlanPage.whole(plan.id))
                    }
                    .privacySensitiveInFeedback()
                }
                Button("Something Ahead…") { navigation.showPlanPage(.somethingAhead) }
                    .buttonStyle(.calm(.quiet))
                    .disabled(!library.canEdit)
            }
            .calmCard()
        }
    }
}

/// A budget with a button to each side of its amount, a step less and a
/// step more. With `isOpen`, its name shows and hides its categories.
private struct BudgetStepRow: View {
    let name: String
    let emoji: String
    /// The color behind the emoji; a category has none.
    let tint: BlockTint?
    /// Whether the name is the person's own, which a feedback screenshot hides.
    let isPersonal: Bool
    /// A month's.
    let amount: Decimal
    let detail: (text: AmountSentence, isChange: Bool)?
    let isOpen: Bool?
    let toggle: () -> Void
    let step: (_ up: Bool) -> Void

    init(name: String, emoji: String, tint: BlockTint?, isPersonal: Bool = false, amount: Decimal,
         detail: (text: AmountSentence, isChange: Bool)?, isOpen: Bool? = nil, toggle: @escaping () -> Void = {},
         step: @escaping (_ up: Bool) -> Void) {
        self.name = name
        self.emoji = emoji
        self.tint = tint
        self.isPersonal = isPersonal
        self.amount = amount
        self.detail = detail
        self.isOpen = isOpen
        self.toggle = toggle
        self.step = step
    }

    @Environment(LibraryStore.self) private var library
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.s))
            : AnyLayout(HStackLayout(spacing: Metrics.s))
        layout {
            if let isOpen {
                Button(action: toggle) { label }
                    .buttonStyle(.plain)
                    .accessibilityValue(Text(verbatim: isOpen ? "Categories shown" : "Categories hidden"))
            } else {
                label.accessibilityElement(children: .combine)
            }
            HStack(spacing: Metrics.xs) {
                button("minus", up: false).disabled(amount <= 0)
                AmountText(amount, animatesChanges: true)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(minWidth: 62)
                button("plus", up: true)
            }
            .disabled(!library.canEdit)
        }
    }

    private var label: some View {
        HStack(spacing: Metrics.m) {
            if let tint {
                EmojiDisc(emoji: emoji, tint: tint)
            } else {
                Text(verbatim: emoji)
                    .font(.app(.body))
                    .frame(width: 44)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
                    Text(verbatim: name)
                        .font(tint == nil ? .app(.callout) : .app(.body).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback(isPersonal)
                    if let isOpen {
                        Image(systemName: "chevron.forward")
                            .font(.app(.caption).weight(.semibold))
                            .foregroundStyle(Palette.mutedInk)
                            .rotationEffect(.degrees(isOpen ? 90 : 0))
                            .accessibilityHidden(true)
                    }
                }
                if let detail {
                    AmountSentenceText(detail.text)
                        .font(.app(.subheadline).weight(detail.isChange ? .semibold : .regular))
                        .foregroundStyle(detail.isChange ? Calm.link : Palette.secondaryInk)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(minHeight: Calm.touchTarget)
        .contentShape(Rectangle())
    }

    private func button(_ symbol: String, up: Bool) -> some View {
        Button {
            step(up)
        } label: {
            Image(systemName: symbol)
                .font(.app(.body).weight(.semibold))
                .foregroundStyle(Calm.quietInk)
                .frame(width: Calm.touchTarget, height: Calm.touchTarget)
                .background(Calm.quiet, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(Text(verbatim: "\(up ? "More" : "Less") for \(name)"))
    }
}

#Preview("Changing the budget") {
    NavigationStack { ChangeBudgetScreen() }.previewEnvironment()
}
