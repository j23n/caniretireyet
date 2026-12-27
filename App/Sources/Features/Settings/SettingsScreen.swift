import Model
import SwiftUI
import SyncKitUI

/// Settings, or the lock while the app waits for Face ID: the Mac's window
/// of its own waits for it too.
struct SettingsRoot: View {
    @Environment(AppLock.self) private var lock

    var body: some View {
        if lock.isClosed {
            LockedView(lock: lock)
        } else {
            SettingsScreen()
        }
    }
}

/// Settings (UI.md, "Settings"): a row for each of its pages, which says how
/// things are now, so most visits end there. The Mac shows it in the Settings
/// window (⌘,) and the iPad in a sheet, with the pages in a sidebar; the
/// iPhone in a sheet with one stack. It has its own navigation.
struct SettingsScreen: View {
    /// The page the sidebar opens on.
    var opening = SettingsPage.general

    @Environment(\.pageLayout) private var pageLayout

    var body: some View {
        Group {
            #if os(macOS)
            SettingsSplit(opening: opening)
            #else
            if pageLayout.isWide {
                SettingsSplit(opening: opening)
            } else {
                SettingsStack()
            }
            #endif
        }
        .tint(Palette.accent)
    }
}

#if os(iOS)
/// The iPhone's: the switches of ``SettingsPage/general`` on the page
/// itself, then a row for each other page.
private struct SettingsStack: View {
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var navigation = navigation
        NavigationStack {
            ScrollView {
                VStack(spacing: Metrics.l) {
                    CardRows { SettingsSwitches() }
                    ForEach(SettingsPage.groups, id: \.self) { pages in
                        CardRows {
                            ForEach(pages) { page in
                                NavigationLink(value: page) { SettingsStackRow(page: page) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(Metrics.l)
            }
            .background(Palette.page)
            .navigationTitle("Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .navigationDestination(for: SettingsPage.self) { SettingsPageView(page: $0) }
            // Sync or Files & backups, pushed when a banner shows it (AppNavigation.show(_:)).
            .navigationDestination(item: $navigation.libraryPage) { LibraryPageView(page: $0) }
        }
    }
}

private struct SettingsStackRow: View {
    let page: SettingsPage
    @Environment(EncryptedSyncStore.self) private var sync

    var body: some View {
        if page == .sync {
            HStack(spacing: Metrics.s) {
                SyncStatusRow(model: sync.model)
                    .font(.app(.body))
                    .foregroundStyle(Palette.ink)
                    // In line with the other pages' emoji and names.
                    .labelStyle(ColumnLabelStyle(iconWidth: EmojiDisc.size, spacing: Metrics.m))
                RowChevron()
            }
            .padding(.vertical, Metrics.s)
            .frame(minHeight: Metrics.touchTarget)
            .contentShape(Rectangle())
        } else {
            SettingsDetail(page: page) { detail in
                EmojiRow(page.title, emoji: page.emoji, tint: page.tint, detail: detail)
            }
        }
    }
}
#endif

/// The Mac's and the iPad's: the pages in a sidebar, and the one chosen
/// beside it.
private struct SettingsSplit: View {
    @State private var page: SettingsPage?
    #if os(iOS)
    @Environment(\.dismiss) private var dismiss
    #endif

    init(opening: SettingsPage) {
        _page = State(initialValue: opening)
    }

    var body: some View {
        #if os(macOS)
        // Not a split view: its sidebar can be dragged shut, and Settings has
        // no button that opens it again.
        HStack(spacing: 0) {
            sidebar
                .listStyle(.sidebar)
                .frame(width: Self.sidebarWidth)
            Divider()
            detail
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        #else
        NavigationSplitView(columnVisibility: .constant(.all)) {
            sidebar
                .navigationTitle("Settings")
                .navigationBarTitleDisplayMode(.inline)
                .navigationSplitViewColumnWidth(Self.sidebarWidth)
                .toolbar(removing: .sidebarToggle)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Done") { dismiss() }
                    }
                }
        } detail: {
            detail
        }
        .navigationSplitViewStyle(.balanced)
        #endif
    }

    private var sidebar: some View {
        List(selection: selection) {
            SettingsSidebarRow(page: .general).tag(SettingsPage.general)
            ForEach(SettingsPage.groups, id: \.self) { pages in
                Section {
                    ForEach(pages) { SettingsSidebarRow(page: $0).tag($0) }
                }
            }
        }
    }

    private var detail: some View {
        NavigationStack {
            SettingsPageView(page: page ?? .general)
        }
        // A stack of its own for each page.
        .id(page)
    }

    /// The list never clears it.
    private var selection: Binding<SettingsPage?> {
        Binding(get: { page }, set: { if let chosen = $0 { page = chosen } })
    }

    /// Wide enough for "34 categories in 9 groups" on one line.
    private static var sidebarWidth: CGFloat {
        #if os(macOS)
        250
        #else
        300
        #endif
    }
}

/// A page in the sidebar, in the list's own colors, which turn over where
/// it's chosen.
private struct SettingsSidebarRow: View {
    let page: SettingsPage
    @Environment(EncryptedSyncStore.self) private var sync

    var body: some View {
        if page == .sync {
            SyncStatusRow(model: sync.model)
                // In line with the other pages' emoji and names.
                .labelStyle(ColumnLabelStyle(iconWidth: EmojiDisc.size, spacing: Metrics.s))
                .padding(.vertical, 2)
        } else {
            SettingsDetail(page: page) { detail in
                HStack(spacing: Metrics.s) {
                    EmojiDisc(emoji: page.emoji, tint: page.tint)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: page.title)
                        AmountSentenceText(detail)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 2)
            }
            .accessibilityElement(children: .combine)
        }
    }
}

/// One of Settings' pages.
struct SettingsPageView: View {
    let page: SettingsPage

    var body: some View {
        switch page {
        case .general: GeneralSettings()
        case .you: YouPage()
        case .sync: SyncPage()
        case .categories: CategoriesScreen()
        case .checkIns: CheckInSettings()
        case .notifications: NotificationsScreen()
        case .plus: PlusPage()
        case .files: BackupsScreen()
        case .about: AboutPage()
        }
    }
}

#Preview("Settings") {
    SettingsScreen()
        .previewEnvironment()
}
