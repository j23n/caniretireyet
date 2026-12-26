import Model
import Planner
import SwiftUI
import Tracker

/// *Give It a Job* (UI.md, "Giving pay a job"): what the latest pay is for,
/// with what each category used filled in already. Nothing is saved until
/// *Done*, and what has no job stays without one.
struct GiveJobsScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var draft: JobsDraft?
    @State private var error: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                if let draft = Binding($draft) {
                    GiveJobsHead(draft: draft)
                    GiveJobsRows(draft: draft)
                    JobsEffect(draft: draft.wrappedValue)
                }
                if let error { JobsProblem(text: error) }
            }
            .padding(Metrics.l)
        }
        .overlay {
            if draft == nil {
                ContentUnavailableView("No pay came in yet", systemImage: AppSymbol.budget,
                                       description: Text("Import a statement with your pay, and you can say what it’s for."))
            }
        }
        .background(Palette.page)
        .navigationTitle("Give It a Job")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Done", action: save)
                    .disabled(draft == nil || !library.canEdit)
            }
        }
        .onAppear { draft = draft ?? budgets.payPlan.flatMap(JobsDraft.init) }
    }

    private func save() {
        guard let draft else { return }
        do {
            try budgets.give(draft.amounts, in: draft.month)
            dismiss()
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

/// The same beside Budget, where there's room, with *Done*.
struct GiveJobsColumn: View {
    let plan: PayPlan

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @State private var draft: JobsDraft?
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            if let draft = Binding($draft) {
                GiveJobsHead(draft: draft) {
                    Button { save(draft.wrappedValue) } label: { Text("Done").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                        .disabled(!library.canEdit)
                }
                if let error { JobsProblem(text: error) }
                GiveJobsRows(draft: draft)
                JobsEffect(draft: draft.wrappedValue)
            }
        }
        // An import or another device changes what there is to give.
        .onChange(of: plan, initial: true) { draft = JobsDraft(plan) }
    }

    private func save(_ draft: JobsDraft) {
        do {
            try budgets.give(draft.amounts, in: draft.month)
            error = nil
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

struct JobsProblem: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .font(.app(.footnote))
            .foregroundStyle(Palette.critical)
            .fixedSize(horizontal: false, vertical: true)
            .privacySensitiveInFeedback()
    }
}

/// What still has no job, the pay as a bar, and the places to put the rest.
private struct GiveJobsHead<Actions: View>: View {
    @Binding var draft: JobsDraft
    @ViewBuilder var actions: Actions

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(\.locale) private var locale

    var body: some View {
        let words = PayJobWords(library: library, budgets: budgets, locale: locale)
        let open = draft.open.rounded(scale: 0)
        Card {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                Text(verbatim: words.pay(draft.month))
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
                LineOrStack(
                    Text(open > 0 ? "Still without a job" : open == 0 ? "All of it has a job" : "More than came in")
                        .font(.app(.headline))
                        .foregroundStyle(open == 0 ? Palette.positive : Palette.ink),
                    AmountText(abs(draft.open), animatesChanges: true)
                        .font(.figure)
                        .foregroundStyle(open < 0 ? Palette.negative : Palette.ink),
                    spread: true)
                    .accessibilityElement(children: .combine)
            }
            BudgetStrip(pieces: pieces(words), whole: max(draft.plan.toGive, draft.amounts.total))
            VStack(alignment: .leading, spacing: Metrics.xs) {
                AmountSentenceText(words.cameIn(draft.plan, month: budgets.month(draft.month)))
                Text(verbatim: note(open, words: words))
                    .privacySensitiveInFeedback()
            }
            .font(.app(.footnote))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            actions
        }
        if open > 0 { rest(words) }
    }

    private func note(_ open: Decimal, words: PayJobWords) -> String {
        if open == 0 { return "Nothing left to place." }
        return open > 0 ? "What you leave without a job stays \(words.place(draft.plan.balance))."
            : "Take some back, or let the cushion pay for it."
    }

    private func pieces(_ words: PayJobWords) -> [BudgetStrip.Piece] {
        (draft.plan.jobs.map(\.target) + [.cushion]).map {
            BudgetStrip.Piece(id: "\($0)", amount: draft.amounts[$0], color: words.tint($0).accent)
        }
    }

    /// *The last 638 €*: all of it goes to one place.
    private func rest(_ words: PayJobWords) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                AmountSentenceText("The last \(amount: words.amount(draft.open))")
                    .font(.cardTitle)
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                Text("Put all of it in one place, or use + below.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Metrics.s), count: 2), spacing: Metrics.s) {
                ForEach(draft.places, id: \.self) { target in
                    let tint = words.tint(target)
                    Button { draft.putRest(on: target) } label: {
                        HStack(spacing: Metrics.xs) {
                            Text(verbatim: words.emoji(target)).accessibilityHidden(true)
                            Text(verbatim: words.name(target))
                                .lineLimit(1)
                                .privacySensitiveInFeedback(words.isPersonal(target))
                        }
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(tint.ink)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .padding(.horizontal, Metrics.s)
                        .background(tint.surface, in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "Put the rest in \(words.name(target))"))
                }
            }
        }
    }
}

