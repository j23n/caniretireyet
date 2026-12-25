import Model
import Prices
import SwiftUI
import Tracker

/// The monthly check-in (UI.md, "Check-in"). It opens with the date you'd
/// get if the month went as usual, and every account's estimate. This
/// month's files, each written with its own backup, and the numbers you
/// confirm or type take the estimates' place, and once none is left *Save*
/// writes the prices fetched for the date and records this month's answer.
///
/// - **iPhone** a full-screen cover, in a NavigationStack, with the price
///   list pushed on top.
/// - **iPad and Mac** the sidebar's Check-in page, with the price list in a
///   sheet.
///
/// The import opens in a sheet for the check-in's date (`ImportScreen`).
/// After saving, the confirmation ends with this month's answer. Close with
/// `navigation.finishCheckIn()`, which works in both layouts.
struct CheckInScreen: View {
    @Environment(CheckInStore.self) private var checkIn
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale
    @State private var hasAppeared = false
    @State private var showsImport = false
    @State private var showsPrices = false
    @State private var showsDatePicker = false
    @State private var isSaving = false
    @State private var saved: CheckInSaveResult?
    @State private var saveError: String?

    init() {}

    var body: some View {
        content
            .personalNavigationTitle(title, hidden: "Check-in")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(isPresented: $showsPrices) {
                CheckInPriceListView()
            }
            .sensoryFeedback(.impact(weight: .light), trigger: saved)
            #else
            .sheet(isPresented: $showsPrices) {
                NavigationStack {
                    CheckInPriceListView(isSheet: true)
                }
                .frame(minWidth: 560, minHeight: 620)
            }
            #endif
            .toolbar { toolbar }
            .onAppear(perform: appear)
            .sheet(isPresented: $showsImport, onDismiss: { checkIn.begin() }) {
                if let date = checkIn.date {
                    NavigationStack {
                        ImportScreen(checkIn: date) { showsImport = false }
                    }
                    #if os(macOS)
                    .frame(minWidth: 900, minHeight: 640)
                    #endif
                }
            }
            .sheet(isPresented: $showsDatePicker) {
                if let date = checkIn.date {
                    CheckInDatePanel(date: date, suggested: checkIn.suggestedDate) { picked in
                        checkIn.begin(on: picked)
                    }
                    .presentationDetents([.large])
                }
            }
    }

    @ViewBuilder
    private var content: some View {
        if let saved {
            CheckInConfirmationView(result: saved) { close() }
        } else if isSaving {
            CheckInSavingView()
        } else if let summary = checkIn.summary {
            CheckInPage(summary: summary, saveError: $saveError, showsImport: $showsImport,
                        showsPrices: $showsPrices)
        } else {
            CheckInStartView { date in start(on: date) }
        }
    }

    /// "Check-in"; "October saved" once it's saved.
    private var title: String {
        guard let saved else { return "Check-in" }
        return "\(AmountFormat.monthName(saved.date, locale: locale)) saved"
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .cancellationAction) {
            Button("Close") { cancel() }
                .disabled(isSaving)
        }
        if saved == nil, checkIn.summary != nil {
            ToolbarItem(placement: .principal) {
                CheckInTitle(date: checkIn.date) { showsDatePicker = true }
            }
        }
        if saved == nil, checkIn.date != nil {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .fontWeight(.semibold)
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut("s", modifiers: .command)
                    .disabled(isSaving || !checkIn.canSave)
            }
        }
    }

    // MARK: Actions

    /// The first appearance opens the check-in that's open, fetching its
    /// prices again, or a new one when it's due.
    private func appear() {
        guard !hasAppeared else { return }
        hasAppeared = true
        guard library.canEdit, !library.hasNoAccounts else { return }
        if checkIn.date != nil || checkIn.status.isDue { checkIn.begin() }
    }

    private func start(on date: CalendarDate?) {
        saved = nil
        navigation.isCheckInSaved = false
        saveError = nil
        checkIn.begin(on: date)
    }

    private func save() {
        isSaving = true
        saveError = nil
        Task {
            do {
                saved = try await checkIn.save()
                navigation.isCheckInSaved = true
            } catch {
                saveError = error.localizedDescription
            }
            isSaving = false
        }
    }

    /// Closes the check-in. What its imports wrote and the numbers
    /// confirmed stay; only the fetched prices are dropped.
    private func cancel() {
        if saved == nil { checkIn.cancel() }
        navigation.finishCheckIn()
    }

    private func close() {
        navigation.finishCheckIn()
    }
}

// MARK: - The page

/// The check-in's title in the toolbar: "October check-in" over its date,
/// which opens the date picker.
private struct CheckInTitle: View {
    let date: CalendarDate?
    let changeDate: () -> Void

