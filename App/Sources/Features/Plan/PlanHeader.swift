import Glance
import Model
import Planner
import SwiftUI

// What Ahead's header shares (UI.md, "Ahead"): the plan menu, and *Save as a
// New Plan…*.

/// What the plan menu and the header's buttons do, from the screen that
/// shows the plan (``PlanContentView``).
struct PlanActions {
    var newPlan: () -> Void = {}
    var duplicate: () -> Void = {}
    var rename: () -> Void = {}
    var setMain: () -> Void = {}
    var assumptions: () -> Void = {}
    var targetMix: () -> Void = {}
    var flexibleSpending: () -> Void = {}
    var exportCalculations: () -> Void = {}
    var delete: () -> Void = {}
}

/// "Base case ▾": the plans, *Compare Plans*, and what you can do with this one: New Plan,
/// Duplicate, Rename…, Set as Main Plan; what every chapter shares,
/// *Assumptions…* (taxes among them), *Target Mix…* and *Flexible
/// Spending…*; *Export Calculations…* under how the results shown were
/// calculated; and Delete….
struct PlanMenu: View {
    let session: PlanSession
    let actions: PlanActions
    /// In the bar (iPhone), where the toolbar draws the button, not in the
    /// page's header row.
    var inToolbar = false

    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    private var name: String { session.plan?.name ?? "Plan" }
    private var isMain: Bool { library.settings.mainPlan == session.planID }

    var body: some View {
        Menu {
            Section("Plans") {
                ForEach(library.sortedPlans) { plan in
                    Button {
                        navigation.showPlan(plan.id)
                    } label: {
                        if plan.id == session.planID {
                            Label(plan.name, systemImage: "checkmark")
                        } else {
                            Text(plan.name)
                        }
                    }
                }
                Button {
                    navigation.showPlanPage(.comparePlans, of: session.planID)
                } label: {
                    Label("Compare Plans", systemImage: "rectangle.split.2x1")
                }
            }
            Section {
                Button(action: actions.newPlan) {
                    Label("New Plan", systemImage: "plus")
                }
                Button(action: actions.duplicate) {
                    Label("Duplicate", systemImage: "plus.square.on.square")
                }
                Button(action: actions.rename) {
                    Label("Rename…", systemImage: "pencil")
                }
                Button(action: actions.setMain) {
                    Label("Set as Main Plan", systemImage: "star")
                }
                .disabled(isMain)
            }
            .disabled(!library.canEdit)
            Section {
                Button(action: actions.assumptions) {
                    Label("Assumptions…", systemImage: "slider.horizontal.3")
                }
                Button(action: actions.targetMix) {
                    Label("Target Mix…", systemImage: "chart.pie")
                }
                Button(action: actions.flexibleSpending) {
                    Label("Flexible Spending…", systemImage: "arrow.down.right")
                }
                .disabled(!library.canEdit)
            }
            // How the answer shown was calculated, above what's behind it.
            Section(session.shownResults.map { PlanRunText.calculated($0, locale: locale) } ?? "Not calculated yet") {
                Button(action: actions.exportCalculations) {
                    Label("Export Calculations…", systemImage: "function")
                }
            }
            Section {
                Button(role: .destructive, action: actions.delete) {
                    Label("Delete…", systemImage: "trash")
                }
                .disabled(!library.canEdit)
            }
        } label: {
            label
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .personalControl()
        .accessibilityLabel(Text("Plan: \(name)"))
    }

    private var label: some View {
        HStack(spacing: Metrics.xs) {
            if isMain {
                Image(systemName: "star.fill")
                    .font(.app(.caption2))
                    .foregroundStyle(Palette.accent)
                    .accessibilityLabel("Main plan")
            }
            Text(name)
                .font(inToolbar ? .app(.body) : .app(.subheadline))
                .foregroundStyle(inToolbar ? Palette.ink : Palette.secondaryInk)
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.app(.caption2).weight(.semibold))
                .foregroundStyle(inToolbar ? Palette.ink : Palette.secondaryInk)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, inToolbar ? Metrics.xs : 0)
        .contentShape(Rectangle())
    }
}

// MARK: - Save as Plan

extension View {
    /// *Save as a New Plan…*'s alert: a name for a new plan from `document`,
    /// the plan with a change ("Base case, changed" when left empty). The new
    /// plan opens. `onSaved` follows a save.
    func planSaveAsPlan(session: PlanSession, isPresented: Binding<Bool>, document: PlanDocument?,
                        onSaved: @escaping () -> Void = {}) -> some View {
        modifier(PlanSaveAsPlan(session: session, isPresented: isPresented, document: document, onSaved: onSaved))
    }
}

/// *Save as a New Plan…*'s alerts
/// (``SwiftUI/View/planSaveAsPlan(session:isPresented:document:onSaved:)``).
struct PlanSaveAsPlan: ViewModifier {
    let session: PlanSession
    @Binding var isPresented: Bool
    /// The plan with a change; `nil` before one, and saves nothing.
    let document: PlanDocument?
    let onSaved: () -> Void

    @Environment(AppNavigation.self) private var navigation
    @State private var newName = ""
    @State private var error: String?

    func body(content: Content) -> some View {
        content
            .alert("Save as a new plan", isPresented: $isPresented) {
                TextField("Name", text: $newName)
                Button("Save") { save() }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("A new plan with this change. This plan stays as it was.")
            }
            .alert("The plan wasn't saved", isPresented: Binding(get: { error != nil },
                                                                 set: { if !$0 { error = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(error ?? "")
            }
            .onChange(of: isPresented) {
                if isPresented { newName = "" }
            }
    }

    private func save() {
        guard let document else { return }
        do {
            let id = try session.saveAsNewPlan(document, named: newName)
            onSaved()
            navigation.showPlan(id)
        } catch {
            self.error = LibraryStore.describe(error)
        }
    }
}
