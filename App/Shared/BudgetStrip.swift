import Model
import SwiftUI

/// A month's money as one bar: a piece for each category in its color, and
/// what's left in gray. The widgets have it too. While amounts are hidden it
/// keeps its shape, as every chart does.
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

    var body: some View {
        let shown = pieces.filter { $0.amount > 0 }
        let total = max(whole, shown.reduce(0) { $0 + $1.amount }, 1)
        GeometryReader { proxy in
            let width = max(0, proxy.size.width - 2 * CGFloat(shown.count - 1))
            HStack(spacing: 2) {
                ForEach(shown) { piece in
                    Rectangle()
                        .fill(piece.color)
                        .frame(width: max(1, width * CGFloat((piece.amount / total).doubleValue)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
        .frame(height: height)
        .background(Palette.gridline)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }
}
