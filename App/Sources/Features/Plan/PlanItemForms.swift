import Model
import Planner
import SwiftUI

// The Taxes card, and the sheets that edit one work phase, pension, other
// income, contribution or event, or a part of spending (the chapters list
// them, UI.md "The editors").

// MARK: - Taxes

/// Taxes (PLANNER.md, "The model in brief"): one rate on investment income and gains,
/// and an optional wealth tax on the money you can draw above an allowance.
/// Income from work and pensions is entered after tax, so it needs none.
struct PlanTaxesEditor: View {
    @Binding var plan: PlanDocument
    @Environment(\.baseCurrency) private var currency

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            PlanNumberRow("Tax on investments", value: $plan.tax.investmentRate, kind: .percent, unit: "%",
                          prompt: "–")
            Text(PlanEditing.investmentRateExplanation)
                .font(.app(.caption))
                .foregroundStyle(Palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)
            Divider()
            Toggle("Wealth tax", isOn: $plan.tax.planHasWealthTax)
            if plan.tax.planHasWealthTax {
                PlanNumberRow("Rate", value: $plan.tax.wealthRate, kind: .percent, unit: "%/yr", prompt: "0")
                PlanNumberRow("Untaxed allowance", value: $plan.tax.wealthAllowance, unit: currency.rawValue,
                              prompt: "0")
            }
            Text(PlanEditing.wealthTaxExplanation)
                .font(.app(.caption))
                .foregroundStyle(Palette.mutedInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.app(.subheadline))
    }
}

// MARK: - Sheets

/// The sheet editing one list item, with *With this change* under its form.
struct PlanItemSheet: View {
    let session: PlanSession
    let target: PlanEditTarget
    let issues: PlanInputIssues

    var body: some View {
        switch target {
        case .work(let index, let phase):
            editor(\.work, at: index, item: phase, title: "Work phase", new: "New work phase",
                   adding: { $0.work(adding: $1) }) {
                PlanWorkPhaseForm(phase: $0, issues: issues.issues(for: .work, index: index))
            }
        case .pension(let index, let pension):
            editor(\.pensions, at: index, item: pension, title: "Pension", new: "New pension") {
                PlanPensionForm(pension: $0, issues: issues.issues(for: .pensions, index: index))
            }
        case .income(let index, let income):
            editor(\.income, at: index, item: income, title: "Other income", new: "New income") {
                PlanIncomeForm(income: $0, issues: issues.issues(for: .income, index: index))
            }
        case .contribution(let index, let contribution):
            editor(\.contributions, at: index, item: contribution, title: "Contribution", new: "New contribution") {
                PlanContributionForm(contribution: $0, issues: issues.issues(for: .contributions, index: index))
            }
        case .event(let index, let event):
            editor(\.events, at: index, item: event, title: "Event", new: "New event") {
                PlanEventForm(event: $0, issues: issues.issues(for: .events, index: index))
            }
        case .workingSpending(let spending):
            spendingEditor("Spending while working", spending: spending, apply: {
                $0.working = $1.working
                $0.retired = $1.retired
            }) {
                PlanWorkingSpendingForm(spending: $0, plan: session.editablePlan)
            }
        case .retiredSpending(let spending):
            spendingEditor("Spending in retirement", spending: spending, apply: { $0.retired = $1.retired }) {
                PlanRetiredSpendingForm(spending: $0)
            }
        case .flexibleSpending(let spending):
            spendingEditor("Flexible spending", spending: spending, apply: { $0.flexible = $1.flexible }) {
                PlanFlexibleSpendingForm(spending: $0)
            }
        case .spendingPhase(let index, let phase):
            editor(\.spending.phases, at: index, item: phase, title: "Later spending", new: "New later spending") {
                PlanSpendingPhaseForm(phase: $0)
            }
        }
    }

