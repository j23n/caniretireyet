#if os(macOS)
import Glance
import Model
import SwiftUI

/// The Mac's menu bar item (UI.md, "The menu bar item"): your last
/// Monday, and under it the month's budget and ways into the app. It shows
/// once it's turned on in Settings; dragging it out of the menu bar turns it off.
struct MenuBarItem: Scene {
    let model: AppModel

    var body: some Scene {
        MenuBarExtra(isInserted: isShown) {
            if model.lock.isClosed {
                LockedView(lock: model.lock).frame(width: 320, height: 240)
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
        let isOn = preferences.showsMenuBarItem
        return Binding {
            isOn
        } set: { isOn in
            preferences.showsMenuBarItem = isOn
        }
    }
}

/// "☀ 13 Feb 2040", or the sun alone before there's an answer.
private struct MenuBarLabel: View {
    let widgets: WidgetStore
    @Environment(\.locale) private var locale

    var body: some View {
        let day = widgets.lastMonday.map { GlanceText.shortLastMonday($0.date, locale: locale) } ?? ""
        Label { Text(verbatim: day) } icon: { Image(systemName: AppSymbol.today) }
            .labelStyle(.titleAndIcon)
            .accessibilityLabel(Text(verbatim: day.isEmpty ? "Last Monday" : "Your last Monday, \(day)"))
    }
}

/// What a click on the menu bar item shows: your last Monday, the latest
/// month's budget, and ways into the app.
struct MenuBarPanel: View {
    @Environment(LibraryStore.self) private var library
    @Environment(BudgetStore.self) private var budgets
    @Environment(WidgetStore.self) private var widgets
    @Environment(AppNavigation.self) private var navigation
    @Environment(FilesStore.self) private var files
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
            rows
            Button { open { _ in } } label: { Text("Open Last Monday").frame(maxWidth: .infinity) }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
        }
        .padding(Metrics.m)
        .frame(width: 320)
        .background(Palette.page)
    }

    private func day(on today: CalendarDate) -> some View {
        let lastMonday = widgets.lastMonday
        return Button { open { $0.showPlan() } } label: {
            VStack(alignment: .leading, spacing: 2) {
                if let lastMonday {
                    Text("Your last Monday")
                        .font(.app(.footnote))
                        .opacity(0.85)
                    Text(verbatim: GlanceText.lastMonday(lastMonday.date, locale: locale))
                        .font(.app(.title2).bold())
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    if let away = TodayText.away(lastMonday, today: today) {
                        Text(verbatim: away.capitalizedFirst + ".")
                            .font(.app(.footnote))
                            .opacity(0.85)
                    }
                } else {
                    Text("Your last Monday shows here once your plan has a date.")
                        .font(.app(.footnote))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .privacySensitiveInFeedback(lastMonday != nil)
            .foregroundStyle(.white)
            .padding(Metrics.m)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                // The sky alone: the panel has no room for the horizon.
                DuskBackground(horizonHeight: 0)
                    .clipShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens the plan")
    }

    @ViewBuilder
    private var month: some View {
        if library.phase == .ready, case let month = budgets.month(budgets.latestMonth), !month.isEmpty {
            let words = BudgetWords(settings: library.settings, currency: library.settings.baseCurrency, locale: locale,
                                    spending: (library.mainPlan ?? library.sortedPlans.first)?.spending)
            Button { open { $0.showBudget(BudgetPlace(month: month.month)) } } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: "Budget in \(words.month(month.month))")
                        .font(.app(.footnote).weight(.semibold))
                        .foregroundStyle(Palette.secondaryInk)
                    BudgetTileFigures(month: month,
                                      result: budgets.result(month.month, plan: library.mainPlan ?? library.sortedPlans.first),
                                      words: words)
                        .foregroundStyle(Palette.ink)
                }
                .padding(Metrics.m)
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardSurface()
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .combine)
        }
    }

    private var rows: some View {
        let month = budgets.month(budgets.latestMonth)
        let unsorted = library.phase == .ready ? SortQueue.unsorted(month).count : 0
        return VStack(spacing: 0) {
            row("Add Files…") { open { _ in files.pick() } }
            if unsorted > 0 {
                Divider()
                row("Sort \(Wording.count(unsorted, "Transaction"))") {
                    open { $0.showBudget(BudgetPlace(month: month.month), sheet: .sort([month.month])) }
                }
            }
        }
        .padding(.horizontal, Metrics.m)
        .cardSurface()
        .disabled(!library.canEdit)
    }

    private func row(_ title: String, _ go: @escaping () -> Void) -> some View {
        Button(action: go) {
            HStack {
                Text(verbatim: title).foregroundStyle(Palette.ink)
                Spacer(minLength: Metrics.s)
                RowChevron()
            }
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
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
