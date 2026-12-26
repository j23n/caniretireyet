import Model
import Planner
import SwiftUI
import Tracker

/// *Change Budget* (UI.md, "Change Budget"): what each category gets a
/// month, and what that does to your last Monday. *Try It* leaves the change
/// on Budget, with *Undo* and *Keep*; nothing is saved here. A plan with one
/// total for everything gets its first budgets instead (``FirstBudgetView``).
struct ChangeBudgetScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials
    @Environment(\.dismiss) private var dismiss
    /// The plan as it was when the page opened, with a change being tried.
    @State private var opened: PlanDocument?
    /// Whether the spending after you stop goes along, once it's chosen.
    @State private var follows: Bool?

    var body: some View {
        if let saved = library.mainPlan ?? library.sortedPlans.first {
            if !saved.spending.hasBudgets {
                FirstBudgetView(plan: saved, library: library)
            } else {
                content(saved)
            }
        } else {
            ContentUnavailableView("There’s no plan yet", systemImage: AppSymbol.ahead)
        }
    }

    private func content(_ saved: PlanDocument) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                BudgetChangeCard(planID: saved.id)
                Card("Budget a month") { BudgetAmountRows(saved: saved, showsUsual: true, follows: $follows) }
                AfterYouStopCard(saved: saved, follows: $follows)
                Text("A change counts from this month on. The months you’ve closed keep the budget they had.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, Metrics.l)
            }
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle("Change Budget")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    if let opened { trials.change(saved.id) { $0 = opened } }
                    dismiss()
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Try It") { dismiss() }
                    .disabled(trials.trial == nil)
            }
        }
        .onAppear { opened = opened ?? trials.plan(saved.id) }
    }
}

/// The same beside Budget, where there's room, with *Undo* and *Keep* once
/// something changed.
struct ChangeBudgetColumn: View {
    let planID: PlanID

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials
    /// Whether the spending after you stop goes along, once it's chosen.
    @State private var follows: Bool?

