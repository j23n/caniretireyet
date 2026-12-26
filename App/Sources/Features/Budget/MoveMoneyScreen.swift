import Model
import SwiftUI
import Tracker

/// Moving money from one job to another (UI.md, "Giving pay a job"): what a
/// category went over comes from another, from the cushion or from pay, and what's kept can go somewhere else.
struct MoveMoneyScreen: View {
    let move: MoneyMove

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var choice: Choice?
    @State private var amount: Decimal?
    @State private var error: String?

    enum Choice: Hashable {
        case job(JobTarget)
        /// The pay that waits for a job, or else the next one: what's over
        /// stays over until pay fills it up.
        case pay
    }

    var body: some View {
        let words = PayJobWords(library: library, budgets: budgets, locale: locale)
        if let plan = budgets.payPlan {
            if words.isPersonal(target) {
                content(plan, words: words).personalNavigationTitle(words.name(target), hidden: "Move Money")
            } else {
                content(plan, words: words).navigationTitle(Text(verbatim: words.name(target)))
            }
        } else {
            ContentUnavailableView("Giving pay a job is off", systemImage: AppSymbol.budget)
        }
    }

    private var target: JobTarget {
        switch move {
        case .cover(let target), .take(let target): target
        }
    }

    private var isCover: Bool { if case .cover = move { true } else { false } }

