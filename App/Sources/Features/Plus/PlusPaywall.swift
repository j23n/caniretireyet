import SwiftUI

/// The paywall (UI.md, "Plus"): ``PlusPage`` in a sheet, opened from an
/// action that needs Plus (``PlusStore/unlock(_:then:)``), never at first
/// launch. It closes once Plus is bought.
struct PlusPaywall: View {
    /// What it was opened for.
    var feature: PlusFeature?

    @Environment(PlusStore.self) private var plus
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PlusPage(feature: feature)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Not Now") { dismiss() }
                    }
                }
                .onChange(of: plus.hasPlus) { _, hasPlus in
                    // Bought here, restored, or approved while the paywall was open.
                    if hasPlus { dismiss() }
                }
        }
        #if os(macOS)
        .frame(minWidth: 440, idealWidth: 480, minHeight: 520)
        #endif
    }
}

#Preview("Paywall") {
    PlusPaywall(feature: .whatIf)
        .environment(PlusStore(access: .free, prices: .sample))
}

#Preview("Paywall, trial used") {
    PlusPaywall(feature: .morePlans)
        .environment(PlusStore(access: .free, prices: PlusPrices(yearly: "34,99 €", lifetime: "99,99 €")))
}
