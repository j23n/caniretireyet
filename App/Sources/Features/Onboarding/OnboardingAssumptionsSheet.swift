import Model
import Planner
import SwiftUI

/// *What This Assumes* (UI.md, "Empty states and first launch"): what the
/// date stands on besides the sentences, each with a default that can be
/// changed here, and later in the plan.
struct OnboardingAssumptionsSheet: View {
    @Environment(OnboardingModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                if !model.hasStoppedWorking {
                    Section("Stopping") {
                        Picker("Stop working", selection: $model.retiresAtChosenAge) {
                            Text("As early as possible").tag(false)
                            Text("At a set age").tag(true)
                        }
                        .personalControl()
                        if model.retiresAtChosenAge {
                            Stepper("At \(model.chosenAge)", value: $model.chosenAge,
                                    in: OnboardingScreen.retirementAges)
                                .privacySensitiveInFeedback()
                        }
                        numberRow("Spending once you stop, a month", value: $model.answers.retiredSpendingPerMonth,
                                  prompt: sameSpending)
                    }
                }
                Section {
                    Stepper("Your pension opens at \(model.pensionAge)", value: $model.pensionAge, in: 50...75)
                        .privacySensitiveInFeedback()
                    Stepper("\(CountryDefaults.statePensionName(for: model.country)) starts at \(model.statePensionAge)",
                            value: $model.statePensionAge, in: 55...75)
                        .privacySensitiveInFeedback()
                } header: {
                    Text("Pensions")
                } footer: {
                    Text(OnboardingText.statePensionNote(country: model.country))
                }
                Section {
                    LabeledContent("Tax on gains") {
                        HStack(spacing: Metrics.xs) {
                            PlanNumberField("Tax on gains",
                                            value: Binding(get: { model.answers.investmentTax },
                                                           set: { model.setInvestmentTax($0) }),
                                            kind: .percent, prompt: "None", isOptional: true)
                                .frame(maxWidth: 100)
                            Text("%")
                                .foregroundStyle(Palette.secondaryInk)
                        }
                    }
                    Picker("Currency", selection: $model.currency) {
                        ForEach(CurrencyChoices.common.including(model.currency), id: \.self) { code in
                            Text(CurrencyChoices.name(of: code, locale: locale)).tag(code)
                        }
                    }
                } header: {
                    Text("Tax and currency")
                } footer: {
                    Text(OnboardingText.taxNote(country: model.country, isDefault: model.taxIsDefault, locale: locale))
                }
                Section {
                    LabeledContent("Your money lasts to", value: String(model.endAge))
                    LabeledContent("How sure", value: "\(OnboardingText.confidence) futures")
                } header: {
                    Text("How it's worked out")
                } footer: {
                    Text(OnboardingText.countryLine(country: model.country, currency: model.currency, locale: locale)
                         + " Everything here can be changed in the plan later.")
                }
            }
            .formStyle(.grouped)
            .navigationTitle("What This Assumes")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .fontWeight(.semibold)
                        .keyboardShortcut(.defaultAction)
                }
            }
            .onChange(of: model.retiresAtChosenAge) { _, chosen in
                if chosen { model.chosenAge = model.suggestedAge }
            }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 560)
        #else
        .presentationDetents([.medium, .large])
        #endif
    }

    private func numberRow(_ title: String, value: Binding<Decimal?>, prompt: String) -> some View {
        LabeledContent(title) {
            HStack(spacing: Metrics.xs) {
                Text(verbatim: AmountFormat.symbol(for: model.currency, locale: locale))
                    .foregroundStyle(Palette.secondaryInk)
                PlanNumberField(title, value: value, prompt: prompt, isOptional: true)
                    .frame(maxWidth: 120)
            }
        }
    }

    /// Spending once you stop is today's spending until it's typed.
    private var sameSpending: String {
        guard let spending = model.answers.spendingPerMonth else { return "Same as now" }
        return PlanNumberText.text(spending, kind: .amount, locale: locale)
    }
}

#Preview("What this assumes") {
    OnboardingAssumptionsSheet()
        .previewEnvironment(PreviewLibrary.empty)
}