    /// The editor of the item at `index` of the plan's `list`: titled
    /// `title`, or `new` for an item not in the list yet, which has no
    /// *Delete*. *Apply* puts the item at its index, or a new one where
    /// `adding` puts it.
    private func editor<Item: Equatable, Fields: View>(
        _ list: WritableKeyPath<PlanDocument, [Item]>, at index: Int, item: Item, title: String, new: String,
        adding: ((PlanDocument, Item) -> [Item])? = nil,
        @ViewBuilder fields: @escaping (Binding<Item>) -> Fields
    ) -> some View {
        let exists = index < session.editablePlan[keyPath: list].count
        let apply: (inout PlanDocument, Item) -> Void = { plan, edited in
            if !exists, let adding {
                plan[keyPath: list] = adding(plan, edited)
            } else {
                plan[keyPath: list] = PlanEditing.replacing(at: index, with: edited, in: plan[keyPath: list])
            }
        }
        return PlanItemEditor(exists ? title : new, item: item,
                              preview: PlanEditPreview(session: session, isNew: !exists, applying: apply),
                              onSave: { edited in session.edit { apply(&$0, edited) } },
                              onDelete: exists ? {
                                  session.edit {
                                      $0[keyPath: list] = PlanEditing.removing(at: index, from: $0[keyPath: list])
                                  }
                              } : nil, content: fields)
    }

    /// The editor of a part of spending: *Apply* writes the part `apply`
    /// copies from the edited spending.
    private func spendingEditor<Fields: View>(
        _ title: String, spending: PlanSpending, apply: @escaping (inout PlanSpending, PlanSpending) -> Void,
        @ViewBuilder fields: @escaping (Binding<PlanSpending>) -> Fields
    ) -> some View {
        let applying: (inout PlanDocument, PlanSpending) -> Void = { plan, edited in apply(&plan.spending, edited) }
        return PlanItemEditor(title, item: spending, preview: PlanEditPreview(session: session, applying: applying),
                              onSave: { edited in session.edit { applying(&$0, edited) } }, content: fields)
    }
}

/// A list of issues as a form section.
struct PlanIssuesSection: View {
    let issues: [PlanIssue]

    var body: some View {
        if !issues.isEmpty {
            Section {
                ForEach(issues, id: \.self) { issue in
                    PlanIssueLine(issue)
                }
            }
        }
    }
}

// MARK: - Forms

extension WorkPhase {
    /// The yearly pay as it is this year, the same in the plan's rows, its
    /// words and the form that changes it.
    var payThisYear: Decimal? { pay(in: CalendarDate.today().year) }
}

/// A work phase: its name, dates, income after tax and its growth.
struct PlanWorkPhaseForm: View {
    @Binding var phase: WorkPhase
    let issues: [PlanIssue]
    @Environment(\.baseCurrency) private var currency

    /// The pay as it is this year.
    private var pay: Binding<Decimal?> {
        Binding(get: { phase.payThisYear }, set: { phase.setPay($0, in: CalendarDate.today().year) })
    }

    var body: some View {
        Section("Work") {
            FormTextField(title: "Name", text: $phase.name.orEmpty, prompt: "Work")
            DatePicker("From", selection: $phase.from.planDate, displayedComponents: .date)
                .personalControl()
            Toggle("Until retirement", isOn: $phase.planUntilRetirement)
            if !phase.planUntilRetirement {
                DatePicker("Until", selection: $phase.planUntilDate.planDate, displayedComponents: .date)
                    .personalControl()
            }
        }
        Section {
            PlanNumberRow("Take-home pay", value: pay.perMonth, unit: "/month")
            PlanNumberRow("Real growth", value: $phase.realGrowth, kind: .percent, unit: "%/yr", prompt: "0")
        } header: {
            Text("Income")
        } footer: {
            Text("What reaches your bank account in a month, after income tax and social contributions, in "
                + "\(PlanMoney.todaysMoney(currency)). Growth is a year, above inflation.")
        }
        PlanIssuesSection(issues: issues)
    }
}

