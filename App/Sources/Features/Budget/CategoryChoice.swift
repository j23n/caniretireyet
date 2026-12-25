import Model
import SwiftUI

/// Choosing a category (UI.md, "Sorting"): the eight or so with a budget as
/// capsules in their colors, and once one is chosen what's inside it. A tap
/// on the chosen one takes it back, where that's allowed.
struct CategoryChoice: View {
    @Binding var selection: CategoryID?
    /// The transaction's own, which is offered even when it's hidden.
    var keeping: CategoryID?
    /// Whether none can be chosen.
    var allowsNone = true
    /// Adds a category; `nil` without one to add.
    var add: (() -> Void)?

    @Environment(LibraryStore.self) private var library

    var body: some View {
        let settings = library.settings
        let chosen = selection.map(settings.group(of:))
        VStack(alignment: .leading, spacing: Metrics.m) {
            FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
                ForEach(MonthLineEdit.categories(settings, keeping: keeping.map(settings.group(of:)))) { group in
                    CategoryChip(category: group, tint: CategoryTint(group), isChosen: chosen == group.id) {
                        choose(group.id, isChosen: chosen == group.id)
                    }
                }
                if let add {
                    Button("New…", action: add)
                        .font(.app(.subheadline).weight(.semibold))
                        .buttonStyle(.borderless)
                        .frame(minHeight: Metrics.touchTarget)
                }
            }
            if let chosen { inside(settings.category(chosen)) }
        }
    }

    /// The categories of the one chosen.
    @ViewBuilder
    private func inside(_ group: SpendingCategory) -> some View {
        let parts = library.settings.categories(in: group.id).filter { !$0.isHidden || $0.id == keeping }
        if !parts.isEmpty {
            Divider()
            Text(verbatim: "Inside \(group.name), if you want to be exact")
                .font(.app(.footnote))
                .foregroundStyle(Palette.secondaryInk)
                .privacySensitiveInFeedback(!group.isBuiltIn)
            FlowRows(spacing: Metrics.s, lineSpacing: Metrics.s) {
                ForEach(parts) { part in
                    CategoryChip(category: part, tint: CategoryTint(group), isChosen: selection == part.id) {
                        selection = selection == part.id ? group.id : part.id
                    }
                }
            }
        }
    }

    private func choose(_ group: CategoryID, isChosen: Bool) {
        guard isChosen else {
            selection = group
            return
        }
        if allowsNone { selection = nil }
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
