import CloudSync
import Glance
import Model
import Planner
import SwiftUI
import SyncKitUI

/// First launch (UI.md, "Empty states and first launch"): a short tour to
/// a first answer from rough amounts, then the files that replace them.
///
/// 1. Start here, or join the library on another device: SyncKit's shared
///    `SyncWelcomeView`.
/// 2. About you: birth date, country (which sets the currency and names
///    the inflation index) (``OnboardingYouStep``).
/// 3. Your money: what you have today, pay and spending a month
///    (``OnboardingMoneyStep``).
/// 4. Pension and retirement: a state pension, when to stop, the tax on investments
///    (``OnboardingLaterStep``). *See My Answer* creates the library, the
///    starting estimates and the first plan (``OnboardingModel/seeAnswer(library:plans:navigation:preferences:)``).
/// 5. The answer, calculated here (``OnboardingAnswerStep``). *Back* goes
///    to the questions until files are imported, and *See My Answer* then
///    replaces what it added.
/// 6. What your records show: example tiles of what recording money in
///    and out adds (``OnboardingRecordsStep``).
/// 7. Keep your answer up to date: type your balances, import your
///    statements, or decide later (``OnboardingKeepUpStep``). Typing makes
///    the estimates your accounts; *Import Files…* pushes the import on
///    the tour's own stack.
/// 8. Reminders: the monthly note, the widget and the disclaimer
///    (``OnboardingNotesStep``); *Start* opens Today.
///
/// On the Mac and iPad the money and pension steps have a quick
/// estimate beside them (``OnboardingEstimatePanel``). What's typed lives
/// in ``OnboardingModel``, so it survives the opening screen the root view
/// shows while the new library opens. The root view keeps showing the tour
/// after the library is created, while `AppNavigation.finishesOnboarding`
/// is set.
struct OnboardingScreen: View {
    /// What the tour pushes on its own stack.
    private enum Destination: Hashable {
        case importFile
    }

    /// The ages to retire at that can be chosen, as in the plan's editor.
    static let retirementAges = 30...85
    /// The ages you can be today: up to 90, so the starter plan's end age
    /// (95, the default) stays above yours.
    static let currentAges = 18...90

    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(AppNavigation.self) private var navigation
    @Environment(AppPreferences.self) private var preferences
    @Environment(OnboardingModel.self) private var model
    @Environment(EncryptedSyncStore.self) private var sync
    @Environment(\.pageLayout) private var layout

    @State private var path: [Destination] = []
    @State private var isAdopting = false

    init() {}

    var body: some View {
        Group {
            if model.step == .welcome {
                // Joining goes on with the library itself (`RootView`).
                SyncWelcomeView(model: sync.model, icon: Image("AppPicture")) {
                    if !sync.model.isOn { advance() }
                }
                .background(Palette.page)
            } else {
                tour
            }
        }
        .onAppear {
            if let requested = navigation.requestedOnboardingStep {
                model.step = requested
                navigation.requestedOnboardingStep = nil
            }
        }
    }

