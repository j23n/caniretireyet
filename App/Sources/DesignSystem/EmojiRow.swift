import Model
import SwiftUI

/// A row on a card that opens something: an emoji on its color, a title and
/// what's behind it (UI.md, "Ahead").
///
///     EmojiRow("Stocks and cash", emoji: "⚖️", detail: "73% in stocks today")
struct EmojiRow: View {
    let title: String
    let emoji: String
    var tint: CategoryTint = .neutral
    var detail: AmountSentence?

    init(_ title: String, emoji: String, tint: CategoryTint = .neutral, detail: AmountSentence? = nil) {
        self.title = title
        self.emoji = emoji
        self.tint = tint
        self.detail = detail
    }

    var body: some View {
        HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: emoji, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.app(.body))
                    .foregroundStyle(Palette.ink)
                if let detail {
                    AmountSentenceText(detail)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            RowChevron()
        }
        .padding(.vertical, Metrics.s)
        .frame(minHeight: Metrics.touchTarget)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The chevron at the end of a row that opens something.
struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.app(.footnote).weight(.semibold))
            .foregroundStyle(Palette.mutedInk)
            .accessibilityHidden(true)
    }
}

/// An emoji on a disc of its color.
struct EmojiDisc: View {
    let emoji: String
    var tint: CategoryTint = .neutral

    /// How wide it is, for what lines up with the text beside it.
    static let size: CGFloat = 32

    var body: some View {
        Text(verbatim: emoji)
            .font(.app(.body))
            .frame(width: Self.size, height: Self.size)
            .background(tint.surface, in: Circle())
            .accessibilityHidden(true)
    }
}

/// A label whose icon stands in a column of its own, so that it lines up with
/// rows that aren't labels.
struct ColumnLabelStyle: LabelStyle {
    /// How wide the icon's column is.
    let iconWidth: CGFloat
    /// Between the icon's column and the title.
    let spacing: CGFloat

    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: spacing) {
            configuration.icon.frame(width: iconWidth)
            configuration.title
        }
    }
}

extension View {
    /// Puts the view on a card of its own: its padding, width and surface.
    func onCard() -> some View {
        padding(Metrics.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
    }
}

#Preview("Rows") {
    VStack(spacing: Metrics.l) {
        CardRows {
            EmojiRow("How sure it is", emoji: "🎲", tint: CategoryTint(.violet),
                     detail: "It works in 90 of 100 futures")
            EmojiRow("Stocks and cash", emoji: "⚖️", tint: CategoryTint(.blue), detail: "73% in stocks today")
        }
        Text(verbatim: "On a card of its own").onCard()
    }
    .padding()
    .background(Palette.page)
}
