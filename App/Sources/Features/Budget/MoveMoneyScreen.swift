import Model
import SwiftUI
import Tracker

/// Moving money from one job to another (UI.md, "Giving pay a job"): what a
/// category went over comes from another, from the cushion or from the next
/// pay, and what's kept can go somewhere else.
struct MoveMoneyScreen: View {
    let move: MoneyMove

    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var choice: Choice?
    @State private var amount: Decimal?
    @State private var error: String?

    enum Choice: Hashable {
        case job(JobTarget)
        /// What's over stays over until pay fills it up.
        case nextPay
    }

    var body: some View {
        let words = PayJobWords(library: library, budgets: budgets, locale: locale)
        if let plan = budgets.payPlan {
            content(plan, words: words)
                .navigationTitle(target == .cushion ? Text("Cushion") : Text(verbatim: words.name(target)))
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
        let moved = amount ?? (isCover ? max(0, -left) : max(0, left))
        let choices = MoneyMoveChoices.of(move, in: plan, amount: moved)
        let chosen = choice ?? choices.first.map(Choice.job) ?? (isCover ? .nextPay : nil)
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
                        ForEach(choices, id: \.self) { other in
                            if other != choices.first { Divider() }
                            row(.job(other), emoji: words.emoji(other), tint: words.tint(other), name: words.name(other),
                                isPersonal: words.isPersonal(other), detail: after(other, plan, moved, words),
                                isChosen: chosen == .job(other))
                        }
                        if isCover {
                            if !choices.isEmpty { Divider() }
                            row(.nextPay, emoji: "💵", tint: CategoryTint(.green), name: "The next pay", isPersonal: false,
                                detail: plan.withoutJob >= 1 ? "\(amount: words.amount(plan.withoutJob)) is waiting for a job"
                                    : "It stays over until then",
                                isChosen: chosen == .nextPay)
                        }
                    }
                }
                Button { save(moved, chosen) } label: {
                    AmountSentenceText(chosen == .nextPay ? "Leave It for the Next Pay" : "Move \(amount: words.amount(moved))")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .disabled(!library.canEdit || chosen == nil || moved <= 0 || !isCover && moved > left.rounded(scale: 0) + 1)
                if let error { JobsProblem(text: error) }
            }
            .padding(Metrics.l)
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

    /// "145 € left, 116 € after".
    private func after(_ other: JobTarget, _ plan: PayPlan, _ moved: Decimal, _ words: PayJobWords) -> AmountSentence {
        let left = plan.left(other)
        let after = isCover ? left - moved : left + moved
        return "\(amount: words.amount(left)) left, \(amount: words.amount(after)) after"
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

    private func save(_ moved: Decimal, _ chosen: Choice?) {
        guard case .job(let other)? = chosen else { return dismiss() }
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
    static func of(_ move: MoneyMove, in plan: PayPlan, amount: Decimal) -> [JobTarget] {
        switch move {
        case .cover(let target):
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
}

#Preview("Cover what’s over") {
    NavigationStack { MoveMoneyScreen(move: .take(.cushion)) }.previewEnvironment(PreviewLibrary.withPayJobs(given: true))
}
