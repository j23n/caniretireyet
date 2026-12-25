import CloudSync
import Model
import Planner
import SwiftUI

/// *Make your date firmer* (UI.md, "Today"): first launch's date stands on a
/// few rough numbers, and this is what makes it firmer, the bank's file
/// first, since it replaces two guesses at once: what you earn and what you
/// spend. It shows after first launch, until *Hide This* or until nothing
/// that makes the date firmer is left: a home and debts don't move it, and
/// not everyone has them.
struct FirmerDateCard: View {
    /// What makes the date firmer, in this order.
    enum Step: Hashable {
        case bankFile, brokerFile, retiredSpending, home, note
    }

    /// A step that applies, and whether it's done.
    struct Item: Hashable, Identifiable {
        var step: Step
        var isDone: Bool
        var id: Step { step }
    }

    let plan: PlanDocument?

    @Environment(LibraryStore.self) private var library
    @Environment(AppPreferences.self) private var preferences
    @Environment(NoteStore.self) private var notes
    @Environment(AppNavigation.self) private var navigation
    @State private var opened: OpenedSheet?
    @State private var notesNotAllowed = false

    private enum OpenedSheet: Hashable, Identifiable {
        case retiredSpending(PlanID), home
        var id: Self { self }
    }

    var body: some View {
        let steps = Self.steps(library: library.library, plan: plan, sendsNote: preferences.notes.monthly)
        let next = steps.first { !$0.isDone }?.step
        if Self.isShown(library: library.library, preferences: preferences) {
            Card("Make your date firmer") {
                VStack(alignment: .leading, spacing: Metrics.l) {
                    Text("It stands on a few rough numbers so far.")
                        .font(.app(.body))
                        .foregroundStyle(Palette.secondaryInk)
                    ForEach(steps) { item in
                        row(item.step, isDone: item.isDone, isNext: item.step == next)
                    }
                    Button("Hide This") { preferences.showsFirmerDate = false }
                        .buttonStyle(.borderless)
                        .font(.app(.footnote))
                }
            }
            .sheet(item: $opened) { sheet in
                switch sheet {
                case .retiredSpending(let id): RetiredSpendingSheet(planID: id)
                case .home: HomeAndDebtsSheet()
                }
            }
        }
    }

    // MARK: What's on it

    /// Whether Today shows it (``AppPreferences/showsFirmerDate``) and
    /// something on it is left to do.
    static func isShown(library: Library, preferences: AppPreferences) -> Bool {
        guard preferences.showsFirmerDate ?? !library.openStartingEstimates.isEmpty else { return false }
        return steps(library: library, plan: library.settings.mainPlan.flatMap { library.plans[$0] },
                     sendsNote: preferences.notes.monthly).contains { !$0.isDone && $0.step != .home }
    }

    /// The steps that apply to `library`, each with whether it's done. The
    /// broker's file comes once the bank's is in, while the investments or
    /// the pension are still rough.
    static func steps(library: Library, plan: PlanDocument?, sendsNote: Bool) -> [Item] {
        let hasBankFile = library.months.values.contains { !$0.lines.isEmpty }
        let roughKinds = Set(library.openStartingEstimates.map(\.kind))
        let homeKinds: Set<AccountKind> = [.property, .mortgage, .loan]
        var items = [Item(step: .bankFile, isDone: hasBankFile)]
        if hasBankFile, !roughKinds.isDisjoint(with: [.other, .pensionFund]) {
            items.append(Item(step: .brokerFile, isDone: false))
        }
        // Someone who has stopped working has one spending.
        if let plan, !plan.work.isEmpty {
            items.append(Item(step: .retiredSpending, isDone: plan.spending.retired != plan.spending.working))
        }
        let hasHome = library.accounts.values.contains { homeKinds.contains($0.kind) && !$0.isClosed }
        items.append(Item(step: .home, isDone: hasHome))
        items.append(Item(step: .note, isDone: sendsNote))
        return items
    }

    static func title(_ step: Step) -> String {
        switch step {
        case .bankFile: "Bring in a bank statement"
        case .brokerFile: "Bring in your broker's file"
        case .retiredSpending: "Spending once you stop"
        case .home: "Home, mortgage and debts"
        case .note: "A note each month"
        }
    }

    static func detail(_ step: Step) -> String {
        switch step {
        case .bankFile: "A CSV file from your bank replaces two guesses: what you earn and what you spend."
        case .brokerFile: "It replaces the rough amount for your investments with what you hold."
        case .retiredSpending: "Often it isn't what you spend today."
        case .home: "They count in your net worth. The date stays."
        case .note: "It says when it's time for your check-in."
        }
    }

    // MARK: Rows

