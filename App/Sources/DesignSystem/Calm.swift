import SwiftUI

/// The app's buttons: a capsule at least 44 points tall.
///
///     Button("Use it") { … }.buttonStyle(.calm(.quiet))
struct CalmButtonStyle: ButtonStyle {
    enum Kind {
        /// The one main action of a screen: white on the accent.
        case main
        /// Every other one.
        case quiet
    }

    let kind: Kind

    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.app(.callout).weight(.semibold))
            .padding(.horizontal, 20)
            .padding(.vertical, Metrics.s)
            .frame(minHeight: Calm.touchTarget)
            .foregroundStyle(kind == .main ? Color.white : Calm.quietInk)
            .background(kind == .main ? Calm.accent : Calm.quiet, in: Capsule(style: .continuous))
            .contentShape(Capsule(style: .continuous))
            .opacity(!isEnabled ? 0.45 : configuration.isPressed ? 0.75 : 1)
    }
}

extension ButtonStyle where Self == CalmButtonStyle {
    static func calm(_ kind: CalmButtonStyle.Kind) -> CalmButtonStyle { CalmButtonStyle(kind: kind) }
}

extension View {
    /// The system's prominent button for a screen's one main action: white
    /// on the accent in light and dark, where the tint of links around it
    /// is too light for white text in dark mode.
    func mainAction() -> some View {
        buttonStyle(.borderedProminent).tint(Calm.accent)
    }
}

#Preview("Buttons") {
    VStack(spacing: Metrics.m) {
        Button("Finish November") {}.buttonStyle(.calm(.main))
        Button("Use it") {}.buttonStyle(.calm(.quiet))
        Button("Use it") {}.buttonStyle(.calm(.quiet)).disabled(true)
    }
    .padding()
    .background(Palette.page)
}
