import Model
import SwiftUI
import Tracker

/// What was spent on a category against its budget: its name, what's left
/// or over, the amount and a bar (UI.md, "The new design"). Without a
/// budget it's the name and the amount.
struct BudgetUseRow: View {
    let name: String
    let emoji: String
    let use: BudgetUse
    let tint: BlockTint
    /// Whether the name is the person's own, which a feedback screenshot hides.
    let isPersonal: Bool

    init(category: SpendingCategory, use: BudgetUse, tint: BlockTint) {
        self.init(name: category.name, emoji: category.effectiveEmoji, use: use, tint: tint,
                  isPersonal: !category.isBuiltIn)
    }

    init(name: String, emoji: String, use: BudgetUse, tint: BlockTint, isPersonal: Bool = false) {
        self.name = name
        self.emoji = emoji
        self.use = use
        self.tint = tint
        self.isPersonal = isPersonal
    }

    @Environment(\.baseCurrency) private var baseCurrency
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Metrics.s) {
                Text(verbatim: emoji)
                    .accessibilityHidden(true)
                Text(verbatim: name)
                    .foregroundStyle(Palette.ink)
                    .multilineTextAlignment(.leading)
                    .privacySensitiveInFeedback(isPersonal)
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
            if use.budget > 0 { BudgetBar(use: use, tint: tint) }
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

/// How spending stands against a budget, and the lines on top of one, in words.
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

    /// "Mortgage: 780 € a month until 31 Jan 2045", a line on top of a
    /// group's budget. `name` is the group's, for a line without its own.
    static func dated(_ line: PlanSpendingLine, _ stage: PlanSpending.Stage = .working, name: String,
                      currency: CurrencyCode, locale: Locale = .current) -> AmountSentence {
        let amount = AmountFormat.amount(line[stage] / 12, currency: currency, locale: locale)
        var sentence: AmountSentence = "\(line.name ?? name): \(amount: amount) a month"
        if let from = line.from { sentence.append(words: " from \(AmountFormat.mediumDate(from, locale: locale))") }
        if let until = line.until {
            sentence.append(words: " until \(AmountFormat.mediumDate(until, locale: locale))")
        }
        return sentence
    }

    static func color(_ use: BudgetUse) -> Color {
        if case .over = use.standing { Calm.over } else { Palette.secondaryInk }
    }
}
