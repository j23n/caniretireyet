import Model
import SwiftUI

/// A month's money as one bar: a piece for each category in its color, and
/// what's left in gray. The widgets have it too.
struct BudgetStrip: View {
    struct Piece: Hashable, Identifiable {
        let id: String
        let amount: Decimal
        let color: Color
    }

    /// What's put aside for later.
    nonisolated static let asideColor = CategoryTint(.teal).accent.opacity(0.45)

    let pieces: [Piece]
    /// What the whole bar stands for.
    let whole: Decimal
    var height: CGFloat = 14

    @Environment(\.redactionReasons) private var redactionReasons

    var body: some View {
        let shown = pieces.filter { $0.amount > 0 }
        let total = max(whole, shown.reduce(0) { $0 + $1.amount }, 1)
        GeometryReader { proxy in
            let width = max(0, proxy.size.width - 2 * CGFloat(shown.count))
            HStack(spacing: 2) {
                // The pieces would give the amounts away.
                if !redactionReasons.hidesAmounts {
                    ForEach(shown) { piece in
                        Rectangle()
                            .fill(piece.color)
                            .frame(width: max(1, width * CGFloat((piece.amount / total).doubleValue)))
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: height)
        .background(Palette.gridline)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }
}
