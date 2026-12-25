import Glance
import Model
import Planner
import SwiftUI

/// First launch's one page (UI.md, "Empty states and first launch"): your
/// numbers as sentences with blanks, and the date they make, which moves as
/// you type. On iPhone the date stays over the sentences; on the Mac and
/// iPad it's beside them. *What this assumes* holds everything else the
/// plan needs, with a default for each (``OnboardingAssumptionsSheet``).
struct OnboardingNumbersPage: View {
    @Environment(LibraryStore.self) private var library
    @Environment(PlanStore.self) private var plans
    @Environment(AppNavigation.self) private var navigation
    @Environment(AppPreferences.self) private var preferences
    @Environment(OnboardingModel.self) private var model
    @Environment(\.pageLayout) private var layout
    @Environment(\.locale) private var locale
    @State private var showsAssumptions = false

    var body: some View {
        Group {
            if layout.isWide {
                HStack(alignment: .top, spacing: Metrics.xl) {
                    OnboardingHero()
                        .frame(maxWidth: 380)
                    page
                }
                .padding(Metrics.xl)
                .frame(maxWidth: 1000)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                page
                    .safeAreaInset(edge: .top, spacing: 0) {
                        OnboardingHero(isCompact: true)
                            .padding(.horizontal, Metrics.l)
                            .padding(.vertical, Metrics.s)
                            .background(Palette.page)
                    }
            }
        }
        .background(Palette.page)
        .task(id: model.estimateInputs) { await model.updateEstimate(plans: plans) }
        .sheet(isPresented: $showsAssumptions) {
            OnboardingAssumptionsSheet()
        }
    }

