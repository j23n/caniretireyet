import Glance
import Model
import SwiftUI
import SyncKitUI

/// First launch (UI.md, "Empty states and first launch"): from a few rough
/// numbers to your last Monday at work.
///
/// 1. Start here, or join the library on another device: SyncKit's shared
///    `SyncWelcomeView`.
/// 2. One page of sentences with blanks, under the date they make
///    (``OnboardingNumbersPage``). *Continue* creates the library, the
///    starting estimates and the first plan
///    (``OnboardingModel/seeAnswer(library:plans:navigation:preferences:)``).
/// 3. The answer, calculated in full (``OnboardingAnswerPage``). *Open Last
///    Monday* opens Today, whose *Make your date firmer* goes on from here
///    (``FirmerDateCard``).
///
/// What's typed lives in ``OnboardingModel``, so it survives the opening
/// screen the root view shows while the new library opens. The root view
/// keeps showing first launch after the library is created, while
/// `AppNavigation.finishesOnboarding` is set.
struct OnboardingScreen: View {
    /// The ages to stop at that can be chosen, as in the plan's editor.
    static let retirementAges = 30...85
    /// The ages you can be today: up to 90, so the starter plan's end age
    /// (95, the default) stays above yours.
    static let currentAges = 18...90

    @Environment(AppNavigation.self) private var navigation
    @Environment(OnboardingModel.self) private var model
    @Environment(EncryptedSyncStore.self) private var sync

    init() {}

    var body: some View {
        Group {
            switch model.step {
            case .welcome:
                // Joining goes on with the library itself (`RootView`).
                SyncWelcomeView(model: sync.model, icon: Image("AppPicture")) {
                    if !sync.model.isOn {
                        withAnimation { model.step = .numbers }
                    }
                }
                .background(Palette.page)
            case .numbers:
                OnboardingNumbersPage()
            case .answer:
                OnboardingAnswerPage()
            }
        }
        .onAppear {
            if let requested = navigation.requestedOnboardingStep {
                model.step = requested
                navigation.requestedOnboardingStep = nil
            }
        }
    }
}

#Preview("Onboarding") {
    OnboardingScreen()
        .previewEnvironment(PreviewLibrary.empty)
}
