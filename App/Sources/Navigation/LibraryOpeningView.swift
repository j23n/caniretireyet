import SwiftUI

/// The screen while the library opens, and while a new device looks whether
/// iCloud has one to join (UI.md, "Opening the library").
struct LibraryOpeningView: View {
    var body: some View {
        VStack(spacing: Metrics.m) {
            ProgressView()
                .controlSize(.large)
            Text("Opening your library…")
                .font(.app(.headline))
                .multilineTextAlignment(.center)
        }
        .padding(Metrics.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.page)
    }
}

#Preview {
    LibraryOpeningView()
}