    /// The steps after the welcome.
    private var tour: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: Metrics.xl) {
                    stepContent
                    if let error = model.error {
                        StatusBanner(.error, model.step == .keepUp ? "Couldn't update your accounts" : "Couldn't create the library",
                                     message: error, personal: .message)
                    }
                }
                .padding(Metrics.xl)
                .frame(maxWidth: showsEstimate ? 900 : 560, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            // A page of its own for each step, so it opens at its top.
            .id(model.step)
            .scrollBounceBehavior(.basedOnSize)
            .background(Palette.page)
            .safeAreaInset(edge: .top, spacing: 0) { stepCount }
            .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
            .navigationDestination(for: Destination.self) { destination in
                switch destination {
                case .importFile:
                    ImportScreen(close: { path = [] })
                        .navigationBarBackButtonHidden()
                }
            }
        }
    }

    @ViewBuilder
    private var stepContent: some View {
        switch model.step {
        case .welcome:
            EmptyView()
        case .you:
            OnboardingYouStep()
        case .money, .later:
            if showsEstimate {
                HStack(alignment: .top, spacing: Metrics.xl) {
                    questions
                        .frame(maxWidth: 520, alignment: .leading)
                    OnboardingEstimatePanel()
                        .frame(width: 300)
                }
            } else {
                questions
            }
        case .answer:
            OnboardingAnswerStep()
        case .records:
            OnboardingRecordsStep()
        case .keepUp:
            OnboardingKeepUpStep()
        case .notes:
            OnboardingNotesStep()
        }
    }

    @ViewBuilder
    private var questions: some View {
        if model.step == .money {
            OnboardingMoneyStep()
        } else {
            OnboardingLaterStep()
        }
    }

    /// The quick estimate shows beside the money and pension steps
    /// on the Mac and iPad, where there's room for it.
    private var showsEstimate: Bool {
        layout.isWide && (model.step == .money || model.step == .later)
    }

    // MARK: Buttons

    /// "Step 4 of 7" over a thin bar, at the top of every step after the
    /// welcome.
    @ViewBuilder
    private var stepCount: some View {
        if let number = model.step.number {
            VStack(alignment: .leading, spacing: Metrics.xs) {
                Text("Step \(number) of \(OnboardingStep.count)")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.secondaryInk)
                    .monospacedDigit()
                ProgressView(value: Double(number), total: Double(OnboardingStep.count))
                    .tint(Palette.accent)
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, Metrics.xl)
            .padding(.vertical, Metrics.s)
            .frame(maxWidth: showsEstimate ? 900 : 560, alignment: .leading)
            .frame(maxWidth: .infinity)
            .background(Palette.page)
        }
    }

    /// *Back* and the step's primary button, along the bottom.
    private var buttons: some View {
        HStack(spacing: Metrics.m) {
            if let previous = model.previousStep(in: library.library,
                                                 answerIsRunning: plans.checkInAnswer?.isRunning == true) {
                Button("Back") {
                    withAnimation { model.step = previous }
                }
                .buttonStyle(.bordered)
                .disabled(model.isCreating)
            }
            Spacer()
            primaryButton
        }
        .controlSize(.large)
        .padding(.horizontal, Metrics.xl)
        .padding(.vertical, Metrics.m)
        .frame(maxWidth: showsEstimate ? 900 : 560)
        .frame(maxWidth: .infinity)
        .background(Palette.page)
    }

    @ViewBuilder
    private var primaryButton: some View {
        switch model.step {
        case .welcome:
            EmptyView()
        case .you, .money:
            Button("Continue") { advance() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!model.canContinue)
        case .later:
            Button {
                Task { await model.seeAnswer(library: library, plans: plans, navigation: navigation,
                                             preferences: preferences) }
            } label: {
                if model.isCreating {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text("See My Answer")
                }
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(model.isCreating || !model.canContinue)
        case .answer, .records:
            Button("Continue") { advance() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        case .keepUp:
            keepUpButtons
        case .notes:
            OnboardingStartButton()
        }
    }

    /// *Keep your answer up to date*'s buttons: *Continue*, which makes
    /// the estimates your accounts when you chose to type your balances;
    /// for importing, *Import Files…*, and *Continue* beside it once files
    /// were imported.
    @ViewBuilder
    private var keepUpButtons: some View {
        switch model.keepUp {
        case .importFiles:
            HStack(spacing: Metrics.m) {
                if hasImported {
                    Button("Continue") { advance() }
                        .buttonStyle(.bordered)
                }
                Button("Import Files…") { path.append(.importFile) }
                    .buttonStyle(.borderedProminent)
                    .disabled(!library.canEdit)
            }
        case .type:
            Button {
                Task { await adoptEstimates() }
            } label: {
                if isAdopting {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text("Continue")
                }
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
            .disabled(isAdopting || (!library.canEdit && !library.library.openStartingEstimates.isEmpty))
        case .later:
            Button("Continue") { advance() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        }
    }

    /// Makes the starting estimates your accounts, named as typed, then
    /// goes on; an error stays on the step.
    private func adoptEstimates() async {
        guard !library.library.openStartingEstimates.isEmpty else {
            advance()
            return
        }
        isAdopting = true
        defer { isAdopting = false }
        do {
            try await library.adoptStartingEstimates(names: model.estimateNames)
            model.error = nil
            advance()
        } catch {
            model.error = LibraryStore.describe(error)
        }
    }

    /// Whether files were imported in the tour: an account that isn't an
    /// estimate has values.
    private var hasImported: Bool {
        library.library.accounts.values.contains { account in
            !account.isStartingEstimate && !library.library.valuations(for: account.id).isEmpty
        }
    }

    private func advance() {
        withAnimation { model.step = model.step.next ?? model.step }
    }
}

extension View {
    /// A card around a group of onboarding fields.
    func onboardingCard() -> some View {
        padding(Metrics.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
    }
}

/// A title over a line: each step's top.
struct OnboardingTitle: View {
    let title: String
    let detail: String?

    init(_ title: String, detail: String? = nil) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Metrics.s) {
            Text(title)
                .font(.app(.title2).bold())
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// An icon, a title and a line, such as for the files to import.
struct OnboardingRow<Accessory: View>: View {
    let title: String
    let systemImage: String
    let detail: String
    private let accessory: Accessory

    init(title: String, systemImage: String, detail: String, @ViewBuilder accessory: () -> Accessory) {
        self.title = title
        self.systemImage = systemImage
        self.detail = detail
        self.accessory = accessory()
    }

    var body: some View {
        HStack(alignment: .top, spacing: Metrics.m) {
            Image(systemName: systemImage)
                .font(.app(.title2))
                .foregroundStyle(Palette.accent)
                .frame(width: 32)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Metrics.xs) {
                Text(title).font(.app(.headline)).foregroundStyle(Palette.ink)
                Text(detail).font(.app(.subheadline)).foregroundStyle(Palette.secondaryInk)
                    .fixedSize(horizontal: false, vertical: true)
                accessory
            }
        }
        .accessibilityElement(children: .contain)
    }
}

extension OnboardingRow where Accessory == EmptyView {
    init(title: String, systemImage: String, detail: String) {
        self.init(title: title, systemImage: systemImage, detail: detail) { EmptyView() }
    }
}

#Preview("Onboarding") {
    OnboardingScreen()
        .previewEnvironment(PreviewLibrary.empty)
}
