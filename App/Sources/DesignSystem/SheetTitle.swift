import SwiftUI

extension View {
    /// A sheet's title, inline on iPhone and iPad, and its *Done* button,
    /// which runs `done` (usually dismissing the sheet).
    func sheetTitle(_ title: LocalizedStringKey, done: @escaping () -> Void) -> some View {
        navigationTitle(title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: done)
                }
            }
    }

    /// A sheet that's as tall as the screen on iPhone, for one with a slider
    /// in its scroll view. Without a size of its own, SwiftUI measures what's
    /// inside to choose one, and a slider next to a `ViewThatFits` can keep it
    /// measuring forever: the screen tests froze on a sheet with sliders.
    func fullHeightSheet() -> some View {
        presentationDetents([.large])
    }
}