    private func row(_ step: Step, isDone: Bool, isNext: Bool) -> some View {
        HStack(alignment: .top, spacing: Metrics.m) {
            Image(systemName: isDone ? "checkmark.circle.fill" : "circle.dashed")
                .font(.app(.title3))
                .foregroundStyle(isDone ? Palette.good : Palette.mutedInk)
                .accessibilityLabel(Text(isDone ? "Done" : "To do"))
            VStack(alignment: .leading, spacing: Metrics.xs) {
                Text(verbatim: Self.title(step))
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(isDone ? Palette.secondaryInk : Palette.ink)
                if !isDone {
                    Text(verbatim: Self.detail(step))
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                    if step == .note, notesNotAllowed {
                        Text("Notifications are off for this app. Turn them on in the system's settings first.")
                            .font(.app(.footnote))
                            .foregroundStyle(Palette.warning)
                    }
                    button(step, isNext: isNext)
                        .padding(.top, Metrics.xs)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    @ViewBuilder
    private func button(_ step: Step, isNext: Bool) -> some View {
        let button = Button(Self.action(step)) { start(step) }
            .disabled(step != .note && !library.canEdit)
        if isNext {
            button.buttonStyle(.borderedProminent)
        } else {
            button.buttonStyle(.bordered)
        }
    }

    static func action(_ step: Step) -> String {
        switch step {
        case .bankFile, .brokerFile: "Choose File…"
        case .retiredSpending: "Set It"
        case .home: "Add Them"
        case .note: "Turn On"
        }
    }

    private func start(_ step: Step) {
        switch step {
        case .bankFile, .brokerFile: navigation.startImport()
        case .retiredSpending: if let plan { opened = .retiredSpending(plan.id) }
        case .home: opened = .home
        case .note:
            Task {
                var settings = preferences.notes
                settings.monthly = true
                notesNotAllowed = await !notes.apply(settings)
            }
        }
    }
}

// MARK: - Its sheets

/// *Spending once you stop*: a slider that shows what it does to your last
/// Monday before the plan has it (``PlanTrialPage``).
private struct RetiredSpendingSheet: View {
    let planID: PlanID

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlanTrialPage("Spending Once You Stop", planID: planID) { RetiredSpendingCards(plan: $0) }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { dismiss() }
                    }
                }
        }
        #if os(macOS)
        .frame(minWidth: 480, minHeight: 520)
        #endif
    }
}

private struct RetiredSpendingCards: View {
    /// The plan, with the change being tried.
    let plan: PlanDocument

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(TrialStore.self) private var trials

    var body: some View {
        let perMonth = (plan.spending.retired / 12).rounded(scale: 0)
        let working = library.library.plans[plan.id]?.spending.working ?? plan.spending.working
        LastMondayCard(change: .of(plan.id, trials: trials, plans: plans, library: library), note: nil)
        Card {
            MonthlySlider(title: "A month, in today's money", amount: perMonth,
                          limit: MonthlySlider.limit(for: working / 12)) { amount in
                trials.change(plan.id) { $0.spending.retired = amount * 12 }
            }
            .privacySensitiveInFeedback()
            Text("Without the way to work, but with more free days. A mortgage may be paid off by then.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .disabled(!library.canEdit)
    }
}

/// *Home, mortgage and debts*: rough amounts that become estimates of their
/// own, as first launch's do. Plans leave them out, so the date stays.
private struct HomeAndDebtsSheet: View {
    @Environment(LibraryStore.self) private var library
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var answers = StarterAnswers()
    @State private var isSaving = false
    @State private var problem: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    row("What your home is worth", value: $answers.home)
                    if answers.asksForMortgage {
                        row("What you still owe on it", value: $answers.mortgage)
                    }
                    row("Other debts", value: $answers.otherDebts)
                } footer: {
                    Text("Rough numbers are fine. They count in your net worth, and your plan leaves them out.")
                }
                if answers.hasNegativeAmount {
                    PlanIssueLine(message: "Amounts can't be negative. Type what you owe as a plain number.",
                                  isError: true)
                }
                if let problem {
                    StatusBanner(.error, "They weren't added", message: problem, personal: .message)
                }
            }
            .formStyle(.grouped)
            .navigationTitle("Home, Mortgage and Debts")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { Task { await add() } }
                        .disabled(isSaving || answers.hasNegativeAmount || !hasAmount)
                }
            }
        }
        #if os(macOS)
        .frame(minWidth: 440, minHeight: 320)
        #else
        .presentationDetents([.medium, .large])
        #endif
    }

    private var hasAmount: Bool {
        (answers.home ?? 0) > 0 || (answers.otherDebts ?? 0) > 0
    }

    private func row(_ title: String, value: Binding<Decimal?>) -> some View {
        LabeledContent(title) {
            HStack(spacing: Metrics.xs) {
                Text(verbatim: AmountFormat.symbol(for: library.baseCurrency, locale: locale))
                    .foregroundStyle(Palette.secondaryInk)
                PlanNumberField(title, value: value, prompt: "0", isOptional: true)
                    .frame(maxWidth: 130)
            }
        }
    }

    private func add() async {
        isSaving = true
        defer { isSaving = false }
        do {
            try await library.addStartingEstimates(answers, plan: nil, on: library.latestCheckIn ?? library.asOfDate)
            dismiss()
        } catch {
            problem = LibraryStore.describe(error)
        }
    }
}

#Preview("Make your date firmer") {
    ScrollView {
        FirmerDateCard(plan: PreviewLibrary.library.settings.mainPlan.flatMap { PreviewLibrary.library.plans[$0] })
            .padding()
    }
    .background(Palette.page)
    .previewEnvironment()
}
