import SwiftUI

/// A card with a title in the look of the design that shows: for what both
/// designs have, until today's screens are gone.
struct DesignCard<Content: View>: View {
    let title: String
    var systemImage: String?
    @ViewBuilder let content: Content

    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        if navigation.isNewDesign {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Text(verbatim: title)
                    .font(.app(.headline))
                    .foregroundStyle(Palette.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                content
            }
            .calmCard()
        } else {
            Card(title, systemImage: systemImage) { content }
        }
    }
}

extension View {
    /// A button in the look of the design that shows, the main one of its
    /// card or another.
    func designButton(isMain: Bool) -> some View {
        modifier(DesignButton(isMain: isMain))
    }
}

private struct DesignButton: ViewModifier {
    let isMain: Bool

    @Environment(AppNavigation.self) private var navigation

    func body(content: Content) -> some View {
        if navigation.isNewDesign {
            content.buttonStyle(.calm(isMain ? .main : .quiet))
        } else if isMain {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}
