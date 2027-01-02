import Glance
import Model
import Planner
import SwiftUI

/// The first answer, over the whole window (UI.md, "Empty states and first
/// launch"): the main plan runs in full, as a check-in's does, and records
/// it; then your last Monday at work, how sure, and the one lever worked
/// out. Once you've stopped working, it's whether your money lasts and what
/// you could spend. *Open Last Monday* opens Today; *Back* goes to the
/// numbers while the library holds just what first launch added.
struct OnboardingAnswerPage: View {
    @Environment(OnboardingModel.self) private var model
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(AppNavigation.self) private var navigation
    @Environment(AppPreferences.self) private var preferences
    @Environment(\.locale) private var locale

    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                VStack(spacing: 0) {
                    hero
                        .padding(.top, geometry.safeAreaInsets.top)
                        .frame(maxWidth: 560)
                        .frame(maxWidth: .infinity, minHeight: geometry.size.height, alignment: .top)
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .ignoresSafeArea(edges: .top)
        }
        .background {
            // The sun sets above the small print, where white can't be read on it.
            DuskBackground(horizonHeight: 200)
                .clipped()
                .padding(.bottom, 110)
                .background(DuskBackground.horizon)
                .ignoresSafeArea()
                .accessibilityHidden(true)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { buttons }
        .environment(\.colorScheme, .dark)
        .task(id: shownHeadline) {
            if let headline = shownHeadline {
                await model.findLever(for: headline, library: library, plans: plans)
            }
        }
    }

    /// The answer first launch recorded, else the main plan's latest (a
    /// library that was already there).
    private var shownHeadline: RetirementAnswer? {
        if let run = plans.checkInAnswer, model.startedAnswer, let headline = run.headline { return headline }
        return model.openedExistingLibrary ? plans.mainHeadline : nil
    }

    private var isRetired: Bool { model.hasStoppedWorking && !model.openedExistingLibrary }

    @ViewBuilder
    private var hero: some View {
        if let headline = shownHeadline {
            answer(headline)
        } else if let run = plans.checkInAnswer, run.isRunning {
            DuskHero(title: "Your first answer", words: "Working it out in thousands of futures…", wordsAreLong: true,
                     hasBackground: false) {
                let progress = library.mainPlan.flatMap { plans.progress(of: $0.id, .checkIn) }
                ProgressView(value: min(1, max(0, progress?.fraction ?? 0)), total: 1)
                    .tint(.white)
                    .frame(maxWidth: 220)
                    .padding(.top, Metrics.m)
            }
        } else if let error = plans.checkInAnswer?.error, model.startedAnswer {
            DuskHero(title: "Your first answer", words: "Your plan couldn't be calculated.", wordsAreLong: true,
                     line: AmountSentence(error), hasBackground: false) {
                Button("Try Again") { model.retryAnswer(library: library, plans: plans) }
                    .buttonStyle(.bordered)
                    .tint(.white)
                    .padding(.top, Metrics.m)
            }
        } else {
            DuskHero(title: "Last Monday",
                     words: model.openedExistingLibrary ? "Your library is already set up." : "Your library is ready.",
                     wordsAreLong: true,
                     line: model.openedExistingLibrary
                         ? "It was already on this device, so it opened with its own accounts and plans." : nil,
                     hasBackground: false)
        }
    }

    private func answer(_ headline: RetirementAnswer) -> some View {
        let lastMonday = isRetired || headline.canRetireNow ? nil : LastMonday(headline)
        let endAge = library.mainPlan?.effectiveEndAge ?? model.endAge
        return DuskHero(
            title: isRetired ? "Does your money last?"
                : OnboardingText.revealLead(headline, openedExistingLibrary: model.openedExistingLibrary),
            date: lastMonday?.date,
            words: isRetired ? OnboardingText.retiredTitle(headline)
                : OnboardingText.revealTitle(headline, locale: locale),
            line: AmountSentence(isRetired ? OnboardingText.retiredLine(headline, endAge: endAge)
                                 : OnboardingText.revealLine(headline)),
            hasBackground: false) {
            VStack(alignment: .leading, spacing: Metrics.m) {
                if isRetired, let spending = OnboardingText.retiredSpendingLine(
                    headline, currency: library.baseCurrency, locale: locale) {
                    AmountSentenceText(spending)
                } else if let lever = model.lever {
                    AmountSentenceText(OnboardingText.leverSentence(
                        perMonth: lever.perMonth, years: lever.yearsSooner, lastMonday: LastMonday(headline)?.date,
                        currency: library.baseCurrency, locale: locale))
                }
                if !model.openedExistingLibrary {
                    Text(verbatim: OnboardingText.sketch)
                        .opacity(0.85)
                }
            }
            .font(.app(.body))
            .fixedSize(horizontal: false, vertical: true)
            .padding(.top, Metrics.l)
        }
    }

    private var buttons: some View {
        VStack(spacing: Metrics.s) {
            Button {
                open()
            } label: {
                Text("Open Last Monday")
                    .fontWeight(.semibold)
                    .foregroundStyle(.black)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(DuskBackground.sunLight)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            if model.canGoBack(in: library.library, answerIsRunning: plans.checkInAnswer?.isRunning == true) {
                Button("Back") {
                    withAnimation { model.step = .numbers }
                }
                .buttonStyle(.plain)
                .padding(.vertical, Metrics.xs)
            }
            Text(AboutText.disclaimer)
                .font(.app(.footnote))
                .opacity(0.8)
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: 420)
        .padding(.horizontal, Metrics.xl)
        .padding(.vertical, Metrics.m)
        .frame(maxWidth: .infinity)
    }

    /// Opens Today, with *Make your date firmer* for a library first launch
    /// made.
    private func open() {
        if !model.openedExistingLibrary { preferences.showsFirmerDate = true }
        navigation.showToday()
        navigation.finishesOnboarding = false
    }
}
