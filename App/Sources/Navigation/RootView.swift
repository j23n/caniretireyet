import Glance
import Model
import SwiftUI
import SyncKitUI

/// The app's root: launch, onboarding or the main navigation, which is a
/// tab bar in compact width (iPhone) and a sidebar in regular width (iPad)
/// and on the Mac (UI.md, "Navigation"). Screens don't know which one
/// they're in; they navigate through `AppNavigation`.
struct RootView: View {
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(NoteStore.self) private var notes
    @Environment(PlusStore.self) private var plus
    @Environment(EncryptedSyncStore.self) private var encryptedSync
    @Environment(AppLock.self) private var lock
    @Environment(\.scenePhase) private var scenePhase
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    var body: some View {
        content
            .overlay {
                if lock.coversInAppSwitcher && !lock.isLocked && scenePhase != .active {
                    PrivacyCover()
                }
            }
            .onAppear { lock.cover() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background {
                    let activity = BackgroundActivity(named: "Backup")
                    Task {
                        await library.backUp()
                        activity.end()
                    }
                }
                guard phase == .active else { return }
                lock.cover()
                // A free month or a year may have ended while the app was away.
                Task { await plus.refresh() }
            }
            .onChange(of: notes.pendingLink, initial: true) { _, link in
                // A tapped note (UI.md, "Notifications").
                guard let link else { return }
                notes.pendingLink = nil
                open(link)
            }
            .onOpenURL { url in
                if let link = GlanceLink(url: url) {
                    open(link)
                } else {
                    openFile(url)
                }
            }
            .modifier(LayoutFromSizeClass())
    }

    /// A widget or a note was tapped: net worth and the date open Today,
    /// the answer the main plan, the check-in the check-in, *Your year* last
    /// year on So far, a month's budget Budget, and *Paid in cash*
    /// its page.
    private func open(_ link: GlanceLink) {
        adoptLaunchLayout()
        switch link {
        case .today: navigation.showToday()
        case .plan: navigation.showPlan()
        case .checkIn: navigation.startCheckIn()
        case .yourYear: navigation.showSoFar(year: CalendarDate.today().year - 1)
        case .budget: navigation.showBudget()
        case .cash: navigation.payInCash()
        }
    }

    /// A CSV or TSV file opened from Files or Finder starts an import (on
    /// iPhone, "Import with profile…").
    private func openFile(_ url: URL) {
        guard ["csv", "tsv", "txt"].contains(url.pathExtension.lowercased()) else { return }
        adoptLaunchLayout()
        navigation.startImport(url)
    }

    /// At launch the layout may not be set yet, so on iPhone it's set here,
    /// as `LayoutFromSizeClass` would, before a link or a file is opened.
    private func adoptLaunchLayout() {
        #if os(iOS)
        if horizontalSizeClass == .compact { navigation.layout = .tabs }
        #endif
    }

    /// Onboarding's state is `OnboardingModel`, in the app model, so its
    /// steps keep their answers while *Continue* opens the library.
    @ViewBuilder
    private var content: some View {
        if lock.isClosed {
            LockedView(lock: lock)
        } else if encryptedSync.model.isGettingLibrary {
            // This device joined: what it had makes way once all of it is here.
            SyncArrivalView(model: encryptedSync.model)
                .background(Palette.page)
        } else if library.phase == .needsSetup && encryptedSync.isLookingForLibrary {
            // A new device may have a library to join.
            LibraryOpeningView()
        } else if showsOnboarding {
            OnboardingScreen()
        } else {
            switch library.phase {
            case .starting, .needsSetup:
                LibraryOpeningView()
            case .differs(let differences):
                ConversionDifferencesView(differences: differences) { await library.acceptConversion() }
            case .failed(let message):
                LibraryUnavailableView(message: message)
            case .ready:
                mainNavigation
                    .modifier(AppPresentation())
            }
        }
    }

    /// Onboarding shows while there's no library, and once *Continue*
    /// has opened the new one, until *Open Last Monday*
    /// (`AppNavigation.finishesOnboarding`). When opening fails, the failure
    /// shows.
    private var showsOnboarding: Bool {
        switch library.phase {
        case .needsSetup: true
        case .ready: navigation.finishesOnboarding
        case .starting, .differs, .failed: false
        }
    }

    @ViewBuilder
    private var mainNavigation: some View {
        #if os(iOS)
        if horizontalSizeClass == .compact {
            TabRoot()
        } else {
            SidebarRoot()
        }
        #else
        SidebarRoot()
        #endif
    }
}