/// A pension: its name, the age it starts at and what it pays after tax,
/// from your pension statement.
struct PlanPensionForm: View {
    @Binding var pension: PlanPension
    let issues: [PlanIssue]
    @Environment(\.baseCurrency) private var currency

    var body: some View {
        Section {
            FormTextField(title: "Name", text: $pension.name.orEmpty, prompt: "Pension")
            Stepper("Paid from \(pension.planFromAge)", value: $pension.planFromAge, in: 40...90)
                .personalControl()
            PlanNumberRow("After tax, a month", value: $pension.perYear.perMonth, unit: "/month")
        } header: {
            Text("Pension")
        } footer: {
            Text("From your pension statement, after the tax you expect to pay on it, in "
                + "\(PlanMoney.todaysMoney(currency)).")
        }
        PlanIssuesSection(issues: issues)
    }
}

/// Other income: its name, when it starts (an age, or when you stop
/// working) and stops, and what it pays after tax.
struct PlanIncomeForm: View {
    @Binding var income: PlanIncome
    let issues: [PlanIssue]
    @Environment(\.baseCurrency) private var currency

    var body: some View {
        Section {
            FormTextField(title: "Name", text: $income.name.orEmpty, prompt: "Other income")
            Toggle("From when you stop working", isOn: $income.planFromRetirement)
            if !income.planFromRetirement {
                Stepper("From \(income.planFromAge)", value: $income.planFromAge, in: 18...100)
                    .personalControl()
            }
            Toggle("Stops at an age", isOn: $income.planHasEnd)
            if income.planHasEnd {
                Stepper("Until \(income.planUntilAge)", value: $income.planUntilAge, in: 19...110)
                    .personalControl()
            }
            PlanNumberRow("After tax, a month", value: $income.perYear.perMonth, unit: "/month")
        } header: {
            Text("Other income")
        } footer: {
            Text("Rent, a side business, an annuity, or part-time work once you stop your main job, after tax, in "
                + "\(PlanMoney.todaysMoney(currency)). Unlike work, it doesn't stop when you retire.")
        }
        PlanIssuesSection(issues: issues)
    }
}

/// A contribution into an account, paid every year while working (until
/// retirement or a date) or once, in a year.
struct PlanContributionForm: View {
    @Binding var contribution: PlanContribution
    let issues: [PlanIssue]
    @Environment(LibraryStore.self) private var library
    @Environment(\.baseCurrency) private var currency

    var body: some View {
        let accounts = PlanEditing.contributionAccounts(in: library.library)
        Section {
            Picker("Into", selection: $contribution.account) {
                if !accounts.contains(where: { $0.id == contribution.account }) {
                    Text(contribution.account.rawValue).tag(contribution.account)
                }
                ForEach(accounts) { account in
                    Text(account.name).tag(account.id)
                }
            }
            .personalControl()
        } header: {
            Text("Contribution")
        } footer: {
            Text("Paid into the account, and drawn once it's available (Available from age on the account). The "
                + "rest of your savings goes to the money you can draw.")
        }
        Section {
            Picker("Paid", selection: $contribution.planIsOneOff) {
                Text("Every month").tag(false)
                Text("Once").tag(true)
            }
            .pickerStyle(.segmented)
            if contribution.planIsOneOff {
                PlanNumberRow("Amount", value: $contribution.planAmount)
                Stepper("In \(String(contribution.planYear))", value: $contribution.planYear, in: 2_000...2_150)
                    .personalControl()
            } else {
                PlanNumberRow("A month", value: $contribution.perYear.perMonth, unit: "/month")
                Toggle("Until retirement", isOn: $contribution.planUntilRetirement)
                if !contribution.planUntilRetirement {
                    DatePicker("Until", selection: $contribution.planUntilDate.planDate, displayedComponents: .date)
                        .personalControl()
                }
            }
        } header: {
            Text("Amount")
        } footer: {
            Text("In \(PlanMoney.todaysMoney(currency)).")
        }
        Section {
            Toggle("Paid on top of your pay", isOn: $contribution.planOnTopOfPay)
        } footer: {
            Text("On for money that never reaches your bank account, such as what your employer pays into a "
                + "pension. Off, it comes out of your take-home pay.")
        }
        PlanIssuesSection(issues: issues)
    }
}

