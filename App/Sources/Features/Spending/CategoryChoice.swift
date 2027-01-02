import Model
import SwiftUI

/// Choosing a category (UI.md, "Sorting"): two rows of tiles in the
/// categories' colors, and one row for what's inside the one chosen. Both
/// scroll sideways, so it's as tall whatever is chosen. A tap on the chosen
/// one takes it back, where that's allowed.
struct CategoryChoice: View {
    @Binding var selection: CategoryID?
    /// The transaction's own, which is offered even when it's hidden.
    var keeping: CategoryID?
    /// Whether none can be chosen.
    var allowsNone = true
    /// How far what it's in goes past it on both sides, where its rows
    /// scroll to.
    var margin: CGFloat = Metrics.l
    /// Adds a category; `nil` without one to add.
    var add: (() -> Void)?

    @Environment(LibraryStore.self) private var library
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .caption) private var tileHeight: CGFloat = 68

    private static let gap: CGFloat = 6

    var body: some View {
        let settings = library.settings
        let chosen = selection.map(settings.group(of:))
        VStack(alignment: .leading, spacing: Metrics.m) {
            tiles(MonthLineEdit.categories(settings, keeping: keeping.map(settings.group(of:))), chosen: chosen)
            inside(chosen.map { settings.category($0) })
                .frame(minHeight: Metrics.touchTarget, alignment: .leading)
        }
    }

    // MARK: The categories

    private func tiles(_ groups: [SpendingCategory], chosen: CategoryID?) -> some View {
        ScrollViewReader { proxy in
            sideways {
                LazyHGrid(rows: Array(repeating: GridItem(.fixed(tileHeight), spacing: Self.gap), count: 2),
                          spacing: Self.gap) {
                    ForEach(groups) { group in
                        tile(CategoryTint(group), ink: CategoryTint(group).ink, isChosen: chosen == group.id) {
                            Text(verbatim: group.effectiveEmoji)
                        } name: {
                            Text(verbatim: group.name)
                        } choose: {
                            choose(group.id, isChosen: chosen == group.id)
                        }
                        .privacySensitiveInFeedback(!group.isBuiltIn)
                        .id(group.id)
                    }
                    if let add {
                        tile(.neutral, ink: Palette.accent, isChosen: false) {
                            Image(systemName: "plus").fontWeight(.semibold)
                        } name: {
                            Text("New…")
                        } choose: {
                            add()
                        }
                    }
                }
            }
            .onAppear { if let chosen { proxy.scrollTo(chosen) } }
            .onChange(of: chosen) { _, chosen in
                if let chosen { withAnimation { proxy.scrollTo(chosen) } }
            }
        }
    }

    private func tile(_ tint: CategoryTint, ink: Color, isChosen: Bool, @ViewBuilder emoji: () -> some View,
                      @ViewBuilder name: () -> some View, choose: @escaping () -> Void) -> some View {
        let shape = RoundedRectangle(cornerRadius: Metrics.tileRadius, style: .continuous)
        return Button(action: choose) {
            VStack(spacing: 2) {
                emoji()
                    .font(.app(.title3))
                    .accessibilityHidden(true)
                name()
                    .font(.app(.caption2).weight(.semibold))
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(ink)
            .padding(.horizontal, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(tint.surface, in: shape)
            .overlay {
                if isChosen { shape.strokeBorder(Palette.accent, lineWidth: 2.5) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .frame(height: tileHeight)
        // Five across, and the next one says by its edge that there are more.
        .containerRelativeFrame(.horizontal, count: dynamicTypeSize.isAccessibilitySize ? 3 : 5, spacing: Self.gap)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    private func choose(_ group: CategoryID, isChosen: Bool) {
        guard isChosen else {
            selection = group
            return
        }
        // With a category inside chosen, back to the group first.
        if selection != group { selection = group } else if allowsNone { selection = nil }
    }

    // MARK: Inside the one chosen

    /// The categories of the one chosen, or that there are none.
    @ViewBuilder
    private func inside(_ group: SpendingCategory?) -> some View {
        let parts = group.map { group in
            library.settings.categories(in: group.id).filter { !$0.isHidden || $0.id == keeping }
        } ?? []
        if let group, !parts.isEmpty {
            sideways {
                HStack(spacing: Metrics.s) {
                    ForEach(parts) { part in
                        CategoryChip(category: part, tint: CategoryTint(group), isChosen: selection == part.id) {
                            selection = selection == part.id ? group.id : part.id
                        }
                    }
                }
            }
            .id(group.id)
        } else {
            Text(verbatim: group.map { "Nothing more exact inside \($0.name)." }
                 ?? "Choose one, and you can be more exact here.")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
                .privacySensitiveInFeedback(group?.isBuiltIn == false)
        }
    }

    private func sideways(@ViewBuilder _ content: () -> some View) -> some View {
        ScrollView(.horizontal, content: content)
            .scrollIndicators(.hidden)
            .contentMargins(.horizontal, margin, for: .scrollContent)
            .padding(.horizontal, -margin)
    }
}

/// A category to tap, in its color: outlined once it's chosen.
struct CategoryChip: View {
    let category: SpendingCategory
    let tint: CategoryTint
    let isChosen: Bool
    let choose: () -> Void

    var body: some View {
        let shape = Capsule(style: .continuous)
        Button(action: choose) {
            HStack(spacing: Metrics.xs) {
                Text(verbatim: category.effectiveEmoji).accessibilityHidden(true)
                Text(verbatim: category.name).lineLimit(1)
            }
            .font(.app(.subheadline).weight(.semibold))
            .foregroundStyle(tint.ink)
            .padding(.horizontal, Metrics.m)
            .frame(minHeight: Metrics.touchTarget)
            .background(tint.surface, in: shape)
            .overlay {
                if isChosen { shape.strokeBorder(tint.accent, lineWidth: 2) }
            }
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .privacySensitiveInFeedback(!category.isBuiltIn)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

#Preview("Choosing a category") {
    @Previewable @State var chosen: CategoryID? = "eating-out"
    Card("Category") { CategoryChoice(selection: $chosen) }
        .padding()
        .background(Palette.page)
        .previewEnvironment()
}
