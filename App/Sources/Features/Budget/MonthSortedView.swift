import Model
import SwiftUI
import Tracker

/// A month once all of its spending has a category (UI.md, "The end of a
/// month"): what was kept, and where the rest went.
struct MonthSortedView: View {
    let month: BudgetMonth

    @Environment(LibraryStore.self) private var library
    @Environment(\.locale) private var locale

    var body: some View {
        let words = MonthEndWords(locale: locale)
        let parts = BudgetBlocks(month: month, settings: library.settings, plan: library.mainPlan, locale: locale)
        VStack(alignment: .leading, spacing: Metrics.l) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: MonthEndWords.sorted(month.month, today: .today(), locale: locale))
                    .font(.app(.callout).weight(.semibold))
                    .foregroundStyle(Calm.link)
                    .privacySensitiveInFeedback()
                AmountSentenceText(words.kept(month))
                    .font(.app(.largeTitle).bold())
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            .accessibilityElement(children: .combine)
            BlockMap(blocks: parts.groups.map { parts.block($0, nil) } + parts.others, height: 340)
            AmountSentenceText(words.inAndOut(month, wallets: wallets))
                .font(.app(.body))
                .foregroundStyle(Palette.secondaryInk)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private var wallets: Set<AccountID> {
        Set(library.library.accounts.values.filter { $0.kind == .wallet }.map(\.id))
    }
}
