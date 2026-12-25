import SwiftUI

extension View {
    /// A button that's words alone, in the accent color: the Mac's link
    /// style, as a borderless button is gray there and looks disabled; a
    /// borderless button on iPhone and iPad.
    func textButtonStyle() -> some View {
        #if os(macOS)
        buttonStyle(.link)
        #else
        buttonStyle(.borderless)
        #endif
    }
}
