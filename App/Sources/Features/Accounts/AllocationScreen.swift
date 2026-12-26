import Model
import SwiftUI
import Tracker

/// *By kind of asset* (UI.md, "Accounts"): what you own as bars with their
/// values and shares, by asset class or another way to group it, and the way
/// to the mix the plan aims for.
struct AllocationScreen: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.pageLayout) private var layout
    @AppStorage("overview.allocation") private var allocation: BreakdownDimension = .assetClass

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.m) {
                Card {
                    BreakdownBars(rows: library.valuator.breakdown(by: allocation, on: .today()).rows,
                                  limit: allocation.limit)
                } header: {
                    HStack(spacing: Metrics.s) {
                        Text("Group by")
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.secondaryInk)
                        Picker("Group by", selection: $allocation) {
                            ForEach(BreakdownDimension.allCases, id: \.self) { option in
                                Text(option.title).tag(option)
                            }
                        }
                        .pickerStyle(.menu)
                        .labelsHidden()
                        .fixedSize()
                    }
                }
                if let plan = library.mainPlan?.id {
                    CardRows {
                        Button {
                            navigation.showPlan(plan, at: PlanRoute(sheet: .change(.mix)))
                        } label: {
                            EmojiRow("Stocks and cash", emoji: "⚖️", tint: CategoryTint(.blue),
                                     detail: "The mix your plan counts on")
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, layout.gutter)
            .padding(.vertical, layout.isWide ? layout.gutter : Metrics.s)
            .frame(maxWidth: Metrics.readableWidth, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.page)
        .navigationTitle("By Kind of Asset")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
        .toolbar {
            ToolbarItem(placement: .primaryAction) { HideAmountsButton() }
        }
    }
}

#Preview("By kind of asset") {
    NavigationStack { AllocationScreen().appDestinations() }.previewEnvironment(PreviewLibrary.us)
}
