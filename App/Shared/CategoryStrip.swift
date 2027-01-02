import Model
import SwiftUI

/// What a month cost as one bar: a piece for each category in its color,
/// against what was planned where there's a plan. The widgets have it too.
/// While amounts are hidden it keeps its shape, as every chart does.
struct CategoryStrip: View {
    struct Piece: Hashable, Identifiable {
        let id: String
        let amount: Decimal
        let color: Color
    }

    let pieces: [Piece]
    /// What the whole bar stands for. Pieces that come to more fill it, and
    /// a line shows where this ends.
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
            .overlay(alignment: .leading) {
                if whole > 0, whole < total {
                    Rectangle()
                        .fill(Palette.ink)
                        .frame(width: 2)
                        .offset(x: proxy.size.width * CGFloat((whole / total).doubleValue) - 1)
                }
            }
        }
        .frame(height: height)
        .background(Palette.gridline)
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .privacySensitiveInFeedback()
        .accessibilityHidden(true)
    }
}