    var body: some View {
        if let saved = library.library.plans[planID] {
            Card {
                LastMondayLines(change: .of(planID, trials: trials, plans: plans, library: library, inMondays: true))
                BudgetAmountRows(saved: saved, showsUsual: false, follows: $follows)
                AfterYouStopToggle(saved: saved, title: "After you stop, too", follows: $follows)
                if let notice = trials.notice {
                    Text(verbatim: notice)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback()
                }
                HStack(spacing: Metrics.s) {
                    Button { trials.undo() } label: { Text("Undo").frame(maxWidth: .infinity) }
                        .buttonStyle(.bordered)
                    Button { trials.keep() } label: { Text("Keep").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                        .disabled(trials.outcome.hasFailed)
                }
                .disabled(trials.trial == nil)
            } header: {
                SectionHeader("Change your budget") {
                    Text("a month")
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            // The next change starts over.
            .onChange(of: trials.trial == nil) { _, isOver in
                if isOver { follows = nil }
            }
        }
    }
}

/// Your last Monday with the budget being tried.
private struct BudgetChangeCard: View {
    let planID: PlanID

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials

    var body: some View {
        LastMondayCard(change: .of(planID, trials: trials, plans: plans, library: library, inMondays: true))
    }
}

// MARK: - The amounts

/// The plan's budgets with a button to each side of an amount to type, and
/// what they add up to. Until you stop working, or after that once you have.
private struct BudgetAmountRows: View {
    let saved: PlanDocument
    /// Whether each says what's usually spent.
    let showsUsual: Bool
    @Binding var follows: Bool?

    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials
    @Environment(BudgetStore.self) private var budgets
    @Environment(\.locale) private var locale

    private var words: BudgetWords {
        BudgetWords(settings: library.settings, currency: library.settings.baseCurrency, locale: locale,
                    spending: saved.spending)
    }

    private var stage: PlanSpending.Stage {
        saved.hasStoppedWork(by: library.asOfDate, birthDate: library.settings.person?.birthDate) ? .retired : .working
    }

    var body: some View {
        let plan = trials.plan(saved.id) ?? saved
        let habits = showsUsual ? budgets.spendingHabits : nil
        let rows = categories(plan)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(rows, id: \.self) { group in
                if group != rows.first { Divider() }
                let usual = group.map { habits?.groups[$0] } ?? habits?.rest(outside: plan.spending.groups)
                VStack(alignment: .leading, spacing: Metrics.xs) {
                    BudgetAmountRow(emoji: words.emoji(group), tint: words.tint(group), name: words.name(group),
                                    isPersonal: group.map { !library.settings.category($0).isBuiltIn } ?? false,
                                    detail: usual.flatMap { $0 > 0 ? "you spend \(amount: words.amount($0))" : nil },
                                    amount: amount(group, plan), saved: amount(group, saved)) { set($0, group) }
                    ForEach(dated(group, plan)) { line in
                        AmountSentenceText(words.dated(line, stage, name: words.name(group)))
                            .font(.app(.caption))
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.leading, EmojiDisc.size + Metrics.s)
                    }
                }
                .padding(.vertical, Metrics.s)
            }
            Divider()
            LineOrStack(Text("Together").font(.app(.headline)), AmountSentenceText(together(plan)), spread: true)
                .foregroundStyle(Palette.ink)
                .padding(.top, Metrics.m)
        }
        .disabled(!library.canEdit)
    }

    /// The categories to choose from in the order of the library, those only
    /// the plan has, and everything else (`nil`).
    private func categories(_ plan: PlanDocument) -> [CategoryID?] {
        let offered = library.settings.visibleGroups.map(\.id)
        let budgeted = saved.spending.groups + plan.spending.groups.filter { !saved.spending.groups.contains($0) }
        return (offered + budgeted.filter { !offered.contains($0) }.uniqued()).map(Optional.some) + [nil]
    }

    private func amount(_ group: CategoryID?, _ plan: PlanDocument) -> Decimal {
        group.map { plan.spending.amount(of: $0, stage) } ?? plan.spending.rest(stage)
    }

    private func dated(_ group: CategoryID?, _ plan: PlanDocument) -> [PlanSpendingLine] {
        plan.spending.lines.filter { $0.isDated && $0.effectiveGroup == group }
    }

    /// Sets a year's amount.
    private func set(_ amount: Decimal, _ group: CategoryID?) {
        let before = saved.spending, stage = self.stage
        let goesAlong = follows ?? AfterYouStop.starts(trials.trial, saved: saved)
        follows = goesAlong
        trials.change(saved.id) { plan in
            switch (group, stage) {
            case (let group?, .working): plan.spending.setBudget(amount, of: group, from: before)
            case (let group?, .retired): plan.spending.setAmount(amount, of: group, .retired, from: before)
            case (nil, _): plan.spending.setRest(amount, stage, from: before)
            }
            if stage == .working { plan.spending.setRetired(following: goesAlong, from: before) }
        }
    }

    /// "4.283 €, 50 € less than now".
    private func together(_ plan: PlanDocument) -> AmountSentence {
        let now = plan.spending[stage] / 12
        let change = (now - saved.spending[stage] / 12).rounded(scale: 0)
        let sentence: AmountSentence = "\(amount: words.amount(now))"
        guard change != 0 else { return sentence }
        return sentence + ", \(amount: words.amount(abs(change))) \(change < 0 ? "less" : "more") than now"
    }
}

private extension Array where Element: Hashable {
    /// Each element once, where it's first.
    func uniqued() -> [Element] {
        var seen: Set<Element> = []
        return filter { seen.insert($0).inserted }
    }
}

/// One budget: less, an amount to type, more. Amounts are a year's, shown a
/// month.
private struct BudgetAmountRow: View {
    let emoji: String
    let tint: CategoryTint
    let name: String
    /// Whether the name is the person's own, which a feedback screenshot hides.
    let isPersonal: Bool
    let detail: AmountSentence?
    let amount: Decimal
    let saved: Decimal
    let set: (Decimal) -> Void

