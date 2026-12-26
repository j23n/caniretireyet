import Model
import SwiftUI
import Tracker

/// Budget's latest month while pay gets a job (UI.md, "Giving pay a job"):
/// what's in the accounts, what waits for a job, what's left to spend and
/// what's kept.
struct PayPlanCards: View {
    let plan: PayPlan
    let month: BudgetMonth
    let result: BudgetResult?
    let words: PayJobWords
    /// Whether giving jobs is beside the page already.
    let givesBeside: Bool
    let back: (() -> Void)?
    let on: (() -> Void)?

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        Card {
            PeriodTitle(title: words.budget.month(month.month), line: words.standing(plan), color: standingColor,
                        previous: "Previous month", next: "Next month", back: back, on: on)
            BudgetStrip(pieces: words.pieces(plan), whole: plan.balance.amount)
            LineOrStack(balance, asOf, spread: true)
            if let result {
                AmountSentenceText(words.budget.summary(spentOf: result))
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if plan.payMonth != nil, plan.withoutJob.rounded(scale: 0) != 0 { waiting }
        card("Left to spend", note: filled, jobs: plan.spending, total: plan.leftToSpend)
        card("Kept", jobs: plan.kept.filter { $0.left != 0 || $0.savesUp } + [PayPlan.Job(target: .cushion, left: plan.cushion)],
             total: plan.kept.reduce(plan.cushion) { $0 + $1.left })
    }

    private var standingColor: Color {
        if plan.overspent.contains(where: { $0.over.rounded(scale: 0) > 0 }) { return Palette.negative }
        return plan.withoutJob.rounded(scale: 0) == 0 ? Palette.positive : Palette.secondaryInk
    }

    /// Why the categories are full right after a month's spending.
    private var filled: String? {
        guard !plan.isWaiting, !plan.given.isEmpty, let month = plan.payMonth else { return nil }
        return "\(words.pay(month)) filled these up for what you spend next."
    }

    private var balance: some View {
        HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
            AmountText(plan.balance.amount, tabular: false)
                .font(.figure)
                .foregroundStyle(Palette.ink)
            Text(verbatim: words.place(plan.balance))
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback()
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var asOf: some View {
        if let day = words.asOf(plan.balance) {
            Text(verbatim: day)
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback()
        }
    }

    /// The pay without a job, and *Give It a Job* where that isn't beside it.
    private var waiting: some View {
        let open = plan.withoutJob.rounded(scale: 0)
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: "💵", tint: CategoryTint(.green))
            VStack(alignment: .leading, spacing: 2) {
                AmountSentenceText(open < 0 ? "\(amount: words.amount(-plan.withoutJob)) too much was given"
                    : plan.given.isEmpty && plan.withoutJob == plan.pay ? "\(amount: words.amount(plan.withoutJob)) came in"
                    : "\(amount: words.amount(plan.withoutJob)) has no job yet")
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                if let month = plan.payMonth {
                    Text(verbatim: words.pay(month))
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                        .privacySensitiveInFeedback()
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            if !givesBeside { button.disabled(!library.canEdit) }
        }
        .onCard()
    }

    /// Prominent while new pay waits, plain for what was left on purpose.
    @ViewBuilder
    private var button: some View {
        if plan.isWaiting {
            Button("Give It a Job") { navigation.budgetSheet = .giveJobs }.buttonStyle(.borderedProminent)
        } else {
            Button("Change") { navigation.budgetSheet = .giveJobs }.buttonStyle(.bordered)
        }
    }

    private func card(_ title: String, note: String? = nil, jobs: [PayPlan.Job], total: Decimal) -> some View {
        Card {
            if let note {
                Text(verbatim: note)
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                    .privacySensitiveInFeedback()
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(jobs) { job in
                    if job.id != jobs.first?.id { Divider() }
                    PayJobRow(job: job, words: words)
                }
            }
        } header: {
            SectionHeader(title) {
                AmountText(total)
                    .font(.app(.headline))
                    .foregroundStyle(Palette.ink)
            }
        }
    }
}

/// A job: what's left for it, of what it gets, and *Cover* when it's over. A
/// category opens its page; what's kept opens where to move it.
private struct PayJobRow: View {
    let job: PayPlan.Job
    let words: PayJobWords

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation

    private var isOver: Bool { job.over.rounded(scale: 0) > 0 }

    var body: some View {
        HStack(spacing: Metrics.m) {
            Button { navigation.budgetSheet = sheet } label: { label }
                .buttonStyle(.plain)
                .accessibilityHint(opensCategory ? "Shows its months and transactions" : "Moves some of it")
            if isOver {
                Button("Cover") { navigation.budgetSheet = .move(.cover(job.target)) }
                    .buttonStyle(.bordered)
                    .disabled(!library.canEdit)
                    .accessibilityLabel(Text(verbatim: "Cover \(words.name(job.target))"))
            }
        }
        .padding(.vertical, Metrics.s)
    }

    private var opensCategory: Bool {
        switch job.target {
        case .group, .everythingElse: true
        default: false
        }
    }

    private var sheet: BudgetSheet {
        switch job.target {
        case .group(let id): .category(id)
        case .everythingElse: .category(nil)
        default: .move(.take(job.target))
        }
    }

    private var label: some View {
        let tint = words.tint(job.target)
        return HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: words.emoji(job.target), tint: tint)
            VStack(alignment: .leading, spacing: 4) {
                LineOrStack(
                    Text(verbatim: words.name(job.target))
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                        .privacySensitiveInFeedback(words.isPersonal(job.target)),
                    figure.lineLimit(1), spread: true)
                if let share {
                    BudgetRowBar(bar: isOver ? (0, 1) : (share, 0), color: tint.accent)
                }
            }
            if !isOver { RowChevron() }
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// What it's full at, or gets a month.
    private var of: Decimal? {
        switch job.target {
        case .group where job.savesUp: job.fullAt
        case .group, .everythingElse: job.monthly.flatMap { $0 > 0 ? $0 : nil }
        default: nil
        }
    }

    private var share: Double? {
        if isOver { return 1 }
        return of.map { max(0, min(1, (job.left / $0).doubleValue)) }
    }

    @ViewBuilder
    private var figure: some View {
        if isOver {
            AmountSentenceText("\(amount: words.amount(job.over)) over")
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.negative)
        } else {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.xs) {
                AmountText(job.left)
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.ink)
                if let of {
                    AmountSentenceText("of \(amount: words.amount(of))")
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .font(.app(.subheadline))
            .monospacedDigit()
        }
    }
}

#Preview("Budget, with pay given a job") {
    NavigationStack { BudgetScreen() }.previewEnvironment(PreviewLibrary.withPayJobs(given: true))
}