/// Sets `AppNavigation.layout` from the width, for everything the root
/// shows: first launch lays out as the main navigation
/// will, tabs in compact width and a sidebar otherwise.
private struct LayoutFromSizeClass: ViewModifier {
    @Environment(AppNavigation.self) private var navigation
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    #endif

    func body(content: Content) -> some View {
        #if os(iOS)
        content
            .onChange(of: horizontalSizeClass, initial: true) { _, sizeClass in
                navigation.layout = sizeClass == .compact ? .tabs : .sidebar
            }
        #else
        content
            .onAppear { navigation.layout = .sidebar }
        #endif
    }
}

/// Sheets and covers over the whole app, and dropping a CSV file anywhere
/// to import it.
///
/// Plus's paywall shows here, over the main navigation only, so never
/// during first launch (UI.md, "Plus").
private struct AppPresentation: ViewModifier {
    @Environment(AppNavigation.self) private var navigation
    @Environment(LibraryStore.self) private var library
    @Environment(PlusStore.self) private var plus
    @Environment(TrialStore.self) private var trials

    /// Whether the library has an error to show (a failed save, which is
    /// undone, shows wherever the user is); dismissing clears it, also from
    /// the banners that show it (`LibraryStatusBanners`).
    @MainActor private var showsLibraryError: Binding<Bool> {
        Binding(get: { library.lastError != nil }, set: { if !$0 { library.dismissError() } })
    }

    func body(content: Content) -> some View {
        @Bindable var navigation = navigation
        @Bindable var plus = plus
        content
            .onChange(of: library.revision) { trials.libraryChanged() }
            .alert("Something went wrong with the library", isPresented: showsLibraryError) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(library.lastError ?? "")
            }
            .sheet(item: $navigation.sheet) { sheet in
                AppSheetView(sheet: sheet)
            }
            .sheet(item: $plus.offer, onDismiss: { self.plus.offerClosed() }) { offer in
                PlusPaywall(feature: offer.feature)
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $navigation.isCheckInPresented) {
                NavigationStack {
                    CheckInScreen()
                }
            }
            #endif
            .dropDestination(for: URL.self) { urls, _ in
                let files = urls.filter { $0.pathExtension.lowercased() == "csv" }
                guard let file = files.first else { return false }
                navigation.startImport(file, with: Array(files.dropFirst()))
                return true
            }
    }
}

/// The content of an app-wide sheet.
private struct AppSheetView: View {
    let sheet: AppSheet
    @Environment(AppNavigation.self) private var navigation

    var body: some View {
        @Bindable var navigation = navigation
        switch sheet {
        case .settings:
            SettingsRoot()
                #if os(iOS)
                // Room for the pages' sidebar on iPad.
                .presentationSizing(.page)
                #endif
        case .newAccount:
            NavigationStack {
                NewAccountScreen()
            }
        case .cash:
            NavigationStack { PaidInCashScreen() }
        case .update(let accounts):
            UpdateAccountsSheet(accounts: accounts)
        case .importFile(let file):
            NavigationStack {
                ImportScreen(file: file)
                    // Sync or Backups, pushed over the import when one of its
                    // banners shows it: the import stays as it was under it.
                    .navigationDestination(item: $navigation.libraryPage) { LibraryPageView(page: $0) }
            }
        }
    }
}

/// A page of Settings that a banner opens.
struct LibraryPageView: View {
    let page: LibraryPage

    var body: some View {
        switch page {
        case .sync: SyncPage()
        case .files: BackupsScreen()
        }
    }
}

/// Shown when the library can't be opened, with *Try Again*, and once it can't
/// ever be, the latest backup.
private struct LibraryUnavailableView: View {
    let message: String
    @Environment(LibraryStore.self) private var library

    var body: some View {
        ContentUnavailableView {
            Label("Can't open your library", systemImage: "externaldrive.badge.exclamationmark")
        } description: {
            Text(message)
                .privacySensitiveInFeedback()
        } actions: {
            Button("Try Again") {
                Task { await library.start() }
            }
            .buttonStyle(.borderedProminent)
            if library.isStoreLost {
                Button("Use the Latest Backup") {
                    Task { await library.startAgainFromBackup() }
                }
            }
        }
        .background(Palette.page)
    }
}

#Preview("Root") {
    RootView()
        .previewEnvironment()
}
