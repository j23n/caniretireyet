import Model
import SwiftUI

/// A row of the new design that opens something: an emoji on its color, a
/// title and what's behind it (UI.md, "The new design").
///
///     CalmRow("Your life ahead", emoji: "🛤️", detail: "17 years of work") { … }
struct CalmRow: View {
    let title: String
    let emoji: String
    var tint: BlockTint = .neutral
    var detail: AmountSentence?
    let open: () -> Void

    init(_ title: String, emoji: String, tint: BlockTint = .neutral, detail: AmountSentence? = nil,
         open: @escaping () -> Void) {
        self.title = title
        self.emoji = emoji
        self.tint = tint
        self.detail = detail
        self.open = open
    }

    var body: some View {
        Button(action: open) {
            CalmRowLabel(title: title, emoji: emoji, tint: tint, detail: detail)
        }
        .buttonStyle(.plain)
    }
}

/// What a ``CalmRow`` looks like, for a row that's a link to a value.
struct CalmRowLabel: View {
    let title: String
    let emoji: String
    var tint: BlockTint = .neutral
    var detail: AmountSentence?

    var body: some View {
        HStack(spacing: Metrics.m) {
            EmojiDisc(emoji: emoji, tint: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.app(.body).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                if let detail {
                    AmountSentenceText(detail)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: Metrics.s)
            Image(systemName: "chevron.forward")
                .font(.app(.footnote).weight(.semibold))
                .foregroundStyle(Palette.mutedInk)
                .accessibilityHidden(true)
        }
        .padding(.vertical, Metrics.s)
        .frame(minHeight: Calm.touchTarget)
        .contentShape(Rectangle())
    }
}

/// An emoji on a disc of its color.
struct EmojiDisc: View {
    let emoji: String
    var tint: BlockTint = .neutral

    var body: some View {
        Text(verbatim: emoji)
            .font(.app(.title3))
            .frame(width: 44, height: 44)
            .background(tint.surface, in: Circle())
            .accessibilityHidden(true)
    }
}

extension View {
    /// A card of the new design: its padding, width and corners.
    func calmCard() -> some View {
        padding(Metrics.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(radius: Calm.cardRadius)
    }
}
