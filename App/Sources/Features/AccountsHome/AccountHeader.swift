import SwiftUI

/// The card in its color at the top of an account's pages: an emoji, a name
/// and an amount, with what follows them.
struct AccountHeader<Content: View>: View {
    let emoji: String
    let tint: BlockTint
    let title: String
    /// Whether the title is the person's own, such as an account's name.
    var isPersonal = false
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.xs) {
            Text(verbatim: emoji)
                .font(.app(.largeTitle))
                .accessibilityHidden(true)
            Text(verbatim: title)
                .font(.app(.title3).weight(.semibold))
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback(isPersonal)
            content
        }
        .foregroundStyle(tint.ink)
        .padding(Metrics.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.surface, in: RoundedRectangle(cornerRadius: Calm.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
