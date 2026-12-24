import Model
import SwiftUI

/// While first launch's starting estimates are open (UI.md, "The Plan
/// screen"): the answer still stands on them, and how to replace them. *Type
/// Balances* makes them accounts of your own whose values you type
/// (`LibraryStore.adoptStartingEstimates(names:)`) and starts the check-in;
/// *Bring In Files…* opens the import, which can replace them.
struct RoughAmountsCard: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @State private var isAdopting = false
    @State private var errorMessage: String?

    var body: some View {
        CalmCard("Your answer uses rough amounts") {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Text("The amounts you entered at the start are still estimates. Type your real balances, or import "
                     + "your statements, and your answer is calculated again.")
                    .font(.app(.body))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                if let errorMessage {
                    Text(verbatim: errorMessage)
                        .font(.app(.footnote))
                        .foregroundStyle(Palette.critical)
                        .fixedSize(horizontal: false, vertical: true)
                }
                FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
                    Button("Type Balances") {
                        Task { await typeBalances() }
                    }
                    .buttonStyle(.calm(.main))
                    .disabled(!library.canEdit || isAdopting)
                    Button("Bring In Files…") {
                        navigation.startImport()
                    }
                    .buttonStyle(.calm(.quiet))
                }
            }
        }
    }

    private func typeBalances() async {
        isAdopting = true
        defer { isAdopting = false }
        do {
            try await library.adoptStartingEstimates(names: [:])
            errorMessage = nil
            navigation.startCheckIn()
        } catch {
            errorMessage = LibraryStore.describe(error)
        }
    }
}

/// Before the first values: one clear next step. Most values come from
/// imported files, so it opens the import.
struct FirstCheckInCard: View {
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        CalmCard("Bring in your first values") {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Text("Your accounts get their values from the files you import: bank statements, broker exports or "
                     + "a spreadsheet. Your history starts with them.")
                    .font(.app(.body))
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Bring In Files…") { navigation.startImport() }
                    .buttonStyle(.calm(.main))
            }
        }
    }
}
