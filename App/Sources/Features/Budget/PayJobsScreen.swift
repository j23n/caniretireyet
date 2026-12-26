import Model
import SwiftUI
import Tracker

/// *Give Pay a Job* (UI.md, "Giving pay a job"): what it is, what the money
/// there is now starts as, and *Start*. While it's on, since when, and
/// *Turn Off*.
struct PayJobsScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @State private var isConfirming = false
    @State private var error: String?

    var body: some View {
        let words = PayJobWords(library: library, budgets: budgets, locale: locale)
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Card {
                    Text("When pay comes in, you say what it’s for")
                        .font(.app(.title3).bold())
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    Text("""
                        Budget then shows what’s left in each category. You don’t plan a month ahead: only money \
                        that’s in your account gets a job.
                        """)
                        .foregroundStyle(Palette.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
                if let jobs = library.settings.payJobs {
                    on(jobs, words: words)
                } else if let start = budgets.payJobsStart {
                    startCard(start.plan, words: words)
                    accounts(start.plan, words: words)
                    note("""
                        The amounts are as new as your last import. You can turn this off again; your budget stays \
                        as it is.
                        """)
                    Button { turnOn() } label: {
                        Text(verbatim: "Start with \(words.budget.month(start.jobs.since))’s Pay").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .disabled(!library.canEdit)
                } else {
                    Card("Your pay isn’t here yet") {
                        Text("Import a statement of the account your pay goes to, and start with it.")
                            .foregroundStyle(Palette.secondaryInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let error { JobsProblem(text: error) }
            }
            .padding(Metrics.l)
        }
        .background(Palette.page)
        .navigationTitle("Give Pay a Job")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(library.settings.payJobs == nil ? "Cancel" : "Done") { dismiss() }
            }
        }
        .confirmationDialog("Turn it off?", isPresented: $isConfirming, titleVisibility: .visible) {
            Button("Turn Off", role: .destructive) { turnOff() }
        } message: {
            Text("What each category has left is forgotten. Your budget and your transactions stay as they are.")
        }
    }

    private func note(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.app(.footnote))
            .foregroundStyle(Palette.secondaryInk)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Metrics.l)
    }

    // MARK: Before it's on

    private func startCard(_ plan: PayPlan, words: PayJobWords) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 2) {
                AmountText(plan.balance.amount, tabular: false)
                    .font(.figure)
                    .foregroundStyle(Palette.ink)
                Text(verbatim: [words.place(plan.balance), words.asOf(plan.balance)].compactMap { $0 }.joined(separator: ", "))
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .privacySensitiveInFeedback()
            }
            .accessibilityElement(children: .combine)
            VStack(alignment: .leading, spacing: 0) {
                if let month = plan.payMonth {
                    StartRow(emoji: "💵", tint: CategoryTint(.green), title: words.pay(month),
                             detail: "Yours to give a job", amount: plan.withoutJob)
                    Divider()
                }
                StartRow(emoji: "🏷️", title: "Left in your categories", detail: "From your budget", amount: plan.leftToSpend)
                ForEach(plan.kept.filter { $0.left != 0 }) { job in
                    Divider()
                    StartRow(emoji: words.emoji(job.target), tint: words.tint(job.target),
                             title: "Saved up for \(words.name(job.target))", detail: "Stays there", amount: job.left)
                }
                Divider()
                StartRow(emoji: words.emoji(.cushion), tint: words.tint(.cushion), title: words.name(.cushion),
                         detail: "The rest. Take from it any time.", amount: plan.cushion)
            }
        } header: {
            SectionHeader("Where you start")
        }
    }

    private struct StartRow: View {
        let emoji: String
        var tint: CategoryTint = .neutral
        let title: String
        let detail: String
        let amount: Decimal

        var body: some View {
            HStack(spacing: Metrics.m) {
                EmojiDisc(emoji: emoji, tint: tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: title)
                        .font(.app(.subheadline).weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .privacySensitiveInFeedback()
                    Text(verbatim: detail)
                        .font(.app(.caption))
                        .foregroundStyle(Palette.secondaryInk)
                }
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: Metrics.s)
                AmountText(amount)
                    .font(.app(.subheadline).weight(.semibold))
                    .foregroundStyle(Palette.ink)
            }
            .padding(.vertical, Metrics.s)
            .accessibilityElement(children: .combine)
        }
    }

    private func accounts(_ plan: PayPlan, words: PayJobWords) -> some View {
        Card("Which accounts count") {
            Text(verbatim: Wording.list(plan.balance.accounts.map { library.library.accounts[$0]?.name ?? $0.rawValue }))
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.ink)
                .privacySensitiveInFeedback()
            Text("The accounts in your budget. To change that, open an account and choose Edit Account.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: While it's on

    private func on(_ jobs: PayJobs, words: PayJobWords) -> some View {
        Card {
            Text(verbatim: "On since \(words.budget.month(jobs.since))")
                .font(.app(.headline))
                .foregroundStyle(Palette.ink)
                .privacySensitiveInFeedback()
            Text("Your budget and your last Monday work the same with it on or off.")
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
            Button("Turn Off…", role: .destructive) { isConfirming = true }
                .buttonStyle(.bordered)
                .disabled(!library.canEdit)
        }
    }

    private func turnOn() {
        do {
            try budgets.startPayJobs()
            // The first pay is waiting.
            navigation.budgetPlace = BudgetPlace()
            navigation.budgetSheet = .giveJobs
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }

    private func turnOff() {
        do {
            try budgets.stopPayJobs()
            dismiss()
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}

#Preview("Give Pay a Job") {
    NavigationStack { PayJobsScreen() }.previewEnvironment()
}
