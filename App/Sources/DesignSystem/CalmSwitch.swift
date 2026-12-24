import SwiftUI

/// The app's switch: at the end of its row on every device, with its
/// words before it. The Mac's own switch sits right after its words, and
/// its default is a checkbox.
///
///     Toggle("On budget", isOn: $isOn).toggleStyle(.calmSwitch)
struct CalmSwitchStyle: ToggleStyle {
    var minHeight: CGFloat = Calm.touchTarget

    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: configuration.$isOn) {
            configuration.label.frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .tint(Calm.accent)
        .frame(minHeight: minHeight)
    }
}

extension ToggleStyle where Self == CalmSwitchStyle {
    /// The app's switch.
    static var calmSwitch: CalmSwitchStyle { CalmSwitchStyle() }
    /// The same switch in a form, whose rows have their own height.
    static var calmFormSwitch: CalmSwitchStyle { CalmSwitchStyle(minHeight: 0) }
}