    @Environment(\.locale) private var locale

    var body: some View {
        if let date {
            Button(action: changeDate) {
                VStack(spacing: 0) {
                    Text(verbatim: "\(AmountFormat.monthName(date, locale: locale)) check-in")
                        .font(.app(.headline))
                        .foregroundStyle(Palette.ink)
                    HStack(spacing: 2) {
                        Text(verbatim: AmountFormat.mediumDate(date, locale: locale))
                        Image(systemName: "chevron.down")
                            .font(.app(.caption2).weight(.semibold))
                            .accessibilityHidden(true)
                    }
                    .font(.app(.caption))
                    .foregroundStyle(Palette.secondaryInk)
                }
                .lineLimit(1)
                #if os(macOS)
                .fixedSize()
                // The toolbar's capsule is as wide as its content, and its ends are round.
                .padding(.horizontal, Metrics.l)
                #endif
                .privacySensitiveInFeedback()
            }
            .buttonStyle(.plain)
            .accessibilityHint("Changes the check-in's date")
        }
    }
}

// MARK: - Start

/// Before a check-in is started: when the last one was recent (it isn't due
/// yet), the library is read-only, or there are no accounts. One clear next
/// step each time.
struct CheckInStartView: View {
    /// Starts a check-in on the date, or the suggested one for `nil`.
    let start: (CalendarDate?) -> Void

    @Environment(CheckInStore.self) private var checkIn
    @Environment(LibraryStore.self) private var library
    @Environment(AppNavigation.self) private var navigation
    @Environment(\.locale) private var locale

    init(start: @escaping (CalendarDate?) -> Void) {
        self.start = start
    }

    var body: some View {
        if library.hasNoAccounts {
            ContentUnavailableView {
                Label("No accounts yet", systemImage: AppSymbol.accounts)
            } description: {
                Text("A check-in brings your accounts up to date once a month. Add an account or import a spreadsheet first.")
            } actions: {
                Button("Add an account") { navigation.finishCheckIn { $0.newAccount() } }
                    .buttonStyle(.borderedProminent)
                    .disabled(!library.canEdit)
                Button("Import…") { navigation.finishCheckIn { $0.startImport() } }
                    .disabled(!library.canEdit)
            }
            .background(Palette.page)
        } else {
            ScrollView {
                VStack(spacing: Metrics.l) {
                    LibraryStatusBanners()
                    Image(systemName: "calendar")
                        .font(.system(size: 40))
                        .foregroundStyle(Palette.accent)
                        .accessibilityHidden(true)
                    Text(verbatim: title)
                        .font(.app(.title2).bold())
                        .multilineTextAlignment(.center)
                        .privacySensitiveInFeedback()
                    Text(verbatim: message)
                        .foregroundStyle(Palette.secondaryInk)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .privacySensitiveInFeedback()
                    Button {
                        start(nil)
                    } label: {
                        Text("Start a check-in")
                            .fontWeight(.semibold)
                            .frame(maxWidth: 280)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .keyboardShortcut(.defaultAction)
                    .disabled(!library.canEdit)
                    if let last = checkIn.status.lastCheckIn {
                        Button {
                            start(last)
                        } label: {
                            Text(verbatim: "Update the check-in of " + AmountFormat.shortDate(last, locale: locale))
                        }
                        .buttonStyle(.borderless)
                        .disabled(!library.canEdit)
                        .personalControl()
                    }
                }
                .padding(Metrics.xl)
                .frame(maxWidth: Metrics.readableWidth)
                .frame(maxWidth: .infinity)
            }
            .background(Palette.page)
        }
    }

    private var title: String {
        let status = checkIn.status
        guard let last = status.lastCheckIn else { return "Your first check-in" }
        if status.isDue { return AmountFormat.monthName(status.nextCheckIn, locale: locale) + " check-in" }
        return "You checked in on " + AmountFormat.longDate(last, locale: locale)
    }

    private var message: String {
        let status = checkIn.status
        guard status.lastCheckIn != nil else {
            return "Bring in each account's number for this month, then save."
        }
        if status.isDue {
            return "It's time for this month's check-in: see what a usual month does to your date, then bring in "
                + "the real numbers."
        }
        return "The next one is on \(AmountFormat.longDate(status.nextCheckIn, locale: locale)). "
            + "Start one now if something changed, or update the last one."
    }
}

#Preview("Check-in") {
    NavigationStack {
        CheckInScreen()
    }
    .appEnvironment(CheckInPreviewData.model())
}

#Preview("Not due") {
    NavigationStack {
        CheckInScreen()
    }
    .previewEnvironment()
}

#Preview("No accounts") {
    NavigationStack {
        CheckInScreen()
    }
    .previewEnvironment(PreviewLibrary.empty)
}