/// A one-off event: money in (a windfall, an inheritance) or an expense,
/// by age or year, with the chance it happens.
struct PlanEventForm: View {
    @Binding var event: PlanEvent
    let issues: [PlanIssue]

    private var whenLabel: String {
        event.planByAge ? "At \(event.planWhen)" : "In \(String(event.planWhen))"
    }

    var body: some View {
        Section("Event") {
            FormTextField(title: "Name", text: $event.name)
            Picker("Type", selection: $event.planType) {
                ForEach(PlanEventType.allCases, id: \.self) { type in
                    Text(type.title).tag(type)
                }
            }
            PlanNumberRow("Amount", value: $event.planSize)
        }
        Section {
            Picker("Set by", selection: $event.planByAge) {
                Text("Age").tag(true)
                Text("Year").tag(false)
            }
            .pickerStyle(.segmented)
            Stepper(whenLabel, value: $event.planWhen, in: event.planByAge ? 18...110 : 2_000...2_150)
                .personalControl()
            Picker("Month", selection: $event.month) {
                Text("Any").tag(Int?.none)
                ForEach(1...12, id: \.self) { month in
                    Text(Calendar.current.standaloneMonthSymbols[month - 1]).tag(Int?.some(month))
                }
            }
            .personalControl()
        } header: {
            Text("When")
        } footer: {
            Text("With a month, a plan that starts during the event's year knows whether it's still ahead.")
        }
        if event.planType != .expense {
            Section {
                PlanNumberRow("Chance it happens", value: $event.planProbability, kind: .percent, unit: "%")
            } footer: {
                Text("Each simulated future draws whether it happens; the expected path includes it from 50%.")
            }
        }
        PlanIssuesSection(issues: issues)
    }
}

// MARK: - Spending

/// Spending while working, a month, with what a month of the last year cost
/// on average, which one tap takes (UI.md, "The editors").
struct PlanWorkingSpendingForm: View {
    @Binding var spending: PlanSpending
    /// The plan it's for, whose own costs the average leaves out.
    let plan: PlanDocument
    @Environment(SpendingStore.self) private var spendingStore
    @Environment(\.baseCurrency) private var currency
    @Environment(\.locale) private var locale

    var body: some View {
        Section {
            PlanNumberRow("A month", value: $spending.working.perMonth, unit: "/month")
        } footer: {
            Text("In \(PlanMoney.todaysMoney(currency)).")
        }
        if let month = spendingStore.averageMonth(for: plan), month.offered > 0 {
            Section {
                LabeledContent {
                    AmountSentenceText(.amount(amount(month.offered)))
                } label: {
                    Text("Your average month")
                }
                if spending.working != month.offered * 12 {
                    Button("Use This Amount") { spending.setWorking(from: month) }
                }
            } footer: {
                AmountSentenceText(AverageMonthWords.note(month, goesAlong: spending.working == spending.retired,
                                                          amount: amount, locale: locale))
            }
        }
    }

    private func amount(_ value: Decimal) -> String {
        AmountFormat.amount(value, currency: currency, locale: locale)
    }
}

/// What the plan says about an average month (`AverageMonth`).
enum AverageMonthWords {
    /// What it's from, what it leaves out, and whether spending in
    /// retirement goes along.
    static func note(_ month: AverageMonth, goesAlong: Bool, amount: (Decimal) -> String,
                     locale: Locale) -> AmountSentence {
        var note: AmountSentence = "What you spent in \(period(month.months, locale: locale)), a month on average."
        if month.leftOut.rounded(scale: 0) > 0 {
            note += " Without \(amount: amount(month.leftOut)) a month that your plan counts apart, such as a cost "
            note += "with an end or payments on a loan."
        }
        if goesAlong { note += " Spending in retirement goes along, as it's the same now." }
        return note
    }

