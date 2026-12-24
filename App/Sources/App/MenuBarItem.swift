#if os(macOS)
import Glance
import Model
import SwiftUI

/// The Mac's menu bar item (UI.md, "The menu bar item"): the day you can
/// stop, and under it the month's blocks with ways into the app. It shows
/// with the new design, once it's turned on in Settings; dragging it out of
/// the menu bar turns it off.
struct MenuBarItem: Scene {
    let model: AppModel

    var body: some Scene {
        MenuBarExtra(isInserted: isShown) {
            if model.lock.isClosed {
                LockedView(lock: model.lock).frame(width: 380, height: 260)
            } else {
                MenuBarPanel()
                    .appEnvironment(model)
                    .id(ObjectIdentifier(model))
            }
        } label: {
            // It opens the library itself: the app can run without a window.
            MenuBarLabel(widgets: model.widgets)
                .task(id: ObjectIdentifier(model)) { await model.start() }
        }
        .menuBarExtraStyle(.window)
    }

    private var isShown: Binding<Bool> {
        let preferences = model.preferences
        // Read here, not in the getter, so the scene follows both.
        let isOn = preferences.usesNewDesign && preferences.showsMenuBarItem
        return Binding {
            isOn
        } set: { isOn in
            // Switching the design takes it away too, but keeps the choice.
            if preferences.usesNewDesign { preferences.showsMenuBarItem = isOn }
        }
    }
}

/// "🌴 21 Mar 2044", or the palm alone before there's an answer.
private struct MenuBarLabel: View {
    let widgets: WidgetStore
    @Environment(\.locale) private var locale

    var body: some View {
        let stop = widgets.stop(locale: locale)
        Text(verbatim: stop.map { "🌴 \($0.shortTitle)" } ?? "🌴")
            .accessibilityLabel(Text(verbatim: stop.map { "\($0.lead) \($0.title)" } ?? "Last Monday"))
    }
}

/// What a click on the menu bar item shows: the day, the latest month in
/// blocks, and ways into the app.
struct MenuBarPanel: View {
    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(WidgetStore.self) private var widgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.openWindow) private var openWindow
    @Environment(\.locale) private var locale

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.m) {
            // The panel stays for weeks, and its wait counts from today:
            // looked at again each hour, from midnight on.
            TimelineView(.periodic(from: Calendar.current.startOfDay(for: .now), by: 3_600)) { context in
                day(on: CalendarDate(context.date, in: .current))
            }
            month
            Button { open { $0.startImport() } } label: {
                HStack {
                    Text("Bring in files").fontWeight(.semibold).foregroundStyle(Palette.ink)
                    Spacer(minLength: Metrics.s)
                    Text("from any bank").foregroundStyle(Palette.secondaryInk)
                }
                .font(.app(.callout))
                .padding(.horizontal, Metrics.m)
                .frame(minHeight: Calm.touchTarget)
                .background(Palette.card, in: Capsule(style: .continuous))
                .contentShape(Capsule(style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!library.canEdit)
            HStack(spacing: Metrics.s) {
                Button { open { $0.payInCash() } } label: { Text("Paid in cash").frame(maxWidth: .infinity) }
                    .buttonStyle(.calm(.main))
                    .disabled(!library.canEdit)
                Button { open { _ in } } label: { Text("Open").frame(maxWidth: .infinity) }
                    .buttonStyle(.calm(.quiet))
            }
        }
        .padding(Metrics.l)
        .frame(width: 380)
        .background(Palette.page)
    }

    @ViewBuilder
    private func day(on today: CalendarDate) -> some View {
        if let stop = widgets.stop(on: today, locale: locale) {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: stop.lead)
                    .font(.app(.callout))
                    .foregroundStyle(Palette.secondaryInk)
                Text(verbatim: stop.title)
                    .font(.app(.title).bold())
                    .foregroundStyle(Palette.ink)
                if let wait = stop.wait {
                    Text(verbatim: wait)
                        .font(.app(.callout))
                        .foregroundStyle(Palette.secondaryInk)
                }
            }
            .accessibilityElement(children: .combine)
            .privacySensitiveInFeedback()
        } else {
            Text("The day you can stop shows here once your plan has an answer.")
                .font(.app(.callout))
                .foregroundStyle(Palette.secondaryInk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var month: some View {
        if library.phase == .ready, case let month = budgets.month(budgets.latestMonth), !month.isEmpty {
            let plan = library.mainPlan ?? library.sortedPlans.first
            let uses = budgets.budget(for: month.month, plan: plan).map(month.uses(of:))
            let parts = BudgetBlocks(month: month, settings: library.settings, plan: plan, locale: locale)
            let blocks = parts.groups.map { parts.block($0, uses) } + parts.others
            VStack(alignment: .leading, spacing: Metrics.s) {
                Text(verbatim: AmountFormat.monthAndYear(month.month.firstDay, locale: locale))
                    .font(.app(.callout).weight(.semibold))
                    .foregroundStyle(Palette.ink)
                BlockMap(blocks: blocks, height: 250) { _ in open { $0.showBudget() } }
            }
        }
    }

    /// Goes to a place of the app and shows its window, or a new one. The
    /// panel closes when another window takes over.
    private func open(_ place: (AppNavigation) -> Void) {
        place(navigation)
        guard !AppWindow.bringForward() else { return }
        openWindow(id: AppWindow.id)
        NSApp.activate()
    }
}

#Preview("Menu bar") {
    MenuBarPanel().previewEnvironment()
}
#endif