    var body: some View {
        AmountStepRow(emoji: emoji, tint: tint, name: name, isPersonal: isPersonal, detail: detail,
                      amount: amount / 12, isChanged: amount != saved) { up in
            set(PlanSpending.step(amount, up: up, saved: saved))
        } type: { monthly in
            // What it was, rounded, is what it was.
            set(monthly == (saved / 12).rounded(scale: 0) ? saved : monthly * 12)
        }
    }
}

/// Something that gets an amount: its emoji, its name and what there is to
/// say about it, then less, the amount to type, and more.
struct AmountStepRow: View {
    let emoji: String
    let tint: CategoryTint
    let name: String
    /// Whether the name is the person's own, which a feedback screenshot hides.
    var isPersonal = false
    var detail: AmountSentence?
    var detailColor = Palette.secondaryInk
    let amount: Decimal
    /// How far down a step goes.
    var minimum: Decimal = 0
    var isChanged = false
    /// A step up, or down.
    let step: (Bool) -> Void
    let type: (Decimal) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Metrics.s))
            : AnyLayout(HStackLayout(spacing: Metrics.s))
        layout {
            HStack(spacing: Metrics.s) {
                EmojiDisc(emoji: emoji, tint: tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name)
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback(isPersonal)
                    if let detail {
                        AmountSentenceText(detail)
                            .font(.app(.caption))
                            .foregroundStyle(detailColor)
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            HStack(spacing: Metrics.s) {
                button("minus", up: false)
                    .disabled(amount <= minimum)
                BudgetAmountField(title: name, amount: amount, isChanged: isChanged) { type($0 ?? 0) }
                button("plus", up: true)
            }
        }
    }

    private func button(_ symbol: String, up: Bool) -> some View {
        Button { step(up) } label: {
            Image(systemName: symbol)
                .font(.app(.callout).weight(.semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: Self.button, height: Self.button)
                .background(Palette.page, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .accessibilityLabel(Text(verbatim: "\(up ? "More" : "Less") for \(name)"))
    }

    #if os(macOS)
    private static let button: CGFloat = 28
    #else
    private static let button: CGFloat = Metrics.touchTarget
    #endif
}

/// An amount a month to type over, in whole units. While amounts are hidden
/// it shows once it's being typed in.
struct BudgetAmountField: View {
    let title: String
    /// `nil` for none yet.
    let amount: Decimal?
    var prompt = "0"
    var isChanged = false
    var width: CGFloat = 76
    /// Called with each amount typed, `nil` for an empty field.
    let set: (Decimal?) -> Void

    @Environment(\.baseCurrency) private var baseCurrency
    @Environment(\.locale) private var locale
    @Environment(\.redactionReasons) private var redactionReasons
    @Environment(\.isEnabled) private var isEnabled
    @FocusState private var isFocused: Bool
    @State private var text = ""

    var body: some View {
        let isHidden = redactionReasons.hidesAmounts && !isFocused
        HStack(spacing: 2) {
            if !text.isEmpty || isFocused {
                Text(verbatim: AmountFormat.symbol(for: baseCurrency, locale: locale))
                    .foregroundStyle(Palette.secondaryInk)
                    .accessibilityHidden(true)
            }
            TextField(title, text: $text, prompt: Text(verbatim: prompt))
                .labelsHidden()
                .textFieldStyle(.plain)
                .multilineTextAlignment(.trailing)
                .monospacedDigit()
                .focused($isFocused)
                #if os(iOS)
                .numberKeyboard(.decimalPad)
                #endif
        }
        .font(.app(.subheadline).weight(.semibold))
        .foregroundStyle(isChanged ? Palette.accent : isEnabled ? Palette.ink : Palette.secondaryInk)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .opacity(isHidden ? 0 : 1)
        .overlay {
            if isHidden, let amount { AmountText(amount).font(.app(.subheadline)).allowsHitTesting(false) }
        }
        .accessibilityHidden(isHidden)
        .frame(width: width)
        .typedFieldOutline(isFocused: isFocused)
        .contentShape(Rectangle())
        .onTapGesture { isFocused = true }
        .onAppear { text = shown }
        .onChange(of: amount) { if !isFocused { text = shown } }
        .onChange(of: isFocused) { _, isFocused in if !isFocused { text = shown } }
        .onChange(of: text) {
            guard isFocused else { return }
            switch AmountInput.parse(text, locale: locale) {
            case .empty: set(nil)
            case .value(let value): if value >= 0 { set(value) }
            case .unreadable: break
            }
        }
    }

    /// Grouped while it isn't typed in: "2.300".
    private var shown: String {
        amount.map { $0.formatted(.number.precision(.fractionLength(0)).locale(locale)) } ?? ""
    }
}

// MARK: - After you stop

/// Whether the plan's spending after you stop goes along with a change of
/// the budgets until then, before it's chosen.
enum AfterYouStop {
    /// As it is in a change that's being tried already. Without one, it goes
    /// along while the two are the same.
    static func starts(_ trial: PlanTrial?, saved: PlanDocument) -> Bool {
        let before = saved.spending
        if let trial, trial.saved.id == saved.id {
            let draft = trial.draft.spending
            if draft.retired != before.retired { return true }
            if draft.working != before.working { return false }
        }
        return before.working == before.retired
    }
}

private struct AfterYouStopCard: View {
    let saved: PlanDocument
    @Binding var follows: Bool?

    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials
    @Environment(\.locale) private var locale

    var body: some View {
        let hasStopped = saved.hasStoppedWork(by: library.asOfDate, birthDate: library.settings.person?.birthDate)
        if !hasStopped {
            let plan = trials.plan(saved.id) ?? saved
            Card {
                AfterYouStopToggle(saved: saved, title: "Spend this much more or less after you stop, too",
                                   follows: $follows)
                AmountSentenceText("""
                    Your plan has \(amount: AmountFormat.amount(plan.spending.retired / 12,
                                                                currency: library.settings.baseCurrency,
                                                                locale: locale)) a month from then on.
                    """)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct AfterYouStopToggle: View {
    let saved: PlanDocument
    let title: LocalizedStringKey
    @Binding var follows: Bool?

    @Environment(LibraryStore.self) private var library
    @Environment(TrialStore.self) private var trials

    var body: some View {
        if !saved.hasStoppedWork(by: library.asOfDate, birthDate: library.settings.person?.birthDate) {
            Toggle(title, isOn: Binding { follows ?? AfterYouStop.starts(trials.trial, saved: saved) } set: { isOn in
                follows = isOn
                trials.change(saved.id) { $0.spending.setRetired(following: isOn, from: saved.spending) }
            })
            .toggleStyle(.rowSwitch)
            // It says how a change goes on, so it needs one.
            .disabled(trials.trial == nil || !library.canEdit)
        }
    }
}

// MARK: - The first budget

/// A plan's first budgets (UI.md, "The first budget"): what's usually spent
/// on each category, rounded, to change and use.
private struct FirstBudgetView: View {
    let plan: PlanDocument
    let library: LibraryStore

    @Environment(BudgetStore.self) private var budgets
    @Environment(PlanStore.self) private var plans
    @Environment(\.locale) private var locale
    @Environment(\.dismiss) private var dismiss
    /// What each gets a month; `nil` is everything else.
    @State private var amounts: [CategoryID?: Decimal]?
    @State private var trials: TrialStore?

    private var words: BudgetWords {
        BudgetWords(settings: library.settings, currency: library.settings.baseCurrency, locale: locale,
                    spending: plan.spending)
    }

    var body: some View {
        let shown = amounts ?? [:]
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Card {
                    Text("Start from what you spend")
                        .font(.app(.title3).bold())
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text(verbatim: FirstBudget.explanation(budgets.spendingHabits, locale: locale))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Card("Budget a month") { rows(shown) }
                useCard(shown)
            }
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle("Your First Budget")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
        .onAppear {
            guard amounts == nil else { return }
            trials = TrialStore(library: library, plans: plans)
            let found = FirstBudget.amounts(plan, habits: budgets.spendingHabits,
                                            groups: library.settings.visibleGroups.map(\.id))
            amounts = found
            attempt(found)
        }
    }

    private func rows(_ shown: [CategoryID?: Decimal]) -> some View {
        let groups: [CategoryID?] = library.settings.visibleGroups.map { Optional($0.id) } + [nil]
        return VStack(alignment: .leading, spacing: 0) {
            ForEach(groups, id: \.self) { group in
                if group != groups.first { Divider() }
                HStack(spacing: Metrics.m) {
                    EmojiDisc(emoji: words.emoji(group), tint: words.tint(group))
                    Text(verbatim: words.name(group))
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback(group.map { !library.settings.category($0).isBuiltIn } ?? false)
                    Spacer(minLength: Metrics.s)
                    BudgetAmountField(title: words.name(group), amount: shown[group] ?? 0) { typed in
                        var next = shown
                        next[group] = typed ?? 0
                        amounts = next
                        attempt(next)
                    }
                }
                .padding(.vertical, Metrics.s)
            }
            Divider()
            HStack {
                Text("Together")
                Spacer(minLength: Metrics.s)
                AmountText(shown.values.reduce(0, +), animatesChanges: true)
            }
            .font(.app(.headline))
            .foregroundStyle(Palette.ink)
            .padding(.top, Metrics.m)
        }
    }

    private func useCard(_ shown: [CategoryID?: Decimal]) -> some View {
        let total = shown.values.reduce(0, +)
        let before = AmountFormat.amount(plan.spending.working / 12, currency: words.currency, locale: locale)
        var sentence: AmountSentence = "Your plan has \(amount: before) a month until you stop. "
        sentence += "With this budget it uses \(amount: words.amount(total))"
        if let sooner = trials?.outcome.effect?.mondaysSooner, sooner != 0, trials?.trial != nil {
            sentence += ", and your last Monday is about \(Wording.count(abs(sooner), "Monday"))"
                + (sooner > 0 ? " sooner." : " later.")
        } else {
            sentence += "."
        }
        return Card {
            AmountSentenceText(sentence)
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            if let notice = trials?.notice {
                Text(verbatim: notice)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.critical)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            }
            Button {
                trials?.keep()
                if trials?.notice == nil { dismiss() }
            } label: {
                Text("Use This Budget").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(total <= 0 || !library.canEdit)
        }
    }

    private func attempt(_ amounts: [CategoryID?: Decimal]) {
        let groups = Dictionary(uniqueKeysWithValues: amounts.compactMap { group, amount in group.map { ($0, amount) } })
        let before = plan.spending
        trials?.change(plan.id) { plan in
            plan.spending = before
            plan.spending.divide(into: groups, rest: amounts[nil] ?? 0)
        }
    }
}

/// What a first budget starts from.
enum FirstBudget {
    /// A month's amount for each of `groups` and for everything else
    /// (`nil`): what's usually spent, rounded to a ten. Without enough
    /// months to say, the plan's total is all under everything else.
    static func amounts(_ plan: PlanDocument, habits: SpendingHabits?, groups: [CategoryID]) -> [CategoryID?: Decimal] {
        var amounts: [CategoryID?: Decimal] = [:]
        for group in groups { amounts[group] = habits?.groups[group].map(rounded) ?? 0 }
        amounts[nil] = habits.map { rounded($0.rest(outside: groups)) } ?? (plan.spending.working / 12).rounded(scale: 0)
        return amounts
    }

    /// "These are your averages for 2026, rounded. Change what you like."
    static func explanation(_ habits: SpendingHabits?, locale: Locale = .current) -> String {
        guard let first = habits?.months.first, let last = habits?.months.last else {
            return "There aren’t enough months yet to say what you usually spend. Type what each category gets."
        }
        let period = first.year == last.year ? String(last.year)
            : "\(AmountFormat.monthAndYear(first.firstDay, locale: locale)) to "
                + AmountFormat.monthAndYear(last.firstDay, locale: locale)
        return "These are your averages for \(period), rounded. Change what you like."
    }

    /// To a ten, and never down to nothing.
    private static func rounded(_ amount: Decimal) -> Decimal {
        amount > 0 ? max(10, (amount / 10).rounded(scale: 0) * 10) : 0
    }
}

#Preview("Change Budget") {
    NavigationStack { ChangeBudgetScreen() }.previewEnvironment()
}