    /// "the 12 months to Dec 2026", or "8 of the 12 months to Dec 2026" when
    /// some are left out.
    static func period(_ months: [YearMonth], locale: Locale) -> String {
        guard let first = months.first, let last = months.last else { return "" }
        let end = AmountFormat.monthAndYear(last.firstDay, locale: locale)
        let all = (last.year - first.year) * 12 + last.month - first.month + 1
        return all == months.count ? "the \(all) months to \(end)" : "\(months.count) of the \(all) months to \(end)"
    }
}

/// Spending in retirement, a month, which later phases spend a share of.
struct PlanRetiredSpendingForm: View {
    @Binding var spending: PlanSpending
    @Environment(\.baseCurrency) private var currency

    var body: some View {
        Section {
            PlanNumberRow("A month", value: $spending.retired.perMonth, unit: "/month")
        } footer: {
            Text("In \(PlanMoney.todaysMoney(currency)). Later phases spend a share of it.")
        }
    }
}

/// Flexible spending (UI.md, "The editors"): a switch, and when it's on, how
/// much a cut takes, the floor (also in money), and the guardrails. Fields
/// left empty take the defaults their prompts show.
struct PlanFlexibleSpendingForm: View {
    @Binding var spending: PlanSpending
    @Environment(\.baseCurrency) private var currency
    @Environment(\.locale) private var locale

    var body: some View {
        Section {
            Toggle("Flexible spending", isOn: $spending.planFlexibleOn)
        } footer: {
            Text(PlanEditing.flexibleExplanation)
        }
        if spending.planFlexibleOn {
            Section {
                PlanNumberRow("Cut by", value: $spending.planFlexibleCut, kind: .percent, unit: "%", prompt: "10")
                PlanNumberRow("Never below", value: $spending.planFlexibleFloor, kind: .percent, unit: "%",
                              prompt: "80")
            } footer: {
                AmountSentenceText("Of the plan's spending in retirement: \(amount: floorAmount)/yr.")
            }
            Section {
                PlanNumberRow("Cut when it rises by", value: $spending.planFlexibleUpperGuardrail, kind: .percent,
                              unit: "%", prompt: "20")
                PlanNumberRow("Restore when it falls by", value: $spending.planFlexibleLowerGuardrail,
                              kind: .percent, unit: "%", prompt: "20")
            } header: {
                Text("Guardrails")
            } footer: {
                Text(PlanEditing.guardrailsExplanation)
            }
        }
    }

    /// The floor in money, hidden with the eye.
    private var floorAmount: String {
        AmountFormat.amount(spending.planFlexibleFloorAmount, currency: currency, locale: locale)
    }
}

/// A later phase of spending in retirement: from an age, a share of what
/// the plan spends in retirement.
struct PlanSpendingPhaseForm: View {
    @Binding var phase: SpendingPhase

    var body: some View {
        Section {
            Stepper("From \(phase.fromAge)", value: $phase.fromAge, in: 40...110)
                .personalControl()
            PlanNumberRow("Share of spending", value: $phase.factor, kind: .percent, unit: "%")
        } footer: {
            Text("From an age, a share of what you spend in retirement.")
        }
    }
}

#Preview("Work phase") {
    PlanItemEditor("Work phase", item: PreviewLibrary.library.plans["base"]!.work[1], onSave: { _ in }) { phase in
        PlanWorkPhaseForm(phase: phase, issues: [])
    }
    .previewEnvironment()
}

#Preview("Flexible spending") {
    PlanItemEditor("Flexible spending", item: PreviewLibrary.library.plans["base"]!.spending, onSave: { _ in }) {
        PlanFlexibleSpendingForm(spending: $0)
    }
    .previewEnvironment()
}