extension GiveJobsHead where Actions == EmptyView {
    init(draft: Binding<JobsDraft>) {
        self.init(draft: draft) { EmptyView() }
    }
}

/// *Back to its budget* and *Kept*, each with its amounts.
private struct GiveJobsRows: View {
    @Binding var draft: JobsDraft

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(\.locale) private var locale

    var body: some View {
        let words = PayJobWords(library: library, budgets: budgets, locale: locale)
        let plan = draft.plan
        section("Back to its budget", note: "What was used goes back in. It’s filled in already.",
                plan.spending, step: 10, words: words)
        section("Kept", note: "Your plan counts on this money, so the date stays.",
                plan.kept + [PayPlan.Job(target: .cushion, left: plan.cushion)], step: 50, words: words)
    }

    private func section(_ title: String, note: LocalizedStringKey, _ jobs: [PayPlan.Job], step: Decimal,
                         words: PayJobWords) -> some View {
        Card {
            Text(note)
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(jobs) { job in
                    if job.id != jobs.first?.id { Divider() }
                    let amount = draft.amounts[job.target]
                    AmountStepRow(emoji: words.emoji(job.target), tint: words.tint(job.target),
                                  name: words.name(job.target), isPersonal: words.isPersonal(job.target),
                                  detail: words.detail(job, giving: amount),
                                  detailColor: job.over.rounded(scale: 0) > 0 ? Palette.negative : Palette.secondaryInk,
                                  amount: amount, minimum: draft.minimum(of: job.target)) { up in
                        draft.step(job.target, up: up, by: step)
                    } type: { typed in
                        // What it was, rounded, is what it was.
                        if typed != amount.rounded(scale: 0) { draft.amounts[job.target] = typed }
                    }
                    .padding(.vertical, Metrics.s)
                }
            }
            .disabled(!library.canEdit)
        } header: {
            SectionHeader(title) {
                AmountText(jobs.reduce(0) { $0 + draft.amounts[$1.target] }, animatesChanges: true)
                    .font(.app(.headline))
                    .foregroundStyle(Palette.ink)
            }
        }
    }
}

/// Your last Monday when the jobs put more into spending than the budgets,
/// which the plan doesn't count on. It's worked out as a one-off cost.
private struct JobsEffect: View {
    let draft: JobsDraft

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @State private var trials: TrialStore?

    var body: some View {
        if let plan = library.mainPlan ?? library.sortedPlans.first,
           !plan.hasStoppedWork(by: library.asOfDate, birthDate: library.settings.person?.birthDate) {
            let extra = draft.plan.beyondBudget(draft.amounts).rounded(scale: 0)
            VStack(spacing: 0) {
                if let trials {
                    LastMondayCard(change: .of(plan.id, trials: trials, plans: plans, library: library, inMondays: true),
                                   note: extra > 0 ? nil : "Stays where it is. Your plan counts on your budget.")
                }
            }
            .onAppear { trials = trials ?? TrialStore(library: library, plans: plans) }
            .onChange(of: extra, initial: true) { attempt(extra, plan) }
        }
    }

    private func attempt(_ extra: Decimal, _ plan: PlanDocument) {
        let trials = trials ?? TrialStore(library: library, plans: plans)
        self.trials = trials
        let start = plan.startDate(in: library.library, today: library.asOfDate), settings = library.settings
        trials.change(plan.id) { draft in
            draft = plan
            guard extra > 0 else { return }
            let more = SomethingAhead(name: "More than the budget", emoji: "🏷️", rhythm: .once, isIncome: false,
                                      amount: extra, year: start.year, lastYear: nil)
            _ = more.add(to: &draft, start: start, settings: settings)
        }
    }
}

#Preview("Give It a Job") {
    NavigationStack { GiveJobsScreen() }.previewEnvironment(PreviewLibrary.withPayJobs(given: false))
}
