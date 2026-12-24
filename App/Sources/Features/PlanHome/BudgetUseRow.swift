import Model
import SwiftUI
import Tracker

/// What was spent on a category against its budget: its name, what's left
/// or over, the amount and a bar (UI.md, "The new design").
struct BudgetUseRow: View {
    let category: SpendingCategory
    let use: BudgetUse
    let tint: BlockTint

    @Environment(\.baseCurrency) private var baseCurrency
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                Text(verbatim: category.effectiveEmoji)
                    .accessibilityHidden(true)
                Text(verbatim: category.name)
                    .foregroundStyle(Palette.ink)
                    .privacySensitiveInFeedback(!category.isBuiltIn)
                Spacer(minLength: Metrics.s)
                if use.budget > 0 {
                    AmountSentenceText(BudgetWords.standing(use, currency: baseCurrency, locale: locale))
                        .font(.app(.callout))
                        .foregroundStyle(BudgetWords.color(use))
                }
                AmountText(use.spent)
                    .fontWeight(.semibold)
                    .foregroundStyle(Palette.ink)
            }
            .font(.app(.body))
            BudgetBar(use: use, tint: tint)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A budget's bar: what's spent, what's over it, and what's left. Empty
/// while amounts are hidden.
struct BudgetBar: View {
    let use: BudgetUse
    let tint: BlockTint

    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        let bar: (within: Double, over: Double) = redactionReasons.hidesAmounts ? (within: 0, over: 0) : use.bar
        GeometryReader { proxy in
            HStack(spacing: bar.over > 0 ? 2 : 0) {
                Rectangle().fill(tint.solid)
                    .frame(width: max(0, proxy.size.width * CGFloat(bar.within) - (bar.over > 0 ? 2 : 0)))
                if bar.over > 0 {
                    Rectangle().fill(Calm.over)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(tint.surface)
            .clipShape(Capsule())
        }
        .frame(height: 6)
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }
}

/// How spending stands against a budget, in words.
enum BudgetWords {
    /// "45 € over", "18 € left", "on budget".
    static func standing(_ use: BudgetUse, currency: CurrencyCode, locale: Locale = .current) -> AmountSentence {
        func text(_ amount: Decimal) -> String { AmountFormat.amount(amount, currency: currency, locale: locale) }
        return switch use.standing {
        case .onBudget: "on budget"
        case .left(let amount): "\(amount: text(amount)) left"
        case .over(let amount): "\(amount: text(amount)) over"
        }
    }

    static func color(_ use: BudgetUse) -> Color {
        if case .over = use.standing { Calm.over } else { Palette.secondaryInk }
    }
}
