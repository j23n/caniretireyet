import SwiftUI

/// What shows while the app is locked (``AppLock``): nothing of yours, and a
/// button to ask again after a "no".
struct LockedView: View {
    let lock: AppLock

    var body: some View {
        VStack(spacing: Metrics.l) {
            Text(verbatim: "🌴")
                .font(.app(.largeTitle))
                .accessibilityHidden(true)
            Text("Last Monday is locked")
                .font(.app(.title3).weight(.semibold))
                .foregroundStyle(Palette.ink)
            Button("Open") { Task { await lock.open() } }
                .buttonStyle(.calm(.main))
        }
        .padding(Metrics.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Palette.page.ignoresSafeArea())
    }
}

#Preview("Locked") {
    LockedView(lock: AppModel.preview().lock)
}