    private var page: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Metrics.l) {
                Text("Rough numbers are fine")
                    .font(.app(.title2).bold())
                    .foregroundStyle(Palette.ink)
                    .accessibilityAddTraits(.isHeader)
                OnboardingSentences()
                if model.finalAnswers.hasNegativeAmount {
                    PlanIssueLine(message: "Amounts can't be negative.", isError: true)
                } else if !model.hasStoppedWorking,
                          let line = OnboardingText.savingLine(model.answers, currency: model.currency,
                                                               locale: locale) {
                    AmountSentenceText(line)
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.secondaryInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Button("What This Assumes") { showsAssumptions = true }
                    .buttonStyle(.borderless)
                if let error = model.error {
                    StatusBanner(.error, "Couldn't create the library", message: error, personal: .message)
                }
            }
            .padding(Metrics.xl)
            .frame(maxWidth: 560, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        #if os(iOS)
        .scrollDismissesKeyboard(.interactively)
        #endif
        .safeAreaInset(edge: .bottom, spacing: 0) {
            Button {
                Task {
                    await model.seeAnswer(library: library, plans: plans, navigation: navigation,
                                          preferences: preferences)
                }
            } label: {
                Group {
                    if model.isCreating {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Text("Continue")
                            .fontWeight(.semibold)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .keyboardShortcut(.defaultAction)
            .disabled(model.isCreating || !model.canContinue)
            .frame(maxWidth: 520)
            .padding(.horizontal, Metrics.xl)
            .padding(.vertical, Metrics.m)
            .frame(maxWidth: .infinity)
            .background(Palette.page)
        }
    }
}

/// The date over the sentences: how many numbers it still needs, then the
/// quick estimate (``OnboardingModel/estimate``) as it moves. When no date
/// works it says what spending would give one.
struct OnboardingHero: View {
    var isCompact = false

    @Environment(OnboardingModel.self) private var model
    @Environment(\.locale) private var locale

    var body: some View {
        let title = model.hasStoppedWorking ? "Does your money last?" : "Your last Monday at work"
        let missing = model.numbersMissing
        if missing > 0 || model.finalAnswers.hasNegativeAmount {
            DuskHero(title: title,
                     words: OnboardingText.missing(missing, hasStoppedWorking: model.hasStoppedWorking),
                     wordsAreLong: true, isCompact: isCompact)
        } else if let estimate = model.estimate {
            shown(estimate.headline, title: title)
        } else if model.estimateFailed {
            DuskHero(title: title, words: "This couldn't be worked out here. You can still continue.",
                     wordsAreLong: true, isCompact: isCompact)
        } else {
            DuskHero(title: title, words: "Working it out…", wordsAreLong: true, isWorking: true,
                     isCompact: isCompact)
        }
    }

    @ViewBuilder
    private func shown(_ headline: RetirementAnswer, title: String) -> some View {
        let isWorking = !model.estimateIsCurrent
        if model.hasStoppedWorking {
            DuskHero(title: title, words: OnboardingText.retiredTitle(headline),
                     line: OnboardingText.retiredSpendingLine(headline, currency: model.currency, locale: locale)
                         ?? AmountSentence(OnboardingText.retiredLine(headline, endAge: model.endAge)),
                     isWorking: isWorking, isCompact: isCompact)
        } else if let lastMonday = LastMonday(headline), !headline.canRetireNow {
            DuskHero(title: title, date: lastMonday.date,
                     line: AmountSentence(TodayText.ageAndFutures(lastMonday)), isWorking: isWorking,
                     isCompact: isCompact)
        } else if headline.canRetireNow {
            DuskHero(title: title, words: "Today",
                     line: "You could stop now, in \(GlanceText.futures(headline.confidence)) futures",
                     isWorking: isWorking, isCompact: isCompact)
        } else {
            DuskHero(title: title, words: "No date works out yet.", wordsAreLong: true,
                     line: model.lessSpending.map {
                         OnboardingText.lessSpending($0, currency: model.currency, locale: locale)
                     },
                     isWorking: isWorking, isCompact: isCompact) {
                if let less = model.lessSpending {
                    let amount = AmountFormat.amount(less.spending, currency: model.currency, locale: locale)
                    Button {
                        model.answers.spendingPerMonth = less.spending
                    } label: {
                        AmountSentenceText("Try \(amount: amount) a month")
                            .fontWeight(.semibold)
                            .padding(.horizontal, Metrics.m)
                            .padding(.vertical, 6)
                            .background(.white.opacity(0.18), in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .padding(.top, Metrics.xs)
                }
            }
        }
    }
}

/// The sentences: "I'm 38, I live in the United States and I still work.
/// I take home $6,200 a month and spend about $4,300." Each blank is a
/// field or a menu in a tinted box.
private struct OnboardingSentences: View {
    @Environment(OnboardingModel.self) private var model
    @Environment(\.locale) private var locale

    var body: some View {
        @Bindable var model = model
        VStack(alignment: .leading, spacing: Metrics.xl) {
            FlowRows(spacing: 6, lineSpacing: Metrics.s) {
                OnboardingWords("I'm")
                OnboardingMenu("Your age", value: model.age.map(String.init) ?? "age", isSet: model.age != nil,
                               then: ",", selection: $model.age) {
                    ForEach(OnboardingScreen.currentAges, id: \.self) { age in
                        Text(age, format: .number).tag(Optional(age))
                    }
                }
                OnboardingWords("I live in")
                OnboardingMenu("Country", value: countryName, isSet: model.country != nil,
                               selection: Binding(get: { model.country }, set: { model.choose(country: $0) })) {
                    ForEach(CountryChoices.common.including(model.country), id: \.self) { code in
                        Text(CountryChoices.name(of: code, locale: locale)).tag(Optional(code))
                    }
                }
                OnboardingWords("and")
                OnboardingMenu("Whether you still work",
                               value: model.hasStoppedWorking ? "I've stopped working" : "I still work", isSet: true,
                               then: ".", selection: $model.hasStoppedWorking) {
                    Text("I still work").tag(false)
                    Text("I've stopped working").tag(true)
                }
            }
            FlowRows(spacing: 6, lineSpacing: Metrics.s) {
                if model.hasStoppedWorking {
                    OnboardingWords("I spend about")
                } else {
                    OnboardingWords("I take home")
                    blank("Take-home pay a month", $model.answers.payPerMonth)
                    OnboardingWords("a month and spend about")
                }
                blank("Spending a month", $model.answers.spendingPerMonth, then: model.hasStoppedWorking ? "" : ".")
                if model.hasStoppedWorking {
                    OnboardingWords("a month.")
                }
            }
            FlowRows(spacing: 6, lineSpacing: Metrics.s) {
                OnboardingWords("I have")
                blank("Cash and savings", $model.answers.cash)
                OnboardingWords("in cash and savings, and")
                blank("Investments", $model.answers.investments)
                OnboardingWords("invested.")
            }
            FlowRows(spacing: 6, lineSpacing: Metrics.s) {
                OnboardingWords("My pension holds")
                blank("Pension", $model.answers.pension, then: model.hasStoppedWorking ? "." : ",")
                if !model.hasStoppedWorking {
                    OnboardingWords("and")
                    blank("Paid into your pension a month", $model.answers.pensionPerMonth)
                    OnboardingWords("goes in each month.")
                }
            }
            FlowRows(spacing: 6, lineSpacing: Metrics.s) {
                OnboardingWords("\(CountryDefaults.statePensionName(for: model.country)) should pay")
                blank("State pension a month", $model.answers.statePensionPerMonth)
                OnboardingWords("a month from")
                OnboardingMenu("The age it starts at", value: String(model.statePensionAge), isSet: true,
                               then: ".", selection: $model.statePensionAge) {
                    ForEach(55...75, id: \.self) { age in
                        Text(age, format: .number).tag(age)
                    }
                }
            }
        }
        .font(.app(.title3))
        .foregroundStyle(Palette.ink)
    }

    private var countryName: String {
        model.country.map { CountryChoices.name(of: $0, locale: locale) } ?? "country"
    }

    private func blank(_ title: String, _ value: Binding<Decimal?>, then mark: String = "") -> some View {
        OnboardingBlank(title: title, value: value, unit: AmountFormat.symbol(for: model.currency, locale: locale),
                        mark: mark)
    }
}

/// A part of a sentence, word by word, so it wraps around the blanks.
/// VoiceOver reads the blanks, which have titles of their own.
private struct OnboardingWords: View {
    let words: [String]

    init(_ text: String) {
        words = text.split(separator: " ").map(String.init)
    }

    var body: some View {
        ForEach(Array(words.enumerated()), id: \.offset) { _, word in
            Text(verbatim: word)
                .fixedSize()
                .padding(.vertical, 5)
                .accessibilityHidden(true)
        }
    }
}

/// An amount to type in a sentence, in a tinted box with its currency.
private struct OnboardingBlank: View {
    let title: String
    @Binding var value: Decimal?
    let unit: String
    /// The comma or period right after it.
    let mark: String
    @ScaledMetric(relativeTo: .title3) private var width: CGFloat = 76

    var body: some View {
        HStack(spacing: 2) {
            HStack(spacing: 2) {
                Text(verbatim: unit)
                    .foregroundStyle(Palette.secondaryInk)
                    .accessibilityHidden(true)
                PlanNumberField(title, value: $value, prompt: "0", isOptional: true, isOutlined: false)
                    .foregroundStyle(Palette.accent)
                    .fontWeight(.semibold)
                    .frame(width: width)
            }
            .modifier(OnboardingBlankBox(isSet: value != nil))
            if !mark.isEmpty {
                Text(verbatim: mark)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// A choice in a sentence, in the same box.
private struct OnboardingMenu<Value: Hashable, Options: View>: View {
    let title: String
    let value: String
    let isSet: Bool
    /// The comma or period right after it.
    let mark: String
    @Binding var selection: Value
    let options: Options

    init(_ title: String, value: String, isSet: Bool, then mark: String = "", selection: Binding<Value>,
         @ViewBuilder options: () -> Options) {
        self.mark = mark
        self.title = title
        self.value = value
        self.isSet = isSet
        _selection = selection
        self.options = options()
    }

    var body: some View {
        HStack(spacing: 2) {
            Menu {
                Picker(title, selection: $selection) { options }
                    .pickerStyle(.inline)
                    .labelsHidden()
            } label: {
                Text(verbatim: value)
                    .fontWeight(.semibold)
                    .foregroundStyle(isSet ? Palette.accent : Palette.mutedInk)
                    .lineLimit(1)
                    .modifier(OnboardingBlankBox(isSet: isSet))
            }
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .personalControl()
            .accessibilityLabel(Text(verbatim: title))
            .accessibilityValue(Text(verbatim: isSet ? value : "Not set"))
            if !mark.isEmpty {
                Text(verbatim: mark)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// The box around a blank: tinted, with a dashed line under it until it's
/// filled in.
private struct OnboardingBlankBox: ViewModifier {
    let isSet: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, Metrics.s)
            .padding(.vertical, 5)
            .background(Palette.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .strokeBorder(Palette.accent.opacity(isSet ? 0 : 0.5),
                                  style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
    }
}