    private func content(_ plan: PayPlan, words: PayJobWords) -> some View {
        let left = plan.left(target)
        let choices = MoneyMoveChoices.of(move, in: plan)
        let chosen = choice ?? MoneyMoveChoices.first(move, in: plan).map(Choice.job) ?? (isCover ? .pay : nil)
        let moved = amount ?? MoneyMoveChoices.amount(move, in: plan)
        let waits = plan.withoutJob.rounded(scale: 0) > 0 ? plan.payMonth : nil
        return ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Card {
                    HStack(spacing: Metrics.m) {
                        EmojiDisc(emoji: words.emoji(target), tint: words.tint(target))
                        AmountSentenceText(isCover ? "\(amount: words.amount(-left)) over" : "\(amount: words.amount(left)) kept")
                            .font(.app(.headline))
                            .foregroundStyle(isCover ? Palette.negative : Palette.ink)
                        Spacer(minLength: Metrics.s)
                        if !isCover {
                            Text("Move").foregroundStyle(Palette.secondaryInk).accessibilityHidden(true)
                            BudgetAmountField(title: "Move", amount: moved) { amount = $0 ?? 0 }
                        }
                    }
                }
                Card(isCover ? "Where should it come from?" : "Where should it go?") {
                    VStack(alignment: .leading, spacing: 0) {
                        if isCover, waits != nil {
                            pay(waits, plan, words, isChosen: chosen == .pay)
                            if !choices.isEmpty { Divider() }
                        }
                        ForEach(choices, id: \.self) { other in
                            if other != choices.first { Divider() }
                            row(.job(other), emoji: words.emoji(other), tint: words.tint(other), name: words.name(other),
                                isPersonal: words.isPersonal(other), detail: after(other, plan, moved, words),
                                isChosen: chosen == .job(other))
                        }
                        if isCover, waits == nil {
                            if !choices.isEmpty { Divider() }
                            pay(waits, plan, words, isChosen: chosen == .pay)
                        }
                    }
                }
            }
            .padding(Metrics.l)
        }
        // In sight however long the list is.
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(alignment: .leading, spacing: Metrics.s) {
                if let error { JobsProblem(text: error) }
                Button { save(moved, chosen, waits: waits != nil) } label: {
                    AmountSentenceText(title(chosen, moved, waits: waits != nil, words: words))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!library.canEdit || chosen == nil || moved <= 0 || !isCover && moved > left.rounded(scale: 0) + 1)
            }
            .padding(.horizontal, Metrics.l)
            .padding(.vertical, Metrics.s)
            .background(Palette.page)
        }
        .background(Palette.page)
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") { dismiss() }
            }
        }
    }

    private func job(_ choice: Choice?) -> JobTarget? {
        if case .job(let target)? = choice { target } else { nil }
    }

    /// The month's pay that has no job yet, or the next pay.
    private func pay(_ waits: YearMonth?, _ plan: PayPlan, _ words: PayJobWords, isChosen: Bool) -> some View {
        row(.pay, emoji: "💵", tint: CategoryTint(.green), name: waits.map(words.pay) ?? "The next pay",
            isPersonal: waits != nil,
            detail: waits == nil ? "It stays over until then" : "\(amount: words.amount(plan.withoutJob)) has no job yet",
            isChosen: isChosen)
    }

    private func title(_ chosen: Choice?, _ moved: Decimal, waits: Bool, words: PayJobWords) -> AmountSentence {
        if chosen == .pay { return waits ? "Give It a Job" : "Leave It for the Next Pay" }
        return moved > 0 ? "Move \(amount: words.amount(moved))" : "Move"
    }

    /// "145 € left, 116 € after", "42 € over, 0 € after".
    private func after(_ other: JobTarget, _ plan: PayPlan, _ moved: Decimal, _ words: PayJobWords) -> AmountSentence {
        var sentence = words.standing(other, in: plan)
        guard moved > 0 else { return sentence }
        let after = isCover ? plan.left(other) - moved : plan.left(other) + moved
        sentence += after.rounded(scale: 0) < 0 ? ", \(amount: words.amount(-after)) over after"
            : ", \(amount: words.amount(after)) after"
        return sentence
    }

    private func row(_ value: Choice, emoji: String, tint: CategoryTint, name: String, isPersonal: Bool,
                     detail: AmountSentence, isChosen: Bool) -> some View {
        Button { choice = value } label: {
            HStack(spacing: Metrics.m) {
                EmojiDisc(emoji: emoji, tint: tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: name)
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback(isPersonal)
                    AmountSentenceText(detail)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Metrics.s)
                Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
                    .font(.app(.title3))
                    .foregroundStyle(isChosen ? Palette.accent : Palette.mutedInk)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, Metrics.s)
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(isChosen ? .isSelected : [])
        }
        .buttonStyle(.plain)
    }

    private func save(_ moved: Decimal, _ chosen: Choice?, waits: Bool) {
        guard let other = job(chosen) else {
            // Giving the pay its jobs fills up what's over first.
            if waits { navigation.budgetSheet = .giveJobs } else { dismiss() }
            return
        }
        do {
            try isCover ? budgets.move(moved, from: other, to: target) : budgets.move(moved, from: target, to: other)
            dismiss()
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

/// Where money can come from, or go to.
enum MoneyMoveChoices {
    static func of(_ move: MoneyMove, in plan: PayPlan) -> [JobTarget] {
        switch move {
        case .cover(let target):
            let amount = max(0, -plan.left(target))
            // What has enough, the most first, then what's kept, the cushion last.
            let spending = plan.spending.filter { $0.target != target && $0.left >= amount }
                .sorted { $1.left < $0.left }.map(\.target)
            let kept = plan.kept.filter { $0.target != target && $0.left >= amount }.map(\.target)
            return Array(spending.prefix(4)) + kept + (plan.cushion >= amount ? [.cushion] : [])
        case .take(let target):
            return (plan.overspent + plan.kept + plan.spending.filter { $0.over == 0 }).map(\.target)
                .filter { $0 != target } + (target == .cushion ? [] : [.cushion])
        }
    }

    /// What's chosen when the page opens: pay that waits comes before taking
    /// from another job, and money moves elsewhere on its own only to what's
    /// over.
    static func first(_ move: MoneyMove, in plan: PayPlan) -> JobTarget? {
        switch move {
        case .cover: plan.isWaiting ? nil : of(move, in: plan).first
        case .take(let target): plan.overspent.first { $0.target != target && $0.over.rounded(scale: 0) > 0 }?.target
        }
    }

    /// The amount until one is typed: what's over, as far as there's money
    /// for it. Choosing another place keeps it.
    static func amount(_ move: MoneyMove, in plan: PayPlan) -> Decimal {
        switch move {
        case .cover(let target): max(0, -plan.left(target))
        case .take(let target): max(0, min(plan.left(target), first(move, in: plan).map { -plan.left($0) } ?? 0))
        }
    }
}

#Preview("Cover what’s over") {
    NavigationStack { MoveMoneyScreen(move: .take(.cushion)) }.previewEnvironment(PreviewLibrary.withPayJobs(given: true))
}
