import SwiftUI

/// What shows while the app is locked (``AppLock``): nothing of yours, and a
/// button to ask again after a "no", on the app icon's dusk.
struct LockedView: View {
    let lock: AppLock

    var body: some View {
        VStack(spacing: Metrics.l) {
            Text("Last Monday is locked")
                .font(.app(.title2).bold())
                .foregroundStyle(.white)
            Button { Task { await lock.open() } } label: {
                Text("Open")
                    .font(.app(.headline))
                    .foregroundStyle(Color(red: 15 / 255, green: 42 / 255, blue: 85 / 255))
                    .padding(.horizontal, Metrics.xl)
                    .frame(minHeight: Metrics.touchTarget)
                    .background(.white, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(Metrics.xl)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background { DuskBackground().ignoresSafeArea().accessibilityHidden(true) }
    }
}

#Preview("Locked") {
    LockedView(lock: AppModel.preview().lock)
}
