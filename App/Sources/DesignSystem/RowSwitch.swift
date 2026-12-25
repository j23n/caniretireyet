import SwiftUI

/// A switch at the end of its row on every device, with its
/// words before it. The Mac's own switch sits right after its words, and
/// its default is a checkbox.
///
///     Toggle("Remember it", isOn: $isOn).toggleStyle(.rowSwitch)
struct RowSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: configuration.$isOn) {
            configuration.label.frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .tint(Palette.accent)
        .frame(minHeight: Metrics.touchTarget)
    }
}

extension ToggleStyle where Self == RowSwitchStyle {
    /// A switch at the end of its row, with its words before it.
    static var rowSwitch: RowSwitchStyle { RowSwitchStyle() }
}
